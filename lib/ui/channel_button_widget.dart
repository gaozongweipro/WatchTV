import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/channel.dart';

/// 仿真风格的频道按钮组件
/// 参考音量旋钮的设计，具有 3D 立体效果和交互反馈
class ChannelButtonWidget extends StatefulWidget {
  final Channel channel;
  final int number;
  final bool isCurrent;
  final String? epgTitle;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback? onFavoriteToggle;

  const ChannelButtonWidget({
    super.key,
    required this.channel,
    required this.number,
    required this.isCurrent,
    this.epgTitle,
    required this.isFavorite,
    required this.onTap,
    this.onFavoriteToggle,
  });

  @override
  State<ChannelButtonWidget> createState() => _ChannelButtonWidgetState();
}

class _ChannelButtonWidgetState extends State<ChannelButtonWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    setState(() => _isPressed = true);
    _animationController.forward();
    HapticFeedback.lightImpact();
  }

  void _onTapUp(TapUpDetails details) {
    setState(() => _isPressed = false);
    _animationController.reverse();
    widget.onTap();
  }

  void _onTapCancel() {
    setState(() => _isPressed = false);
    _animationController.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: AnimatedBuilder(
        animation: _animationController,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: Container(
              height: 64,
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: CustomPaint(
                painter: _ChannelButtonPainter(
                  isCurrent: widget.isCurrent,
                  isPressed: _isPressed,
                  isAvailable: widget.channel.isAvailable,
                  glowIntensity: _glowAnimation.value,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      // 频道号圆形指示器
                      _buildNumberIndicator(),
                      const SizedBox(width: 10),
                      // Logo
                      _buildLogo(),
                      const SizedBox(width: 10),
                      // 频道名 + EPG
                      Expanded(child: _buildChannelInfo()),
                      // 右侧状态指示
                      _buildStatusIndicators(),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 构建频道号圆形指示器
  Widget _buildNumberIndicator() {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.isCurrent
              ? [
                  Colors.green.shade400,
                  Colors.green.shade600,
                  Colors.green.shade800,
                ]
              : [
                  const Color(0xFF4a4a4a),
                  const Color(0xFF3a3a3a),
                  const Color(0xFF2a2a2a),
                ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 4,
            offset: const Offset(2, 2),
          ),
          if (widget.isCurrent)
            BoxShadow(
              color: Colors.green.withValues(alpha: 0.4),
              blurRadius: 8,
              spreadRadius: 1,
            ),
        ],
      ),
      child: Center(
        child: Text(
          '${widget.number}',
          style: TextStyle(
            color: widget.isCurrent ? Colors.white : Colors.white70,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 2),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建频道 Logo
  Widget _buildLogo() {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.isCurrent
              ? [
                  Colors.green.withValues(alpha: 0.3),
                  Colors.green.withValues(alpha: 0.1),
                ]
              : [const Color(0xFF3a3a3a), const Color(0xFF2a2a2a)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 3,
            offset: const Offset(1, 1),
          ),
          const BoxShadow(
            color: Color(0x40FFFFFF),
            blurRadius: 2,
            offset: Offset(-1, -1),
          ),
        ],
      ),
      child: widget.channel.logo.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: CachedNetworkImage(
                imageUrl: widget.channel.logo,
                fit: BoxFit.cover,
                memCacheWidth: 64,
                memCacheHeight: 64,
                httpHeaders: const {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 11) AppleWebKit/537.36',
                  'Referer': '',
                },
                placeholder: (_, __) => _buildLogoFallback(),
                errorWidget: (_, __, ___) => _buildLogoFallback(),
              ),
            )
          : _buildLogoFallback(),
    );
  }

  /// Logo 回退显示
  Widget _buildLogoFallback() {
    final initial = widget.channel.name.isNotEmpty
        ? widget.channel.name[0]
        : '?';
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          color: widget.isCurrent ? Colors.green : Colors.white54,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// 构建频道信息
  Widget _buildChannelInfo() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.channel.name,
          style: TextStyle(
            color: widget.isCurrent ? Colors.green : Colors.white,
            fontWeight: widget.isCurrent ? FontWeight.bold : FontWeight.w500,
            fontSize: 14,
            shadows: [
              Shadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 2),
            ],
          ),
          overflow: TextOverflow.ellipsis,
        ),
        if (widget.epgTitle != null && widget.epgTitle!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '正在播放: ${widget.epgTitle}',
              style: TextStyle(
                color: widget.isCurrent
                    ? Colors.green.shade200
                    : Colors.white38,
                fontSize: 10,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }

  /// 构建状态指示器
  Widget _buildStatusIndicators() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 收藏按钮
        if (widget.isFavorite)
          GestureDetector(
            onTap: widget.onFavoriteToggle,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.red.withValues(alpha: 0.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.3),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: const Icon(Icons.favorite, color: Colors.red, size: 16),
            ),
          ),
        const SizedBox(width: 8),
        // 可用性状态指示器
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: widget.channel.isAvailable
                  ? [
                      Colors.greenAccent.shade400,
                      Colors.green,
                      Colors.green.shade800,
                    ]
                  : [
                      Colors.redAccent.shade200,
                      Colors.red,
                      Colors.red.shade800,
                    ],
            ),
            boxShadow: [
              BoxShadow(
                color: (widget.channel.isAvailable ? Colors.green : Colors.red)
                    .withValues(alpha: 0.6),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 仿真频道按钮画笔
class _ChannelButtonPainter extends CustomPainter {
  final bool isCurrent;
  final bool isPressed;
  final bool isAvailable;
  final double glowIntensity;

  _ChannelButtonPainter({
    required this.isCurrent,
    required this.isPressed,
    required this.isAvailable,
    required this.glowIntensity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));

    // 1. 绘制外阴影（浮起效果）
    if (!isPressed) {
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawRRect(rrect.shift(const Offset(2, 2)), shadowPaint);

      // 高光边（左上角）
      final highlightPaint = Paint()
        ..color = const Color(0x40FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawRRect(rrect.shift(const Offset(-1, -1)), highlightPaint);
    }

    // 2. 绘制背景渐变
    final List<Color> bgColors;
    if (isCurrent) {
      bgColors = [
        const Color(0xFF2d4a2d),
        const Color(0xFF1a3a1a),
        const Color(0xFF0d2d0d),
      ];
    } else if (isPressed) {
      bgColors = [
        const Color(0xFF4a4a4a),
        const Color(0xFF3a3a3a),
        const Color(0xFF2a2a2a),
      ];
    } else {
      bgColors = [
        const Color(0xFF3d3d3d),
        const Color(0xFF2d2d2d),
        const Color(0xFF1d1d1d),
      ];
    }

    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: bgColors,
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    // 3. 绘制内凹边框（立体感）
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    // 外边框（暗）
    borderPaint.color = const Color(0xFF555555);
    canvas.drawRRect(rrect, borderPaint);

    // 内边框（亮，左上）
    final innerRect = rect.deflate(1.5);
    final innerRRect = RRect.fromRectAndRadius(
      innerRect,
      const Radius.circular(10.5),
    );
    borderPaint.color = const Color(0x60FFFFFF);
    canvas.drawRRect(innerRRect, borderPaint..strokeWidth = 0.8);

    // 4. 如果是当前频道，绘制发光效果
    if (isCurrent && glowIntensity > 0) {
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.green.withValues(alpha: 0.3 * glowIntensity),
            Colors.green.withValues(alpha: 0.1 * glowIntensity),
            Colors.transparent,
          ],
        ).createShader(rect);
      canvas.drawRRect(rrect, glowPaint);
    }

    // 5. 绘制底部凹槽纹理（类似音量旋钮的齿纹）
    final groovePaint = Paint()
      ..color = const Color(0xFF222222)
      ..strokeWidth = 0.5;

    for (int i = 0; i < 3; i++) {
      final y = size.height - 8 - (i * 3);
      canvas.drawLine(Offset(12, y), Offset(size.width - 12, y), groovePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ChannelButtonPainter oldDelegate) {
    return oldDelegate.isCurrent != isCurrent ||
        oldDelegate.isPressed != isPressed ||
        oldDelegate.isAvailable != isAvailable ||
        oldDelegate.glowIntensity != glowIntensity;
  }
}

/// 简化版频道按钮（用于紧凑列表）
class CompactChannelButton extends StatelessWidget {
  final Channel channel;
  final int number;
  final bool isCurrent;
  final VoidCallback onTap;

  const CompactChannelButton({
    super.key,
    required this.channel,
    required this.number,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        height: 48,
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isCurrent
                ? [Colors.green.shade800, Colors.green.shade900]
                : [const Color(0xFF3a3a3a), const Color(0xFF2a2a2a)],
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 4,
              offset: const Offset(2, 2),
            ),
            if (isCurrent)
              BoxShadow(
                color: Colors.green.withValues(alpha: 0.3),
                blurRadius: 8,
              ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              // 频道号
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isCurrent
                      ? Colors.green.shade600
                      : const Color(0xFF4a4a4a),
                ),
                child: Center(
                  child: Text(
                    '$number',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // 频道名
              Expanded(
                child: Text(
                  channel.name,
                  style: TextStyle(
                    color: isCurrent ? Colors.white : Colors.white70,
                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // 状态指示
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: channel.isAvailable
                      ? Colors.green
                      : Colors.red.shade400,
                  boxShadow: [
                    BoxShadow(
                      color: (channel.isAvailable ? Colors.green : Colors.red)
                          .withValues(alpha: 0.5),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
