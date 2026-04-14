import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:provider/provider.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';

class VideoPlayerScreen extends StatefulWidget {
  final Channel channel;
  final List<Channel>? playlist;

  const VideoPlayerScreen({super.key, required this.channel, this.playlist});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen>
    with WidgetsBindingObserver {
  late VideoPlayerController _controller;
  late Channel _currentChannel;
  late List<Channel> _playlist;
  List<Channel> _channelSources = [];
  int _currentIndex = 0;

  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _showControls = true;
  bool _isFullScreen = false;
  double _volume = 1.0;
  bool _isMuted = false;
  String? _errorMessage;
  bool _isAutoRefresh = true;
  bool _autoRotate = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentChannel = widget.channel;
    _playlist = widget.playlist ?? [widget.channel];
    _currentIndex = _playlist.indexWhere((c) => c.id == widget.channel.id);
    if (_currentIndex < 0) _currentIndex = 0;

    _initializePlayer();
    _loadChannelSources();

    // 自动隐藏控制栏
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() => _showControls = false);
      }
    });
  }

  @override
  void didChangeMetrics() {
    // 监听设备方向变化
    if (_autoRotate) {
      final view = View.of(context);
      final size = view.physicalSize / view.devicePixelRatio;
      final isLandscape = size.width > size.height;

      if (isLandscape != _isFullScreen) {
        setState(() {
          _isFullScreen = isLandscape;
        });
      }
    }
  }

  Future<void> _loadChannelSources() async {
    final provider = context.read<ChannelProvider>();
    final sources = await provider.getChannelSources(_currentChannel.name);
    if (mounted) {
      setState(() {
        _channelSources = sources;
      });
    }
  }

  void _initializePlayer() {
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(_currentChannel.url),
      httpHeaders: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      },
    );

    _controller
        .initialize()
        .then((_) {
          if (mounted) {
            setState(() {
              _isInitialized = true;
              _isPlaying = true;
              _errorMessage = null;
            });
            _controller.play();
            _controller.setVolume(_volume);
          }
        })
        .catchError((error) {
          if (mounted) {
            setState(() {
              _errorMessage = '播放失败: $error';
              _isInitialized = false;
            });

            // 自动刷新源
            if (_isAutoRefresh) {
              _autoRefreshSource();
            }
          }
        });

    _controller.addListener(_videoListener);
  }

  void _videoListener() {
    if (!mounted) return;

    final isPlaying = _controller.value.isPlaying;
    if (isPlaying != _isPlaying) {
      setState(() => _isPlaying = isPlaying);
    }

    // 检查播放错误
    if (_controller.value.hasError) {
      setState(() {
        _errorMessage = _controller.value.errorDescription;
      });

      if (_isAutoRefresh) {
        _autoRefreshSource();
      }
    }
  }

  void _disposePlayer() {
    _controller.removeListener(_videoListener);
    _controller.dispose();
  }

  void _refreshPlayer() {
    setState(() {
      _isInitialized = false;
      _errorMessage = null;
    });
    _disposePlayer();
    _initializePlayer();
  }

  void _autoRefreshSource() async {
    // 获取同名频道的所有源
    if (_channelSources.isEmpty) {
      await _loadChannelSources();
    }

    // 查找其他可用的源
    final otherSources = _channelSources
        .where((c) => c.id != _currentChannel.id)
        .toList();

    if (otherSources.isNotEmpty) {
      // 切换到其他源
      final nextChannel = otherSources.first;
      _switchChannel(nextChannel);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('自动切换到备用源'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _switchChannel(Channel channel) {
    // 先停止当前播放
    _controller.pause();

    setState(() {
      _currentChannel = channel;
      _isInitialized = false;
      _errorMessage = null;
    });

    // 先 dispose 旧的 controller
    _controller.removeListener(_videoListener);
    _controller.dispose();

    // 再创建新的 controller
    _initializePlayer();
  }

  void _playNext() {
    if (_currentIndex < _playlist.length - 1) {
      _currentIndex++;
      _switchChannel(_playlist[_currentIndex]);
    }
  }

  void _playPrevious() {
    if (_currentIndex > 0) {
      _currentIndex--;
      _switchChannel(_playlist[_currentIndex]);
    }
  }

  void _togglePlayPause() {
    if (_isPlaying) {
      _controller.pause();
    } else {
      _controller.play();
    }
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _controller.setVolume(_isMuted ? 0 : _volume);
    });
  }

  void _setVolume(double volume) {
    setState(() {
      _volume = volume;
      _isMuted = volume == 0;
      _controller.setVolume(volume);
    });
  }

  void _toggleFullScreen() {
    setState(() {
      _isFullScreen = !_isFullScreen;
    });

    if (_isFullScreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });

    if (_showControls) {
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted && _showControls) {
          setState(() => _showControls = false);
        }
      });
    }
  }

  void _showChannelList() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '频道列表',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    Navigator.pop(context);
                    _refreshPlayer();
                  },
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: ListView.builder(
                itemCount: _playlist.length,
                itemBuilder: (context, index) {
                  final channel = _playlist[index];
                  final isCurrent = channel.id == _currentChannel.id;

                  return ListTile(
                    leading: Icon(
                      Icons.tv,
                      color: isCurrent
                          ? Theme.of(context).primaryColor
                          : Colors.grey,
                    ),
                    title: Text(
                      channel.name,
                      style: TextStyle(
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isCurrent
                            ? Theme.of(context).primaryColor
                            : null,
                      ),
                    ),
                    subtitle: Text(
                      channel.group,
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: isCurrent
                        ? const Icon(
                            Icons.play_circle_filled,
                            color: Colors.green,
                          )
                        : null,
                    onTap: () {
                      Navigator.pop(context);
                      _currentIndex = index;
                      _switchChannel(channel);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSourceList() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '切换源',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () async {
                    await _loadChannelSources();
                    if (mounted) {
                      setState(() {});
                    }
                  },
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: _channelSources.isEmpty
                  ? const Center(child: Text('暂无其他可用源'))
                  : ListView.builder(
                      itemCount: _channelSources.length,
                      itemBuilder: (context, index) {
                        final source = _channelSources[index];
                        final isCurrent = source.id == _currentChannel.id;

                        return ListTile(
                          leading: Icon(
                            isCurrent
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            color: isCurrent ? Colors.green : Colors.grey,
                          ),
                          title: Text(
                            '源 ${index + 1}',
                            style: TextStyle(
                              fontWeight: isCurrent
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isCurrent ? Colors.green : null,
                            ),
                          ),
                          subtitle: Text(
                            source.url,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: isCurrent
                              ? const Text(
                                  '当前',
                                  style: TextStyle(
                                    color: Colors.green,
                                    fontSize: 12,
                                  ),
                                )
                              : null,
                          onTap: () {
                            Navigator.pop(context);
                            if (!isCurrent) {
                              _switchChannel(source);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('已切换到源 ${index + 1}'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSettings() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '播放设置',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            SwitchListTile(
              title: const Text('自动切换备用源'),
              subtitle: const Text('当前源播放失败时自动切换'),
              value: _isAutoRefresh,
              onChanged: (value) {
                setState(() => _isAutoRefresh = value);
                Navigator.pop(context);
              },
            ),
            SwitchListTile(
              title: const Text('自动横竖屏'),
              subtitle: const Text('根据设备方向自动切换'),
              value: _autoRotate,
              onChanged: (value) {
                setState(() => _autoRotate = value);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text('手动刷新'),
              subtitle: const Text('重新加载当前视频源'),
              onTap: () {
                Navigator.pop(context);
                _refreshPlayer();
              },
            ),
            ListTile(
              leading: const Icon(Icons.screen_rotation),
              title: const Text('切换横竖屏'),
              onTap: () {
                Navigator.pop(context);
                _toggleFullScreen();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));

    if (duration.inHours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposePlayer();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _isFullScreen
          ? null
          : AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(
                _currentChannel.name,
                style: const TextStyle(color: Colors.white),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.list),
                  onPressed: _showChannelList,
                ),
                IconButton(
                  icon: const Icon(Icons.swap_horiz),
                  onPressed: _showSourceList,
                  tooltip: '切换源',
                ),
                IconButton(
                  icon: const Icon(Icons.settings),
                  onPressed: _showSettings,
                ),
              ],
            ),
      body: GestureDetector(
        onTap: _toggleControls,
        child: Stack(
          children: [
            // 视频播放器
            Center(child: _buildVideoPlayer()),

            // 控制栏
            if (_showControls) _buildControls(),

            // 频道信息
            if (_showControls) _buildChannelInfo(),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoPlayer() {
    if (_errorMessage != null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 64),
          const SizedBox(height: 16),
          Text(
            _errorMessage!,
            style: const TextStyle(color: Colors.white),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _refreshPlayer,
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: _showSourceList,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('换源'),
              ),
            ],
          ),
        ],
      );
    }

    if (!_isInitialized) {
      return const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text('正在加载视频...', style: TextStyle(color: Colors.white)),
        ],
      );
    }

    return AspectRatio(
      aspectRatio: _controller.value.aspectRatio,
      child: VideoPlayer(_controller),
    );
  }

  Widget _buildControls() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black.withValues(alpha: 0.8), Colors.transparent],
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 进度条
            if (_isInitialized)
              VideoProgressIndicator(
                _controller,
                allowScrubbing: true,
                colors: VideoProgressColors(
                  playedColor: Theme.of(context).primaryColor,
                  bufferedColor: Colors.white30,
                  backgroundColor: Colors.white10,
                ),
              ),

            const SizedBox(height: 8),

            // 控制按钮
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 上一个
                IconButton(
                  icon: const Icon(Icons.skip_previous, color: Colors.white),
                  onPressed: _currentIndex > 0 ? _playPrevious : null,
                ),

                // 刷新
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: _refreshPlayer,
                ),

                // 播放/暂停
                IconButton(
                  icon: Icon(
                    _isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled,
                    color: Colors.white,
                    size: 48,
                  ),
                  onPressed: _togglePlayPause,
                ),

                // 换源
                IconButton(
                  icon: const Icon(Icons.swap_horiz, color: Colors.white),
                  onPressed: _showSourceList,
                ),

                // 下一个
                IconButton(
                  icon: const Icon(Icons.skip_next, color: Colors.white),
                  onPressed: _currentIndex < _playlist.length - 1
                      ? _playNext
                      : null,
                ),
              ],
            ),

            const SizedBox(height: 8),

            // 音量控制
            Row(
              children: [
                GestureDetector(
                  onTap: _toggleMute,
                  child: Icon(
                    _isMuted ? Icons.volume_off : Icons.volume_up,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _volume,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    activeColor: Theme.of(context).primaryColor,
                    inactiveColor: Colors.white30,
                    onChanged: _setVolume,
                  ),
                ),
                const Icon(Icons.volume_up, color: Colors.white, size: 20),
              ],
            ),

            // 时间显示
            if (_isInitialized)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(_controller.value.position),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  Text(
                    _formatDuration(_controller.value.duration),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelInfo() {
    return Positioned(
      top: _isFullScreen ? 16 : 0,
      left: 16,
      right: 16,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _currentChannel.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_currentChannel.group} • ${_currentIndex + 1}/${_playlist.length}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.fullscreen, color: Colors.white),
              onPressed: _toggleFullScreen,
            ),
          ],
        ),
      ),
    );
  }
}
