import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../services/database_service.dart';

/// 频道可行性验证服务
/// 在后台异步验证频道 URL 是否可达，不阻塞 UI
class ChannelValidatorService {
  final Dio _dio = Dio();
  final DatabaseService _db = DatabaseService();

  // 最大并发验证数
  static const int _maxConcurrent = 5;
  // 单个频道验证超时时间
  static const Duration _timeout = Duration(seconds: 5);

  bool _isValidating = false;
  int _validatedCount = 0;
  int _totalCount = 0;

  bool get isValidating => _isValidating;
  int get validatedCount => _validatedCount;
  int get totalCount => _totalCount;
  /// 验证进度百分比（0.0 ~ 1.0）
  double get progress =>
      _totalCount > 0 ? _validatedCount / _totalCount : 0.0;

  /// 后台批量验证所有频道的可达性
  /// [onProgress] 回调用于报告验证进度
  /// [onComplete] 回调用于报告验证完成
  Future<void> validateAllChannels({
    void Function(int validated, int total)? onProgress,
    void Function(int available, int unavailable)? onComplete,
  }) async {
    if (_isValidating) return; // 防止重复启动

    _isValidating = true;
    _validatedCount = 0;

    try {
      final channels = await _db.getChannels();
      _totalCount = channels.length;

      if (_totalCount == 0) {
        _isValidating = false;
        onComplete?.call(0, 0);
        return;
      }

      int availableCount = 0;
      int unavailableCount = 0;

      // 使用信号量控制并发数
      final semaphore = _Semaphore(_maxConcurrent);
      final futures = <Future>[];

      for (var channel in channels) {
        final future = semaphore.acquire().then((_) async {
          try {
            final isAvailable = await _checkUrl(channel.url);

            // 更新数据库中的可用性状态
            if (channel.id != null) {
              await _db.updateChannelAvailability(channel.id!, isAvailable);
            }

            if (isAvailable) {
              availableCount++;
            } else {
              unavailableCount++;
            }
          } catch (e) {
            // 验证异常视为不可用
            if (channel.id != null) {
              await _db.updateChannelAvailability(channel.id!, false);
            }
            unavailableCount++;
          } finally {
            _validatedCount++;
            onProgress?.call(_validatedCount, _totalCount);
            semaphore.release();
          }
        });
        futures.add(future);
      }

      // 等待所有验证完成
      await Future.wait(futures);

      onComplete?.call(availableCount, unavailableCount);
    } catch (e) {
      debugPrint('[ChannelValidator] 批量验证失败: $e');
    } finally {
      _isValidating = false;
    }
  }

  /// 验证单个 URL 是否可达
  /// 使用 HEAD 请求探测，失败则退回 GET 请求（截断响应）
  Future<bool> _checkUrl(String url) async {
    try {
      // 优先用 HEAD 请求（轻量）
      final response = await _dio.head(
        url,
        options: Options(
          sendTimeout: _timeout,
          receiveTimeout: _timeout,
          followRedirects: true,
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
          },
        ),
      );
      return response.statusCode != null &&
          response.statusCode! >= 200 &&
          response.statusCode! < 400;
    } on DioException {
      // HEAD 不支持时，尝试 GET 请求（只读取少量字节）
      try {
        final response = await _dio.get(
          url,
          options: Options(
            sendTimeout: _timeout,
            receiveTimeout: _timeout,
            followRedirects: true,
            responseType: ResponseType.stream,
            headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            },
          ),
        );
        // 只要能连接上就算可用，立即取消流
        final statusCode = response.statusCode ?? 0;
        return statusCode >= 200 && statusCode < 400;
      } catch (_) {
        return false;
      }
    }
  }
}

/// 简易信号量，用于控制并发数
class _Semaphore {
  final int _maxCount;
  int _currentCount = 0;
  final _waitQueue = <Completer<void>>[];

  _Semaphore(this._maxCount);

  Future<void> acquire() async {
    if (_currentCount < _maxCount) {
      _currentCount++;
      return;
    }
    final completer = Completer<void>();
    _waitQueue.add(completer);
    return completer.future;
  }

  void release() {
    if (_waitQueue.isNotEmpty) {
      final completer = _waitQueue.removeAt(0);
      completer.complete();
    } else {
      _currentCount--;
    }
  }
}
