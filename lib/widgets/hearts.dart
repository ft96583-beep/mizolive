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
  // Batch 7 (F-27): hearts are GRADIENT now (two colours) with a
  // white highlight — bigger and glossier than before.
  final List<Color> colors;
  final double spin;
  _Heart({required this.x, required this.speed, required this.swayPhase, required this.size, required this.colors, required this.spin}) : y = 0;
}

class _HeartsOverlayState extends State<HeartsOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final List<_Heart> _hearts = [];
  final _rnd = math.Random();
  DateTime _last = DateTime.now();

  static const _colorPairs = [
    [AppColors.rose, AppColors.pink],
    [AppColors.pink, AppColors.gold],
    [AppColors.gold, Color(0xFFF97316)],
    [AppColors.sky, AppColors.primary],
    [AppColors.pakGreen, Color(0xFF14B8A6)],
  ];

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
    _ticker.addListener(_step);
    widget.burst.addListener(_spawn);
  }

  void _spawn() {
    // Batch 8 (H-13, TikTok-style): 5 hearts per tap (was 8),
    // spread wider, rising FASTER, and travelling the FULL
    // height of the room so they float away and disappear at the
    // top instead of piling up and freezing mid-screen.
    for (var i = 0; i < 5; i++) {
      _hearts.add(_Heart(
        x: 0.55 + _rnd.nextDouble() * 0.4,
        speed: 0.45 + _rnd.nextDouble() * 0.35,
        swayPhase: _rnd.nextDouble() * math.pi * 2,
        size: 20 + _rnd.nextDouble() * 20,
        colors: _colorPairs[_rnd.nextInt(_colorPairs.length)],
        spin: (_rnd.nextDouble() - 0.5) * 0.9,
      ));
    }
    // Hard cap: rapid tapping can never freeze the room with a
    // backlog — the oldest hearts leave first.
    if (_hearts.length > 40) _hearts.removeRange(0, _hearts.length - 40);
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
      // Batch 8 (H-13): full-height travel — the heart rises
      // from just below the bottom edge to just above the top
      // edge, then is removed. No mid-screen vanishing.
      final cy = size.height + 40 - h.y * (size.height + 80);
      final fade = (h.y < 0.9 ? 1.0 : (1.05 - h.y) / 0.15).clamp(0.0, 1.0);
      final path = _heartPath(h.size);
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(h.spin * h.y);
      // Soft glow behind the heart.
      canvas.drawPath(
        path,
        Paint()
          ..color = h.colors.first.withValues(alpha: 0.35 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      // The heart itself — vertical gradient fill.
      final rect = Rect.fromCenter(center: Offset.zero, width: h.size * 1.7, height: h.size * 1.7);
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(colors: h.colors, begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(rect)
          ..color = Colors.white.withValues(alpha: 0) // shader wins
          ..style = PaintingStyle.fill,
      );
      // White highlight — a small shine on the upper-left lobe.
      canvas.drawCircle(
        Offset(-h.size * 0.2, -h.size * 0.38),
        h.size * 0.11,
        Paint()..color = Colors.white.withValues(alpha: 0.75 * fade),
      );
      // Thin white edge so the heart pops on dark video.
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.25 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _HeartsPainter old) => true;
}
