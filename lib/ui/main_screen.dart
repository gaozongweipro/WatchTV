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

class _MainScreenState extends State<MainScreen>
    with TickerProviderStateMixin {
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

  @override
  void initState() {
    super.initState();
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
    _slideAnimation = Tween<Offset>(
      begin: const Offset(1.0, 0.0), // 从右侧外部
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideAnimationController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLastChannel();
    });
  }

  Future<void> _loadLastChannel() async {
    if (_isLoading) return;
    _isLoading = true;

    try {
      final provider = context.read<ChannelProvider>();
      await provider.loadChannels().timeout(
        const Duration(seconds: 10),
        onTimeout: () => debugPrint('加载频道超时'),
      );
      if (!mounted) return;

      final lastChannel = await provider.getLastChannel().timeout(
        const Duration(seconds: 5),
        onTimeout: () => null,
      );
      if (lastChannel != null && mounted) _playChannel(lastChannel);
    } catch (e) {
      debugPrint('加载上次频道失败: $e');
    } finally {
      _isLoading = false;
    }
  }

  void _playChannel(Channel channel) {
    if (_controller != null) {
      _controller!.removeListener(_onVideoStateChanged);
      _controller!.dispose();
      _controller = null;
    }
    if (!mounted) return;

    setState(() {
      _currentChannel = channel;
      _isInitialized = false;
      _errorMessage = null;
    });

    try {
      _controller = VideoPlayerController.networkUrl(
        Uri.parse(channel.url),
        formatHint: VideoFormat.hls,
        httpHeaders: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        },
      );
      _controller!.addListener(_onVideoStateChanged);
      _controller!
          .initialize()
          .timeout(const Duration(seconds: 15),
              onTimeout: () => throw Exception('初始化超时'))
          .then((_) {
        if (mounted && _controller != null) {
          setState(() => _isInitialized = true);
          _controller!.play();
          _controller!.setVolume(_volume);
          context.read<ChannelProvider>().saveLastChannel(channel);
        }
      }).catchError((error) {
        if (mounted) {
          setState(() {
            _errorMessage = '播放失败';
            _isInitialized = false;
          });
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = '播放器初始化失败';
          _isInitialized = false;
        });
      }
    }
  }

  void _onVideoStateChanged() {
    if (!mounted || _controller == null) return;
    if (_controller!.value.hasError) {
      setState(() {
        _errorMessage = '播放失败';
        _isInitialized = false;
      });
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
            Text(_errorMessage!,
                style: const TextStyle(color: Colors.white, fontSize: 14)),
            const SizedBox(height: 8),
            Text(_currentChannel?.name ?? '',
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildControlPanel(double panelWidth) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildTVButton(Icons.list_rounded, '频道', _toggleChannelList),
        const SizedBox(height: 20),
        _buildTVButton(Icons.settings_input_antenna_rounded, '源', _showSources),
        const SizedBox(height: 20),
        _buildTVButton(Icons.dialpad_rounded, '序号', _showNumberPad),
        const SizedBox(height: 30),
        // 齿轮音量控制（露出上半节）
        VolumeGearWidget(
          volume: _volume,
          onVolumeChanged: _setVolume,
          onAdjustStart: _onVolumeAdjustStart,
          onAdjustEnd: _onVolumeAdjustEnd,
        ),
      ],
    );
  }

  Widget _buildTVButton(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 80,
        height: 80,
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
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                    fontWeight: FontWeight.bold)),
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
