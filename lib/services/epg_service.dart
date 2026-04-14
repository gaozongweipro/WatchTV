import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// EPG 节目信息
class EpgProgram {
  final String channelName;
  final String title; // 当前节目名称
  final String startTime;
  final String endTime;

  EpgProgram({
    required this.channelName,
    required this.title,
    this.startTime = '',
    this.endTime = '',
  });
}

/// EPG 节目单服务
/// 尝试从公开 EPG 接口获取当前正在播放的节目信息
class EpgService {
  static final EpgService _instance = EpgService._internal();
  factory EpgService() => _instance;
  EpgService._internal();

  final Dio _dio = Dio();

  // 缓存：频道名 -> 当前节目
  final Map<String, EpgProgram> _cache = {};
  // 缓存过期时间（10分钟）
  final Map<String, DateTime> _cacheExpiry = {};
  static const _cacheDuration = Duration(minutes: 10);

  // EPG 数据源列表（按优先级）
  static const List<String> _epgApis = [
    'https://epg.112114.xyz/api/diyp/',
    'http://epg.51zmt.top:8000/api/diyp/',
  ];

  /// 获取频道当前正在播放的节目
  /// 返回 null 表示无法获取
  Future<EpgProgram?> getCurrentProgram(String channelName) async {
    if (channelName.isEmpty) return null;

    // 检查缓存
    final cached = _cache[channelName];
    final expiry = _cacheExpiry[channelName];
    if (cached != null && expiry != null && DateTime.now().isBefore(expiry)) {
      return cached;
    }

    // 清理频道名（去掉常见后缀如 HD、高清等）
    final cleanName = _cleanChannelName(channelName);

    // 尝试从多个 EPG 源获取
    for (final apiBase in _epgApis) {
      try {
        final program = await _fetchFromApi(apiBase, cleanName);
        if (program != null) {
          _cache[channelName] = program;
          _cacheExpiry[channelName] = DateTime.now().add(_cacheDuration);
          return program;
        }
      } catch (e) {
        debugPrint('[EpgService] 获取EPG失败 ($apiBase): $e');
      }
    }

    return null;
  }

  /// 批量预加载频道节目单
  Future<void> preloadPrograms(List<String> channelNames) async {
    // 限制并发数，避免频繁请求
    const batchSize = 5;
    for (var i = 0; i < channelNames.length; i += batchSize) {
      final batch = channelNames.skip(i).take(batchSize);
      await Future.wait(
        batch.map((name) => getCurrentProgram(name)),
      );
    }
  }

  /// 从 DIYP 格式 API 获取节目信息
  Future<EpgProgram?> _fetchFromApi(String apiBase, String channelName) async {
    try {
      final now = DateTime.now();
      final dateStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final response = await _dio.get(
        apiBase,
        queryParameters: {'ch': channelName, 'date': dateStr},
        options: Options(
          sendTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 3),
          responseType: ResponseType.json,
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        return _parseDiypResponse(channelName, response.data, now);
      }
    } catch (_) {
      // 静默失败，EPG 不影响主功能
    }
    return null;
  }

  /// 解析 DIYP 格式响应
  EpgProgram? _parseDiypResponse(
    String channelName,
    dynamic data,
    DateTime now,
  ) {
    try {
      // DIYP 格式: {"channel_name":"CCTV1","date":"2024-01-01",
      //   "epg_data":[{"start":"00:00","end":"06:00","title":"..."},...]}
      if (data is Map) {
        final epgData = data['epg_data'];
        if (epgData is List && epgData.isNotEmpty) {
          final nowMinutes = now.hour * 60 + now.minute;

          for (var item in epgData) {
            if (item is Map) {
              final startStr = item['start']?.toString() ?? '';
              final endStr = item['end']?.toString() ?? '';
              final title = item['title']?.toString() ?? '';

              if (startStr.isNotEmpty && endStr.isNotEmpty) {
                final startMinutes = _parseTimeToMinutes(startStr);
                final endMinutes = _parseTimeToMinutes(endStr);

                if (nowMinutes >= startMinutes && nowMinutes < endMinutes) {
                  return EpgProgram(
                    channelName: channelName,
                    title: title,
                    startTime: startStr,
                    endTime: endStr,
                  );
                }
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[EpgService] 解析EPG数据失败: $e');
    }
    return null;
  }

  /// 解析"HH:MM"格式时间为分钟数
  int _parseTimeToMinutes(String timeStr) {
    final parts = timeStr.split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      return h * 60 + m;
    }
    return 0;
  }

  /// 清理频道名称，提高 EPG 匹配率
  String _cleanChannelName(String name) {
    return name
        .replaceAll(RegExp(r'[（(].*?[)）]'), '') // 去掉括号内容
        .replaceAll(RegExp(r'\s*(HD|FHD|4K|高清|超清|标清)\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'[-_·]'), '')
        .trim();
  }
}
