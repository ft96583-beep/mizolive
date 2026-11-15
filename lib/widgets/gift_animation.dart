import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';

/// Full-screen gift celebration overlay.
/// - Luxury gifts: big entrance with rotating rays + confetti burst.
/// - Grand gifts: scale-in with glow ring + confetti.
/// - Classic gifts: a smaller pop near the bottom (still animated).
/// Calls [onDone] when finished so the room can remove it.
class GiftAnimationOverlay extends StatefulWidget {
  final GiftItem gift;
  final String senderName;
  final String hostName;
  final VoidCallback onDone;
  const GiftAnimationOverlay({
    super.key,
    required this.gift,
    required this.senderName,
    required this.hostName,
    required this.onDone,
  });

  @override
  State<GiftAnimationOverlay> createState() => _GiftAnimationOverlayState();
}

class _Confetti {
  late double x, y, vx, vy, size, rot, vrot;
  late Color color;
  _Confetti(math.Random rnd, Size area, List<Color> palette) {
    x = area.width / 2 + (rnd.nextDouble() - 0.5) * 60;
    y = area.height / 2 + (rnd.nextDouble() - 0.5) * 40;
    final angle = rnd.nextDouble() * math.pi * 2;
    final speed = 120 + rnd.nextDouble() * 320;
    vx = math.cos(angle) * speed;
    vy = math.sin(angle) * speed - 160;
    size = 5 + rnd.nextDouble() * 7;
    rot = rnd.nextDouble() * math.pi;
    vrot = (rnd.nextDouble() - 0.5) * 9;
    color = palette[rnd.nextInt(palette.length)];
  }
}

class _GiftAnimationOverlayState extends State<GiftAnimationOverlay> with TickerProviderStateMixin {
  late final AnimationController _enter;
  late final AnimationController _confetti;
  late final AnimationController _rays;
  final List<_Confetti> _pieces = [];
  bool _ready = false;

  bool get _fullScreen => widget.gift.tier != GiftTier.classic;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
    _rays = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
    _confetti = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
      ..addListener(() => setState(() {}));
    Future<void>.delayed(const Duration(milliseconds: 2800), () {
      if (mounted) widget.onDone();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _ready = true;
      final size = MediaQuery.of(context).size;
      final palette = [...widget.gift.colors, AppColors.gold, AppColors.pakGreen, Colors.white];
      final rnd = math.Random();
      for (var i = 0; i < 90; i++) {
        _pieces.add(_Confetti(rnd, size, palette));
      }
      _confetti.forward();
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _confetti.dispose();
    _rays.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gift = widget.gift;
    final scale = CurvedAnimation(parent: _enter, curve: Curves.elasticOut);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_fullScreen)
          RotationTransition(
            turns: _rays,
            child: CustomPaint(
              size: const Size(240, 240),
              painter: _RaysPainter(gift.colors.first.withValues(alpha: 0.30)),
            ),
          ),
        ScaleTransition(
          scale: scale,
          child: Container(
            width: _fullScreen ? 132 : 84,
            height: _fullScreen ? 132 : 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: gift.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: [BoxShadow(color: gift.colors.first.withValues(alpha: 0.65), blurRadius: 44, spreadRadius: 6)],
              border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
            ),
            child: Icon(gift.icon, size: _fullScreen ? 66 : 42, color: Colors.white),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: ts(15, FontWeight.w600, Colors.white),
              children: [
                TextSpan(text: widget.senderName, style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.goldSoft)),
                const TextSpan(text: ' sent '),
                TextSpan(text: gift.name, style: TextStyle(fontWeight: FontWeight.w900, color: gift.colors.last)),
                const TextSpan(text: ' to '),
                TextSpan(text: widget.hostName, style: const TextStyle(fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      ],
    );

    return IgnorePointer(
      child: Stack(
        children: [
          if (_fullScreen) Container(color: Colors.black.withValues(alpha: 0.35 * _enter.value)),
          Positioned.fill(
            child: CustomPaint(painter: _ConfettiPainter(_pieces, _confetti.value)),
          ),
          Align(
            alignment: _fullScreen ? Alignment.center : const Alignment(0, 0.45),
            child: content,
          ),
        ],
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  final Color color;
  _RaysPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()..color = color;
    for (var i = 0; i < 12; i++) {
      final a = (i / 12) * math.pi * 2;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(center.dx + math.cos(a - 0.10) * size.width * 0.52, center.dy + math.sin(a - 0.10) * size.height * 0.52)
        ..lineTo(center.dx + math.cos(a + 0.10) * size.width * 0.52, center.dy + math.sin(a + 0.10) * size.height * 0.52)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter old) => old.color != color;
}

class _ConfettiPainter extends CustomPainter {
  final List<_Confetti> pieces;
  final double t;
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final time = t * 2.4; // seconds of simulated physics
    for (final p in pieces) {
      final x = p.x + p.vx * time;
      final y = p.y + p.vy * time + 300 * time * time;
      if (y > size.height + 20 || x < -20 || x > size.width + 20) continue;
      final fade = (1 - t).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rot + p.vrot * time);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.62),
        Paint()..color = p.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}
