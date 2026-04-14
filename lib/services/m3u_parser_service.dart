import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/channel.dart';

/// M3U 解析异常
class M3uParseException implements Exception {
  final String message;
  final String? url;
  final dynamic originalError;

  M3uParseException(this.message, {this.url, this.originalError});

  @override
  String toString() => 'M3uParseException: $message';
}

class M3uParserService {
  final Dio _dio = Dio();

  /// 解析 M3U 文件
  /// 抛出 M3uParseException 表示解析失败
  Future<List<Channel>> parseFromUrl(String url) async {
    try {
      debugPrint('[M3uParserService] 开始解析: $url');
      final response = await _fetchWithRetry(url);

      if (response.statusCode == 200) {
        final channels = _parseContent(response.data as String);
        debugPrint('[M3uParserService] 解析完成: ${channels.length} 个频道');
        return channels;
      } else {
        throw M3uParseException('HTTP 错误: ${response.statusCode}', url: url);
      }
    } on DioException catch (e) {
      debugPrint('[M3uParserService] 网络错误: ${e.message}');
      throw M3uParseException(
        _getDioErrorMessage(e),
        url: url,
        originalError: e,
      );
    } catch (e) {
      debugPrint('[M3uParserService] 解析错误: $e');
      if (e is M3uParseException) rethrow;
      throw M3uParseException('解析失败: $e', url: url, originalError: e);
    }
  }

  /// 获取友好的错误信息
  String _getDioErrorMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return '连接超时，请检查网络';
      case DioExceptionType.sendTimeout:
        return '发送请求超时';
      case DioExceptionType.receiveTimeout:
        return '接收数据超时';
      case DioExceptionType.connectionError:
        return '网络连接失败，请检查网络';
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        if (statusCode == 404) return '链接不存在 (404)';
        if (statusCode == 403) return '无权访问 (403)';
        if (statusCode == 500) return '服务器错误 (500)';
        return '服务器响应错误 ($statusCode)';
      default:
        return '网络请求失败: ${e.message}';
    }
  }

  /// 带重试机制的网络请求
  Future<Response> _fetchWithRetry(String url, {int maxRetries = 3}) async {
    int retryCount = 0;
    Duration retryDelay = const Duration(seconds: 1);

    while (retryCount < maxRetries) {
      try {
        final response = await _dio.get(
          url,
          options: Options(
            responseType: ResponseType.plain,
            sendTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 30),
          ),
        );
        return response;
      } on DioException catch (e) {
        retryCount++;
        debugPrint(
          '[M3uParserService] 请求失败 ($retryCount/$maxRetries): ${e.message}',
        );

        if (retryCount >= maxRetries) {
          rethrow;
        }

        // 根据错误类型决定是否重试
        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.sendTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.connectionError) {
          // 等待后重试
          await Future.delayed(retryDelay);
          retryDelay *= 2; // 指数退避
        } else {
          // 其他错误（如404、500等）不重试
          rethrow;
        }
      }
    }

    // 这行代码不会被执行，但为了类型安全
    throw M3uParseException('重试次数已用完', url: url);
  }

  /// 内部解析逻辑
  List<Channel> _parseContent(String content) {
    List<Channel> channels = [];
    final lines = content.split('\n');

    String currentName = '';
    String currentLogo = '';
    String currentGroup = '';
    String currentTvgId = '';

    for (var i = 0; i < lines.length; i++) {
      String line = lines[i].trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF:')) {
        // 获取频道名称和 logo
        // 示例: #EXTINF:-1 tvg-id="cctv1" tvg-name="CCTV-1" tvg-logo="http://..." group-title="央视频道",CCTV-1

        // 使用更通用的正则表达式提取属性，支持双引号、单引号和无引号
        final RegExp propertyRegex = RegExp(
          r"""([\w-]+)=(?:"([^"]*)"|'([^']*)'|([^\s]+))""",
        );
        final Map<String, String> properties = {};

        for (final match in propertyRegex.allMatches(line)) {
          final key = match.group(1)!;
          final value =
              match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
          properties[key] = value;
        }

        currentTvgId = properties['tvg-id'] ?? '';
        currentLogo = properties['tvg-logo'] ?? properties['logo'] ?? '';
        currentGroup = properties['group-title'] ?? 'Default';

        // 提取 频道名 (通常是逗号之后的文字)
        int lastComma = line.lastIndexOf(',');
        if (lastComma != -1) {
          currentName = line.substring(lastComma + 1).trim();
        } else {
          // 如果没有逗号，尝试提取 tvg-name
          currentName = properties['tvg-name'] ?? 'Unknown';
        }

        // 如果名称为空，尝试使用 tvg-id 或 logo 的文件名作为名称
        if (currentName.isEmpty || currentName == 'Unknown') {
          if (currentTvgId.isNotEmpty) {
            currentName = currentTvgId;
          } else if (currentLogo.isNotEmpty) {
            // 从 logo URL 中提取文件名作为名称
            final uri = Uri.tryParse(currentLogo);
            if (uri != null && uri.pathSegments.isNotEmpty) {
              final fileName = uri.pathSegments.last;
              currentName = fileName.split('.').first;
            }
          }
        }

        // 如果名称仍然为空，使用序号作为名称
        if (currentName.isEmpty) {
          currentName = 'Channel_${channels.length + 1}';
        }
      } else if (!line.startsWith('#')) {
        // 这是一行 URL
        if (currentName.isNotEmpty) {
          channels.add(
            Channel(
              tvgId: currentTvgId,
              name: currentName,
              logo: currentLogo,
              url: line,
              group: currentGroup,
            ),
          );
        }
        // 重置
        currentName = '';
        currentLogo = '';
        currentGroup = '';
        currentTvgId = '';
      }
    }
    return channels;
  }
}
