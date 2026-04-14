import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 拟真齿轮音量控制器
/// 横向露出一节齿轮，通过左右滑动旋转齿轮来调整音量
class VolumeGearWidget extends StatefulWidget {
  final double volume; // 0.0 ~ 1.0
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback? onAdjustStart; // 开始调整
  final VoidCallback? onAdjustEnd; // 结束调整

  const VolumeGearWidget({
    super.key,
    required this.volume,
    required this.onVolumeChanged,
    this.onAdjustStart,
    this.onAdjustEnd,
  });

  @override
  State<VolumeGearWidget> createState() => _VolumeGearWidgetState();
}

class _VolumeGearWidgetState extends State<VolumeGearWidget> {
  double _rotation = 0; // 齿轮旋转角度
  int _lastHapticStep = 0; // 上次震动的步进值

  @override
  void initState() {
    super.initState();
    _rotation = widget.volume * 4 * pi; // 音量映射到旋转角度
  }

  @override
  void didUpdateWidget(VolumeGearWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.volume != widget.volume) {
      _rotation = widget.volume * 4 * pi;
    }
  }

  void _onPanStart(DragStartDetails details) {
    widget.onAdjustStart?.call();
  }

  void _onPanUpdate(DragUpdateDetails details) {
    setState(() {
      // 竖向向上和横向向右代表变大
      double delta = details.delta.dx - details.delta.dy;
      _rotation += delta * 0.04;
      
      // 旋转角度限制并映射回音量（0-1）
      double newVolume = (_rotation / (4 * pi)).clamp(0.0, 1.0);
      _rotation = newVolume * 4 * pi; // 严格限制 rotation

      // 细腻震动反馈
      int step = (newVolume * 50).round();
      if (step != _lastHapticStep) {
        _lastHapticStep = step;
        HapticFeedback.lightImpact();
      }

      widget.onVolumeChanged(newVolume);
    });
  }

  void _onPanEnd(DragEndDetails details) {
    widget.onAdjustEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: _onPanStart,
      onPanUpdate: _onPanUpdate,
      onPanEnd: _onPanEnd,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: Colors.transparent, // 扩大点击区域
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // 拟真旋钮
            SizedBox(
              width: 80,
              height: 80,
              child: CustomPaint(
                painter: _KnobPainter(rotation: _rotation),
              ),
            ),
            const SizedBox(width: 14),
            // VOLUME 文字
            const Text(
              'VOLUME',
              style: TextStyle(
                color: Color(0xFFa0a0a0),
                fontSize: 16,
                letterSpacing: 3.0,
                // 复古无衬线字体风格
                fontWeight: FontWeight.w500,
                fontFamily: 'sans-serif',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 拟真旋钮画笔
class _KnobPainter extends CustomPainter {
  final double rotation;

  _KnobPainter({required this.rotation});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final center = Offset(centerX, centerY);

    // 半径参数
    final double holeRadius = size.width / 2;
    final double knobOuterRadius = holeRadius * 0.85;
    final double knobDomeRadius = holeRadius * 0.55;

    // 1. 绘制底层凹槽 (深色内凹)
    final holePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF111111), // 底部最深处
          const Color(0xFF2a2a2a),
          const Color(0xFF444444), // 外边缘
        ],
        stops: const [0.7, 0.9, 1.0],
        // 光源在左上角，阴影偏移
        focal: Alignment(-0.2, -0.2), 
      ).createShader(Rect.fromCircle(center: center, radius: holeRadius));
    canvas.drawCircle(center, holeRadius, holePaint);

    // 凹槽内缘的一圈深黑色阴影边线，增加真实感
    canvas.drawCircle(
      center, 
      holeRadius, 
      Paint()
        ..color = Colors.black87
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
    );

    // --- 开始绘制旋转部分 ---
    canvas.save();
    canvas.translate(centerX, centerY);
    canvas.rotate(rotation);
    canvas.translate(-centerX, -centerY);

    // 2. 旋钮主体底座边缘阴影
    canvas.drawCircle(
      center.translate(1, 1), 
      knobOuterRadius, 
      Paint()
        ..color = Colors.black.withValues(alpha: 0.8)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0)
    );

    // 3. 旋钮侧边齿纹 (Ribbed edge)
    // 底色
    final ribbedBasePaint = Paint()
      ..color = const Color(0xFF555555)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, knobOuterRadius, ribbedBasePaint);

    // 齿纹线条
    final int teethCount = 60;
    final toothPaint = Paint()
      ..color = const Color(0xFF333333)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final highlightToothPaint = Paint()
      ..color = const Color(0xFF777777)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < teethCount; i++) {
      final angle = (2 * pi / teethCount) * i;
      final x1 = centerX + cos(angle) * (knobDomeRadius);
      final y1 = centerY + sin(angle) * (knobDomeRadius);
      final x2 = centerX + cos(angle) * knobOuterRadius;
      final y2 = centerY + sin(angle) * knobOuterRadius;
      
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), toothPaint);
      // 高光线紧贴暗线，做出立体沟壑
      canvas.drawLine(
        Offset(x1 + cos(angle + 0.02)*1, y1 + sin(angle + 0.02)*1), 
        Offset(x2 + cos(angle + 0.02)*1, y2 + sin(angle + 0.02)*1), 
        highlightToothPaint
      );
    }

    // 齿轮外侧加个暗圈包裹
    canvas.drawCircle(
      center, 
      knobOuterRadius, 
      Paint()
        ..color = const Color(0xFF222222)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
    );

    // 4. 白色/奶白色圆顶盖 (Dome)
    final domePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFFFFF), // 高光点极白
          const Color(0xFFEEEEEE), // 主体奶白
          const Color(0xFFCCCCCC), // 边缘变灰表现球面
          const Color(0xFFAAAAAA), // 底部阴影
        ],
        stops: const [0.0, 0.4, 0.85, 1.0],
        center: const Alignment(-0.3, -0.3), // 高光在左上方
        focal: const Alignment(-0.3, -0.3),
        focalRadius: 5.0,
      ).createShader(Rect.fromCircle(center: center, radius: knobDomeRadius));
    
    // 盖子投影
    canvas.drawCircle(
      center.translate(1, 1), 
      knobDomeRadius, 
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0)
    );

    // 绘制盖子
    canvas.drawCircle(center, knobDomeRadius, domePaint);

    // 5. 旋转指示标记 (Indicator dot)
    // 画在顶部的一个小暗点/凹痕
    final dotCenter = Offset(
      centerX, 
      centerY - knobDomeRadius + 6
    );
    canvas.drawCircle(
      dotCenter, 
      2.5, 
      Paint()..color = const Color(0xFF666666)
    );
    canvas.drawCircle(
      dotCenter.translate(0, 1), 
      2.5, 
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.6)
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KnobPainter oldDelegate) =>
      oldDelegate.rotation != rotation;
}

