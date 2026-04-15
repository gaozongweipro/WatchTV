import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/channel.dart';
import '../services/database_service.dart';
import '../services/m3u_parser_service.dart';
import '../services/channel_validator_service.dart';

class ChannelProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService();
  final M3uParserService _parser = M3uParserService();
  final ChannelValidatorService _validator = ChannelValidatorService();

  List<Channel> _channels = [];
  List<FavoriteChannel> _favorites = [];
  bool _isSyncing = false;
  String _syncInfo = '';

  // 频道验证状态
  bool _isValidating = false;
  int _validatedCount = 0;
  int _validateTotal = 0;

  // 收藏频道的快速查找集合
  final Set<String> _favoriteNames = {};
  final Set<String> _favoriteTvgIds = {};

  List<Channel> get channels => _channels;
  List<FavoriteChannel> get favorites => _favorites;
  bool get isSyncing => _isSyncing;
  String get syncInfo => _syncInfo;
  bool get isValidating => _isValidating;
  int get validatedCount => _validatedCount;
  int get validateTotal => _validateTotal;

  /// 验证进度文字描述
  String get validateInfo =>
      _isValidating ? '验证中: $_validatedCount/$_validateTotal' : '';

  /// 检查频道是否已收藏
  bool isChannelFavorite(Channel channel) {
    if (channel.tvgId.isNotEmpty && _favoriteTvgIds.contains(channel.tvgId)) {
      return true;
    }
    return _favoriteNames.contains(channel.name);
  }

  // 加载本地频道（去重显示）
  Future<void> loadChannels() async {
    debugPrint('[ChannelProvider] 开始加载频道');
    try {
      final allChannels = await _db.getChannels().timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          debugPrint('[ChannelProvider] 获取频道列表超时');
          throw Exception('获取频道列表超时');
        },
      );

      debugPrint('[ChannelProvider] 获取到 ${allChannels.length} 个频道');

      // 同时加载收藏状态
      final favorites = await _db.getFavorites().timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('[ChannelProvider] 获取收藏列表超时');
          return <FavoriteChannel>[];
        },
      );

      debugPrint('[ChannelProvider] 获取到 ${favorites.length} 个收藏频道');

      _favorites = favorites;
      _favoriteNames.clear();
      _favoriteTvgIds.clear();
      for (var fav in favorites) {
        _favoriteNames.add(fav.name);
        if (fav.tvgId.isNotEmpty) {
          _favoriteTvgIds.add(fav.tvgId);
        }
      }

      // 优先按 tvg_id 去重，其次按名称去重
      final Map<String, Channel> uniqueChannels = {};
      for (var channel in allChannels) {
        String key;
        if (channel.tvgId.isNotEmpty) {
          key = 'tvg_${channel.tvgId}';
        } else {
          key = 'name_${channel.name}';
        }

        // 保留第一个（最新的）
        if (!uniqueChannels.containsKey(key)) {
          uniqueChannels[key] = channel;
        }
      }

      _channels = uniqueChannels.values.toList();
      debugPrint('[ChannelProvider] 频道去重完成，共 ${_channels.length} 个频道');
      notifyListeners();
      debugPrint('[ChannelProvider] 频道加载完成');
    } catch (e, stackTrace) {
      debugPrint('[ChannelProvider] 加载频道失败: $e');
      debugPrint('[ChannelProvider] 堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  // 获取同名频道的所有源（用于换源）
  Future<List<Channel>> getChannelSources(String channelName) async {
    return await _db.getChannelsByName(channelName);
  }

  // 加载收藏频道
  Future<void> loadFavorites() async {
    _favorites = await _db.getFavorites();

    // 更新快速查找集合
    _favoriteNames.clear();
    _favoriteTvgIds.clear();
    for (var fav in _favorites) {
      _favoriteNames.add(fav.name);
      if (fav.tvgId.isNotEmpty) {
        _favoriteTvgIds.add(fav.tvgId);
      }
    }

    notifyListeners();
  }

  // 检查是否有配置源
  Future<bool> hasSources() async {
    final sources = await _db.getSources();
    return sources.isNotEmpty;
  }

  // --- M3U 源管理 ---

  /// 获取所有 M3U 源
  Future<List<M3uSource>> getSources() async {
    return await _db.getSources();
  }

  /// 添加 M3U 源
  Future<int> addSource(M3uSource source) async {
    final id = await _db.insertSource(source);
    notifyListeners();
    return id;
  }

  /// 更新 M3U 源
  Future<void> updateSource(M3uSource source) async {
    await _db.updateSource(source);
    notifyListeners();
  }

  /// 删除 M3U 源
  Future<void> deleteSource(int id) async {
    await _db.deleteSource(id);
    notifyListeners();
  }

  /// 通过 M3U 链接批量订阅频道
  /// 返回实际新增的频道数量，失败时抛出异常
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
      onProgress?.call('正在批量导入频道...');
      addedCount = await _db.insertChannelsBatch(channels);

      // 保存订阅源到数据库，方便后续同步刷新
      await _db.insertSource(M3uSource(name: name, url: url));

      // 激活收藏频道
      await _db.activateFavorites();

      // 刷新频道列表和收藏列表
      await loadChannels();
      await loadFavorites();

      onProgress?.call('订阅成功！新增 $addedCount 个频道');
    } on M3uParseException catch (e) {
      onProgress?.call('订阅失败: ${e.message}');
      rethrow;
    } catch (e) {
      onProgress?.call('订阅失败: $e');
      rethrow;
    }

    return addedCount;
  }

  // 同步源并抓取频道
  Future<void> syncFromSources() async {
    if (_isSyncing) return; // 防止重复同步

    _isSyncing = true;
    _syncInfo = '正在获取源列表...';
    notifyListeners();

    try {
      List<M3uSource> sources = await _db.getSources();

      if (sources.isEmpty) {
        // 如果没有源，清空频道列表
        await _db.clearChannels();
        _syncInfo = '没有配置播放源，已清空频道列表';
        await loadChannels();
        return;
      }

      // 清空现有频道，从源重新获取
      await _db.clearChannels();

      List<Channel> allChannels = [];
      List<String> failedSources = [];

      for (var source in sources) {
        _syncInfo = '同步: ${source.name}...';
        notifyListeners();

        try {
          List<Channel> fetchedChannels = await _parser.parseFromUrl(
            source.url,
          );
          allChannels.addAll(fetchedChannels);
        } catch (e) {
          failedSources.add(source.name);
          debugPrint('[ChannelProvider] 同步源失败: ${source.name} - $e');
        }
      }

      // 批量插入所有频道
      if (allChannels.isNotEmpty) {
        _syncInfo = '正在批量导入 ${allChannels.length} 个频道...';
        notifyListeners();
        await _db.insertChannelsBatch(allChannels);
      }

      // 激活收藏频道
      await _db.activateFavorites();

      if (failedSources.isEmpty) {
        _syncInfo = '同步完成，共 ${allChannels.length} 个频道';
      } else {
        _syncInfo =
            '同步完成，${allChannels.length} 个频道，${failedSources.length} 个源失败';
      }

      await loadChannels();
      await loadFavorites();
    } catch (e) {
      _syncInfo = '同步失败: $e';
      debugPrint('[ChannelProvider] 同步失败: $e');
    } finally {
      _isSyncing = false;
      notifyListeners();

      // 同步完成后自动触发后台验证
      startBackgroundValidation();
    }
  }

  /// 单个源刷新：仅刷新指定源的频道
  Future<void> syncSingleSource(M3uSource source) async {
    if (_isSyncing) return;

    _isSyncing = true;
    _syncInfo = '正在刷新: ${source.name}...';
    notifyListeners();

    try {
      final channels = await _parser.parseFromUrl(source.url);

      if (channels.isNotEmpty) {
        _syncInfo = '解析到 ${channels.length} 个频道，正在导入...';
        notifyListeners();
        final addedCount = await _db.insertChannelsBatch(channels);
        _syncInfo = '刷新完成，新增 $addedCount 个频道';
      } else {
        _syncInfo = '未解析到频道';
      }

      // 激活收藏频道
      await _db.activateFavorites();
      await loadChannels();
      await loadFavorites();
    } catch (e) {
      _syncInfo = '刷新失败: $e';
      debugPrint('[ChannelProvider] 单源刷新失败: $e');
    } finally {
      _isSyncing = false;
      notifyListeners();

      // 刷新完成后自动触发后台验证
      startBackgroundValidation();
    }
  }

  /// 后台验证所有频道的可达性（不阻塞 UI）
  void startBackgroundValidation() {
    if (_isValidating) return;

    _isValidating = true;
    _validatedCount = 0;
    _validateTotal = _channels.length;
    notifyListeners();

    _validator.validateAllChannels(
      onProgress: (validated, total) {
        _validatedCount = validated;
        _validateTotal = total;
        // 每验证 10 个通知一次 UI 刷新，避免过于频繁
        if (validated % 10 == 0 || validated == total) {
          notifyListeners();
        }
      },
      onComplete: (available, unavailable) async {
        _isValidating = false;
        _syncInfo = '验证完成: $available 可用, $unavailable 不可用';
        // 重新加载频道列表以更新可用性状态
        await loadChannels();
        notifyListeners();
      },
    );
  }

  // 手动添加频道
  Future<void> addChannel(Channel channel) async {
    await _db.insertChannel(channel);
    await loadChannels();
  }

  // 手动更新频道
  Future<void> updateChannel(Channel channel) async {
    await _db.updateChannel(channel);
    await loadChannels();
  }

  // 手动删除频道
  Future<void> deleteChannel(int id) async {
    await _db.deleteChannel(id);
    await loadChannels();
  }

  // 添加收藏频道
  Future<void> addFavorite(Channel channel) async {
    // 检查是否已收藏
    final existing = await _db.getFavoriteByName(
      channel.name,
      tvgId: channel.tvgId,
    );
    if (existing != null) return;

    final favorite = FavoriteChannel(
      tvgId: channel.tvgId,
      name: channel.name,
      logo: channel.logo,
      group: channel.group,
    );
    await _db.addFavorite(favorite);
    await loadFavorites();
  }

  // 删除收藏频道
  Future<void> removeFavorite(int id) async {
    await _db.deleteFavorite(id);
    await loadFavorites();
  }

  // 检查频道是否已收藏
  Future<bool> isFavorite(Channel channel) async {
    return await _db.isFavorite(channel.name);
  }

  // 获取收藏频道的当前可用频道
  Future<Channel?> getFavoriteChannel(FavoriteChannel favorite) async {
    return await _db.getFavoriteChannel(favorite);
  }

  // 切换收藏状态
  Future<void> toggleFavorite(Channel channel) async {
    final isFav = await isFavorite(channel);
    if (isFav) {
      // 找到并删除收藏
      final favorite = await _db.getFavoriteByName(
        channel.name,
        tvgId: channel.tvgId,
      );
      if (favorite != null) {
        await removeFavorite(favorite.id!);
      }
    } else {
      await addFavorite(channel);
    }
  }

  // 保存上次观看的频道
  Future<void> saveLastChannel(Channel channel) async {
    await _db.saveLastChannelId(channel.id!);
  }

  // 获取上次观看的频道
  Future<Channel?> getLastChannel() async {
    final channelId = await _db.getLastChannelId();
    if (channelId == null) return null;
    return await _db.getChannelById(channelId);
  }

  // 获取所有分组
  List<String> getChannelGroups() {
    final groups = _channels.map((channel) => channel.group).toSet().toList();
    groups.sort();
    return groups;
  }

  // 根据搜索词和分组筛选频道
  List<Channel> getFilteredChannels({
    String searchQuery = '',
    String selectedGroup = 'All',
  }) {
    return _channels.where((channel) {
      // 按分组筛选
      if (selectedGroup != 'All' && channel.group != selectedGroup) {
        return false;
      }

      // 按搜索词筛选（搜索名称、分组、tvg-id）
      if (searchQuery.isNotEmpty) {
        final query = searchQuery.toLowerCase();
        return channel.name.toLowerCase().contains(query) ||
            channel.group.toLowerCase().contains(query) ||
            channel.tvgId.toLowerCase().contains(query);
      }

      return true;
    }).toList();
  }
}
