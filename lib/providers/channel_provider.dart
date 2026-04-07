import 'package:flutter/material.dart';
import '../models/channel.dart';
import '../services/database_service.dart';
import '../services/m3u_parser_service.dart';

class ChannelProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService();
  final M3uParserService _parser = M3uParserService();

  List<Channel> _channels = [];
  bool _isSyncing = false;
  String _syncInfo = '';

  List<Channel> get channels => _channels;
  bool get isSyncing => _isSyncing;
  String get syncInfo => _syncInfo;

  // 加载本地频道
  Future<void> loadChannels() async {
    _channels = await _db.getChannels();
    notifyListeners();
  }

  /// 通过 M3U 链接批量订阅频道
  /// 返回实际新增的频道数量
  Future<int> subscribeFromM3u({
    required String name,
    required String url,
    void Function(String msg)? onProgress,
  }) async {
    onProgress?.call('正在获取播放列表...');
    int addedCount = 0;

    try {
      // 解析 M3U 链接获取频道列表
      final channels = await _parser.parseFromUrl(url);

      if (channels.isEmpty) {
        onProgress?.call('未解析到频道，请确认链接格式正确');
        return 0;
      }

      onProgress?.call('解析到 ${channels.length} 个频道，正在导入...');

      // 批量写入数据库（跳过已存在的）
      for (var i = 0; i < channels.length; i++) {
        final isNew = await _db.insertChannelIfNew(channels[i]);
        if (isNew) addedCount++;
        // 每 20 条汇报一次进度
        if ((i + 1) % 20 == 0) {
          onProgress?.call('已处理 ${i + 1}/${channels.length} 个频道...');
        }
      }

      // 保存订阅源到数据库，方便后续同步刷新
      await _db.insertSource(M3uSource(name: name, url: url));

      // 刷新频道列表
      await loadChannels();
      onProgress?.call('订阅成功！新增 $addedCount 个频道');
    } catch (e) {
      onProgress?.call('订阅失败: $e');
    }

    return addedCount;
  }

  // 同步源并抓取频道 (一期功能 3. 手动同步)
  Future<void> syncFromSources() async {
    _isSyncing = true;
    _syncInfo = '正在获取源列表...';
    notifyListeners();

    try {
      List<M3uSource> sources = await _db.getSources();
      for (var source in sources) {
        _syncInfo = '同步: ${source.name}...';
        notifyListeners();
        
        List<Channel> fetchedChannels = await _parser.parseFromUrl(source.url);
        for (var channel in fetchedChannels) {
            await _db.insertChannel(channel);
        }
      }
      
      _syncInfo = '同步完成';
      await loadChannels();
    } catch (e) {
      _syncInfo = '同步失败: $e';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  // 手动添加 (一期功能 2. 手动添加)
  Future<void> addChannel(Channel channel) async {
    await _db.insertChannel(channel);
    await loadChannels();
  }

  // 手动更新
  Future<void> updateChannel(Channel channel) async {
    await _db.updateChannel(channel);
    await loadChannels();
  }

  // 手动删除
  Future<void> deleteChannel(int id) async {
    await _db.deleteChannel(id);
    await loadChannels();
  }

  // 切换收藏
  Future<void> toggleFavorite(Channel channel) async {
    final updated = channel.copyWith(isFavorite: !channel.isFavorite);
    await updateChannel(updated);
  }
}