/// 老式电视荧光音量进度条（OSD 样式）
/// 粉色进度条、绿色外发光、直角造型
class TVVolumeOSD extends StatelessWidget {
  final double volume; // 0.0 ~ 1.0

  const TVVolumeOSD({super.key, required this.volume});

  @override
  Widget build(BuildContext context) {
    final percent = (volume * 100).round();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 标签行：左=音量，右=数值
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 左上角绿色"音量"
              Text(
                '音量',
                style: TextStyle(
                  color: Colors.greenAccent.shade400,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  shadows: [
                    Shadow(
                      color: Colors.greenAccent.withValues(alpha: 0.8),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              // 右上角数值
              Text(
                '$percent',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  shadows: [
                    Shadow(
                      color: Colors.white.withValues(alpha: 0.6),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 进度条容器（直角，绿色边框发光）
          Container(
            height: 16,
            decoration: BoxDecoration(
              border: Border.all(
                color: Colors.greenAccent.shade400,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.greenAccent.withValues(alpha: 0.4),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Stack(
              children: [
                // 背景
                Container(color: Colors.black.withValues(alpha: 0.6)),
                // 粉色进度条（带荧光效果）
                FractionallySizedBox(
                  widthFactor: volume.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF69B4), // 粉色
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF69B4)
                              .withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
