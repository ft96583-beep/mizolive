import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Floating hearts particle overlay for the live room like-button.
/// Increment [burst] to spawn a burst of hearts from the bottom-right.
class HeartsOverlay extends StatefulWidget {
  final ValueNotifier<int> burst;
  const HeartsOverlay({super.key, required this.burst});

  @override
  State<HeartsOverlay> createState() => _HeartsOverlayState();
}

class _Heart {
  double x; // 0..1 across width (spawned near right side)
  double y; // progress 0..1 (0 bottom, 1 top)
  final double speed;
  final double swayPhase;
  final double size;
  final Color color;
  final double spin;
  _Heart({required this.x, required this.speed, required this.swayPhase, required this.size, required this.color, required this.spin}) : y = 0;
}

class _HeartsOverlayState extends State<HeartsOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final List<_Heart> _hearts = [];
  final _rnd = math.Random();
  DateTime _last = DateTime.now();

  static const _colors = [AppColors.rose, AppColors.pink, AppColors.gold, AppColors.sky, AppColors.pakGreen];

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
    _ticker.addListener(_step);
    widget.burst.addListener(_spawn);
  }

  void _spawn() {
    for (var i = 0; i < 7; i++) {
      _hearts.add(_Heart(
        x: 0.78 + _rnd.nextDouble() * 0.18,
        speed: 0.28 + _rnd.nextDouble() * 0.25,
        swayPhase: _rnd.nextDouble() * math.pi * 2,
        size: 16 + _rnd.nextDouble() * 16,
        color: _colors[_rnd.nextInt(_colors.length)],
        spin: (_rnd.nextDouble() - 0.5) * 0.9,
      ));
    }
  }

  void _step() {
    final now = DateTime.now();
    final dt = now.difference(_last).inMilliseconds / 1000.0;
    _last = now;
    if (dt > 0.1) return;
    for (final h in _hearts) {
      h.y += h.speed * dt;
    }
    _hearts.removeWhere((h) => h.y > 1.05);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.burst.removeListener(_spawn);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _HeartsPainter(_hearts), size: Size.infinite),
    );
  }
}

class _HeartsPainter extends CustomPainter {
  final List<_Heart> hearts;
  _HeartsPainter(this.hearts);

  Path _heartPath(double s) {
    final p = Path();
    p.moveTo(0, s * 0.32);
    p.cubicTo(-s * 0.55, -s * 0.18, -s * 0.28, -s * 0.72, 0, -s * 0.34);
    p.cubicTo(s * 0.28, -s * 0.72, s * 0.55, -s * 0.18, 0, s * 0.32);
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final h in hearts) {
      final sway = math.sin(h.y * 6 + h.swayPhase) * 14;
      final cx = h.x * size.width + sway;
      final cy = size.height - h.y * size.height * 0.55 - 90;
      final fade = h.y < 0.75 ? 1.0 : (1.05 - h.y) / 0.3;
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(h.spin * h.y);
      canvas.drawPath(
        _heartPath(h.size),
        Paint()..color = h.color.withValues(alpha: 0.9 * fade.clamp(0, 1)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _HeartsPainter old) => true;
}
