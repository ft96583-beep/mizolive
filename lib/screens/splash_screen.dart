import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';

/// Animated brand splash: expanding emerald pulse rings behind the
/// official Mizo Live logo, a gold shimmer sweeping the wordmark,
/// then a smooth hand-off to Login after ~2.2s (Fix 2: the 1.5s
/// splash was over before the 900ms wordmark fade had been seen).
///
/// Composition is deliberately compact: the logo is ~40dp and the
/// ring stage never exceeds 42% of the screen width, all inside a
/// SafeArea — nothing can spill off a small (360dp) screen.
/// (Batch 4B, video: Boss said the logo is still too big.)
class SplashScreen extends StatefulWidget {
  final VoidCallback onFinished;
  const SplashScreen({super.key, required this.onFinished});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _rings = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final AnimationController _shimmer = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void initState() {
    super.initState();
    // Fix 6: start the 2.2s timer only after the first frame is
    // painted — on a slow first load the old initState timer
    // could fire before anything was visible, so the splash was
    // never seen. The splash now shows a full 2.2s from the
    // first painted frame, on web and on the phone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 2200), () {
        if (mounted) widget.onFinished();
      });
    });
  }

  @override
  void dispose() {
    _rings.dispose();
    _intro.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final stage = math.min(110.0, width * 0.42);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: -140,
              left: -80,
              right: -80,
              child: Container(
                height: 340,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [AppColors.primarySoft, AppColors.primarySoft.withValues(alpha: 0)]),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: stage,
                    height: stage,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _rings,
                          builder: (context, _) => CustomPaint(size: Size(stage, stage), painter: _RingsPainter(_rings.value)),
                        ),
                        ScaleTransition(
                          scale: CurvedAnimation(parent: _intro, curve: Curves.elasticOut),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), boxShadow: AppShadows.raised),
                            child: const AppLogo(width: 40, height: 40, borderRadius: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _intro, curve: AppMotion.enter),
                    child: AnimatedBuilder(
                      animation: _shimmer,
                      builder: (context, child) {
                        return ShaderMask(
                          shaderCallback: (bounds) {
                            final x = -bounds.width + _shimmer.value * bounds.width * 2;
                            return LinearGradient(
                              colors: [AppColors.textPrimary, AppColors.textPrimary, AppColors.gold, AppColors.textPrimary, AppColors.textPrimary],
                              stops: const [0.0, 0.38, 0.5, 0.62, 1.0],
                              transform: _SlideGradient(x),
                            ).createShader(bounds);
                          },
                          child: child,
                        );
                      },
                      child: Text('Mizo Live', style: ts(22, FontWeight.w900, AppColors.textPrimary, spacing: 0.4)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _intro, curve: AppMotion.enter),
                    child: Text('Watch • Go Live • Connect', style: ts(13, FontWeight.w600, AppColors.textSecondary, spacing: 1.6)),
                  ),
                  const SizedBox(height: 34),
                  SizedBox(
                    width: 120,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 1300),
                        curve: Curves.easeInOut,
                        builder: (context, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 4,
                          backgroundColor: AppColors.surfaceAlt,
                          valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              bottom: 30,
              left: 0,
              right: 0,
              child: Center(child: Text('Made in Pakistan', style: ts(11.5, FontWeight.w700, AppColors.textMuted, spacing: 1.2))),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideGradient extends GradientTransform {
  final double dx;
  const _SlideGradient(this.dx);
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
}

class _RingsPainter extends CustomPainter {
  final double t;
  _RingsPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final base = size.width * 0.26;
    final spread = size.width * 0.235;
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final radius = base + p * spread;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.primary.withValues(alpha: (1 - p) * 0.35);
      canvas.drawCircle(center, radius, paint);
    }
    final angle = t * math.pi * 2;
    final orbit = size.width * 0.46;
    final dot = center + Offset(math.cos(angle) * orbit, math.sin(angle) * orbit);
    canvas.drawCircle(dot, 4, Paint()..color = AppColors.gold);
  }

  @override
  bool shouldRepaint(covariant _RingsPainter old) => old.t != t;
}
