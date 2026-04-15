import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';
import 'channel_list_panel.dart';
import 'number_pad_dialog.dart';
import 'volume_gear_widget.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with TickerProviderStateMixin {
  VideoPlayerController? _controller;
  Channel? _currentChannel;
  bool _isInitialized = false;
  String? _errorMessage;
  late AnimationController _snowAnimationController;
  // 频道列表滑出动画控制器
  late AnimationController _slideAnimationController;
  late Animation<Offset> _slideAnimation;
  bool _isLoading = false;
  bool _showChannelList = false;
  double _volume = 0.5;
  // 音量 OSD 显示控制
  bool _showVolumeOSD = false;
  Timer? _volumeHideTimer;
  // 频道切换提示显示控制
  bool _showChannelOSD = false;
  int _currentChannelIndex = 0;
  Timer? _channelOSDHideTimer;

  @override
  void initState() {
    super.initState();
    debugPrint('[MainScreen] initState 开始');

    // 雪花动画
    _snowAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..repeat();

    // 频道列表滑入滑出动画
    _slideAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _slideAnimation =
        Tween<Offset>(
          begin: const Offset(1.0, 0.0), // 从右侧外部
          end: Offset.zero,
        ).animate(
          CurvedAnimation(
            parent: _slideAnimationController,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
        );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint('[MainScreen] addPostFrameCallback 回调执行');
      if (mounted) {
        _loadLastChannel().catchError((error) {
          debugPrint('[MainScreen] _loadLastChannel 捕获到错误: $error');
          if (mounted) {
            setState(() {
              _errorMessage = '初始化失败: $error';
            });
          }
        });
      }
    });

    debugPrint('[MainScreen] initState 完成');
  }

  Future<void> _loadLastChannel() async {
    if (_isLoading) return;
    _isLoading = true;

    debugPrint('[MainScreen] _loadLastChannel 开始');

    try {
      final provider = context.read<ChannelProvider>();

      // 加载频道列表
      debugPrint('[MainScreen] 开始加载频道列表');
      await provider.loadChannels().timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          debugPrint('[MainScreen] 加载频道列表超时');
          throw Exception('加载频道超时，请检查网络连接');
        },
      );

      debugPrint('[MainScreen] 频道列表加载完成，共 ${provider.channels.length} 个频道');
      if (!mounted) {
        debugPrint('[MainScreen] 组件已卸载，停止加载');
        return;
      }

      // 尝试加载上次观看的频道
      debugPrint('[MainScreen] 尝试加载上次观看的频道');
      final lastChannel = await provider.getLastChannel().timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('[MainScreen] 加载上次观看频道超时');
          return null;
        },
      );

      if (lastChannel != null && mounted) {
        debugPrint('[MainScreen] 找到上次观看的频道: ${lastChannel.name}');
        _playChannel(lastChannel);
      } else {
        debugPrint('[MainScreen] 没有找到上次观看的频道或组件已卸载');
      }
    } catch (e, stackTrace) {
      debugPrint('[MainScreen] 加载上次频道失败: $e');
      debugPrint('[MainScreen] 堆栈跟踪: $stackTrace');
      if (mounted) {
        setState(() {
          _errorMessage = '加载频道失败: $e';
        });
      }
    } finally {
      _isLoading = false;
      debugPrint('[MainScreen] _loadLastChannel 完成');
    }
  }

  void _playChannel(Channel channel, {int retryCount = 0}) {
    debugPrint('[MainScreen] _playChannel 开始: ${channel.name}');
    debugPrint('[MainScreen] 频道 URL: ${channel.url}');
    debugPrint('[MainScreen] 重试次数: $retryCount');

    if (_controller != null) {
      _controller!.removeListener(_onVideoStateChanged);
      _controller!.dispose();
      _controller = null;
    }
    if (!mounted) {
      debugPrint('[MainScreen] 组件已卸载，停止播放');
      return;
    }

    // 获取频道索引并显示OSD
    final provider = context.read<ChannelProvider>();
    final channelIndex = provider.channels.indexWhere(
      (c) => c.id == channel.id,
    );
    if (channelIndex >= 0) {
      _showChannelSwitchOSD(channelIndex + 1);
    }

    setState(() {
      _currentChannel = channel;
      _isInitialized = false;
      _errorMessage = null;
    });

    try {
      debugPrint('[MainScreen] 创建 VideoPlayerController');
      _controller = VideoPlayerController.networkUrl(
        Uri.parse(channel.url),
        formatHint: VideoFormat.hls,
        httpHeaders: {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          'Accept': '*/*',
          'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
          'Accept-Encoding': 'gzip, deflate',
          'Connection': 'keep-alive',
          'Referer': '',
        },
      );

      _controller!.addListener(_onVideoStateChanged);

      debugPrint('[MainScreen] 开始初始化视频播放器');
      _controller!
          .initialize()
          .timeout(
            const Duration(seconds: 20), // 增加超时时间
            onTimeout: () {
              debugPrint('[MainScreen] 视频播放器初始化超时');
              throw Exception('视频播放器初始化超时');
            },
          )
          .then((_) {
            debugPrint('[MainScreen] 视频播放器初始化成功');
            if (mounted && _controller != null) {
              setState(() => _isInitialized = true);
              _controller!.play();
              _controller!.setVolume(_volume);
              context.read<ChannelProvider>().saveLastChannel(channel);
              debugPrint('[MainScreen] 视频播放已开始');
            }
          })
          .catchError((error) {
            debugPrint('[MainScreen] 视频播放器初始化失败: $error');
            if (mounted) {
              // 自动重试机制：最多重试 2 次
              if (retryCount < 2) {
                debugPrint('[MainScreen] 将在 2 秒后自动重试...');
                Future.delayed(const Duration(seconds: 2), () {
                  if (mounted && _currentChannel?.id == channel.id) {
                    _playChannel(channel, retryCount: retryCount + 1);
                  }
                });
              } else {
                setState(() {
                  _errorMessage = '播放失败: $error';
                  _isInitialized = false;
                });
              }
            }
          });
    } catch (e) {
      debugPrint('[MainScreen] 创建视频播放器异常: $e');
      if (mounted) {
        setState(() {
          _errorMessage = '播放器初始化失败: $e';
          _isInitialized = false;
        });
      }
    }
  }

  void _onVideoStateChanged() {
    if (!mounted || _controller == null) return;

    final value = _controller!.value;

    // 检查是否有错误
    if (value.hasError) {
      final error = value.errorDescription;
      debugPrint('[MainScreen] 视频播放错误: $error');

      setState(() {
        _errorMessage = '播放失败: ${error ?? "未知错误"}';
        _isInitialized = false;
      });
    }

    // 检查播放是否结束（对于直播流，这通常意味着连接断开）
    if (value.isInitialized &&
        value.position >= value.duration &&
        value.duration > Duration.zero) {
      debugPrint('[MainScreen] 视频播放结束，可能是直播流连接断开');
      // 对于直播流，如果播放结束，尝试重新播放
      if (_currentChannel != null && mounted) {
        debugPrint('[MainScreen] 尝试重新播放直播流');
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted && _controller != null && _currentChannel != null) {
            _controller!.play();
          }
        });
      }
    }
  }

  void _setVolume(double volume) {
    setState(() {
      _volume = volume;
      _showVolumeOSD = true;
    });
    _controller?.setVolume(volume);
    // 重置自动隐藏定时器
    _resetVolumeHideTimer();
  }

  /// 开始调整音量 — 显示 OSD
  void _onVolumeAdjustStart() {
    _volumeHideTimer?.cancel();
    setState(() => _showVolumeOSD = true);
  }

  /// 结束调整音量 — 启动 3 秒后隐藏
  void _onVolumeAdjustEnd() {
    _resetVolumeHideTimer();
  }

  /// 重置音量 OSD 隐藏定时器（3秒后自动消失）
  void _resetVolumeHideTimer() {
    _volumeHideTimer?.cancel();
    _volumeHideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showVolumeOSD = false);
    });
  }

  /// 显示频道切换 OSD（2秒后自动消失）
  void _showChannelSwitchOSD(int channelNumber) {
    _channelOSDHideTimer?.cancel();
    setState(() {
      _currentChannelIndex = channelNumber;
      _showChannelOSD = true;
    });
    _channelOSDHideTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showChannelOSD = false);
    });
  }

  /// 频道列表展开/收起（带动画）
  void _toggleChannelList() {
    if (_showChannelList) {
      _slideAnimationController.reverse().then((_) {
        if (mounted) setState(() => _showChannelList = false);
      });
    } else {
      setState(() => _showChannelList = true);
      _slideAnimationController.forward();
    }
  }

  void _showSources() => Navigator.pushNamed(context, '/sources');

  /// 显示自定义数字键盘
  void _showNumberPad() {
    final provider = context.read<ChannelProvider>();
    showDialog(
      context: context,
      builder: (_) => NumberPadDialog(
        maxChannel: provider.channels.length,
        onConfirm: (number) {
          final channel = provider.channels[number - 1];
          _playChannel(channel);
          if (_showChannelList) _toggleChannelList();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('切换到: ${channel.name}'),
              duration: const Duration(seconds: 1),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _volumeHideTimer?.cancel();
    _channelOSDHideTimer?.cancel();
    _controller?.removeListener(_onVideoStateChanged);
    _controller?.dispose();
    _snowAnimationController.dispose();
    _slideAnimationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final screenHeight = screenSize.height;
    final screenWidth = screenSize.width;
    // 4:3 视频宽度
    final videoWidth = screenHeight * 4 / 3;
    // 右侧控制面板宽度
    final controlPanelWidth = screenWidth - videoWidth;

    return Scaffold(
      backgroundColor: const Color(0xFF1a1a1a),
      body: Stack(
        children: [
          // 主内容区域
          Row(
            children: [
              // 左侧电视区域
              Container(
                width: videoWidth,
                height: screenHeight,
                color: Colors.black,
                child: _buildTVScreen(),
              ),
              // 右侧控制面板
              SizedBox(
                width: controlPanelWidth,
                child: Container(
                  color: const Color(0xFF2d2d2d),
                  child: _buildControlPanel(controlPanelWidth),
                ),
              ),
            ],
          ),
          // 频道列表滑出面板（带动画）
          if (_showChannelList)
            SlideTransition(
              position: _slideAnimation,
              child: ChannelListPanel(
                panelWidth: controlPanelWidth,
                currentChannel: _currentChannel,
                onChannelTap: (channel) {
                  _playChannel(channel);
                  _toggleChannelList();
                },
                onClose: _toggleChannelList,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTVScreen() {
    return Stack(
      children: [
        Center(child: _buildScreenContent()),
        // 底部频道名称
        if (_currentChannel != null)
          Positioned(
            bottom: 15,
            left: 15,
            right: 15,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.tv, color: Colors.white70, size: 14),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _currentChannel!.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        // 频道切换 OSD（荧光绿数字化字体，右上角，2秒后自动消失）
        if (_showChannelOSD)
          Positioned(
            top: 20,
            right: 20,
            child: AnimatedOpacity(
              opacity: _showChannelOSD ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'CH ${_currentChannelIndex.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    color: Colors.greenAccent.shade400,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                    shadows: [
                      Shadow(
                        color: Colors.greenAccent.withValues(alpha: 0.8),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // 音量调整 OSD（老式电视荧光进度条，3秒后自动消失）
        if (_showVolumeOSD)
          Positioned(
            bottom: 50,
            left: 0,
            right: 0,
            child: AnimatedOpacity(
              opacity: _showVolumeOSD ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 300),
              child: TVVolumeOSD(volume: _volume),
            ),
          ),
      ],
    );
  }

  Widget _buildScreenContent() {
    if (_currentChannel == null) return _buildSnowScreen();
    if (_errorMessage != null) return _buildErrorScreen();
    if (!_isInitialized) return _buildLoadingScreen();

    return AspectRatio(
      aspectRatio: _controller!.value.aspectRatio,
      child: VideoPlayer(_controller!),
    );
  }

  Widget _buildSnowScreen() {
    return AnimatedBuilder(
      animation: _snowAnimationController,
      builder: (context, child) {
        return CustomPaint(
          painter: SnowPainter(),
          child: const SizedBox(
            width: double.infinity,
            height: double.infinity,
            child: Center(
              child: Text(
                'NO SIGNAL',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 6,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLoadingScreen() {
    return Container(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 12),
            Text(
              _currentChannel?.name ?? '加载中...',
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorScreen() {
    return Container(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 40),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _currentChannel?.name ?? '',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 16),
            // 重试按钮
            ElevatedButton.icon(
              onPressed: () {
                if (_currentChannel != null) {
                  debugPrint('[MainScreen] 用户点击重试按钮');
                  _playChannel(_currentChannel!);
                }
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试播放'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blueAccent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlPanel(double panelWidth) {
    // 根据面板宽度自适应按钮大小
    final buttonSize = (panelWidth * 0.35).clamp(50.0, 80.0);
    final iconSize = buttonSize * 0.35;
    final fontSize = buttonSize * 0.125;
    final spacing = buttonSize * 0.25;

    return SingleChildScrollView(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildTVButton(
            Icons.list_rounded,
            '频道',
            _toggleChannelList,
            buttonSize,
            iconSize,
            fontSize,
          ),
          SizedBox(height: spacing),
          _buildTVButton(
            Icons.settings_input_antenna_rounded,
            '源',
            _showSources,
            buttonSize,
            iconSize,
            fontSize,
          ),
          SizedBox(height: spacing),
          _buildTVButton(
            Icons.dialpad_rounded,
            '序号',
            _showNumberPad,
            buttonSize,
            iconSize,
            fontSize,
          ),
          SizedBox(height: spacing * 1.5),
          // 齿轮音量控制（露出上半节）
          VolumeGearWidget(
            volume: _volume,
            onVolumeChanged: _setVolume,
            onAdjustStart: _onVolumeAdjustStart,
            onAdjustEnd: _onVolumeAdjustEnd,
          ),
        ],
      ),
    );
  }

  Widget _buildTVButton(
    IconData icon,
    String label,
    VoidCallback onTap,
    double size,
    double iconSize,
    double fontSize,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4a4a4a), Color(0xFF2d2d2d), Color(0xFF1a1a1a)],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 8,
              offset: const Offset(3, 3),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.1),
              blurRadius: 4,
              offset: const Offset(-1, -1),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: iconSize),
            SizedBox(height: size * 0.025),
            Text(
              label,
              style: TextStyle(
                color: Colors.white70,
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 雪花效果画笔
class SnowPainter extends CustomPainter {
  final Random _random = Random();
  static const int _maxDots = 8000;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (int i = 0; i < _maxDots; i++) {
      final x = _random.nextDouble() * size.width;
      final y = _random.nextDouble() * size.height;
      final brightness = _random.nextInt(256);
      paint.color = Color.fromRGBO(brightness, brightness, brightness, 1);
      canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
