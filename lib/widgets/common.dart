import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../data/levels.dart';
import '../state/app_state.dart';

/// Press feedback wrapper: a subtle 0.96 scale while the finger is
/// down (skill rule: scale-feedback on every tappable element).
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleTo;
  const Pressable({super.key, required this.child, this.onTap, this.scaleTo = 0.96});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Fix 6: opaque — the whole Pressable bounds report hits.
      // With the default deferToChild, Spacer/padding gaps inside
      // a row (e.g. a chat row) were dead zones and taps there
      // did nothing. Every Pressable wraps a small control, so
      // opaque cannot swallow taps meant for anything else.
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _down = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? widget.scaleTo : 1,
        duration: AppMotion.fast,
        curve: AppMotion.enter,
        child: widget.child,
      ),
    );
  }
}

/// Entrance animation: fade + gentle rise. [index] staggers siblings
/// by ~45ms each (skill rule: stagger-sequence 30–50ms).
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int index;
  final double rise;
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.rise = 16});

  @override
  Widget build(BuildContext context) {
    final delay = (index.clamp(0, 10) * 45);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 340 + delay),
      curve: AppMotion.enter,
      builder: (context, t, c) {
        // Hold at 0 until this item's stagger slot arrives.
        final local = ((t * (340 + delay) - delay) / 340).clamp(0.0, 1.0);
        return Opacity(
          opacity: local,
          child: Transform.translate(offset: Offset(0, rise * (1 - local)), child: c),
        );
      },
      child: child,
    );
  }
}

/// Professional empty state: softly floating icon medallion, clear
/// title, one-line guidance and an optional action. Used wherever a
/// content collection is empty (backend data will fill these lists).
class EmptyStateView extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double iconSize;
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.iconSize = 62,
  });

  @override
  State<EmptyStateView> createState() => _EmptyStateViewState();
}

class _EmptyStateViewState extends State<EmptyStateView> with SingleTickerProviderStateMixin {
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);

  @override
  void dispose() {
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _float,
              builder: (context, child) {
                final dy = math.sin(_float.value * math.pi) * -5;
                return Transform.translate(offset: Offset(0, dy), child: child);
              },
              child: Container(
                width: widget.iconSize + 30,
                height: widget.iconSize + 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primarySoft,
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.14)),
                  boxShadow: AppShadows.card,
                ),
                child: Icon(widget.icon, size: widget.iconSize * 0.52, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 18),
            Text(widget.title, textAlign: TextAlign.center, style: ts(16.5, FontWeight.w900, AppColors.textPrimary)),
            const SizedBox(height: 6),
            Text(widget.subtitle, textAlign: TextAlign.center, style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
            if (widget.actionLabel != null && widget.onAction != null) ...[
              const SizedBox(height: 16),
              Pressable(
                onTap: widget.onAction,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                  decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(24), boxShadow: AppShadows.card),
                  child: Text(widget.actionLabel!, style: ts(13.5, FontWeight.w800, Colors.white)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section title row: emerald tick + dark title + optional action.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 4, height: 19, decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 9),
        Expanded(child: Text(title, style: ts(16.5, FontWeight.w900, AppColors.textPrimary), overflow: TextOverflow.ellipsis)),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            child: Text(actionLabel!, style: ts(12.5, FontWeight.w800, AppColors.primary)),
          ),
      ],
    );
  }
}

/// Circular avatar with the host's initials on a seed-based gradient.
class AvatarCircle extends StatelessWidget {
  final Host host;
  final double size;
  final bool ring;
  const AvatarCircle({super.key, required this.host, this.size = 40, this.ring = false});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.paletteFor(host.seed);
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      alignment: Alignment.center,
      child: Text(host.initials, style: ts(size * 0.36, FontWeight.w800, Colors.white)),
    );
    if (!ring) return circle;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [AppColors.pakGreen, AppColors.teal], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Container(
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
        padding: const EdgeInsets.all(1.5),
        child: circle,
      ),
    );
  }
}

/// The signed-in user's own avatar: their gallery photo when one
/// is set (and the file is still there), otherwise the gradient
/// initial — the same identity on Home, Profile and in rooms.
class UserAvatar extends StatelessWidget {
  final double size;
  final bool ring;
  const UserAvatar({super.key, this.size = 40, this.ring = false});

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final path = s.avatarPath;
    File? file;
    if (path != null && path.isNotEmpty) {
      try {
        final f = File(path);
        if (f.existsSync()) file = f;
      } catch (_) {
        file = null;
      }
    }
    final Widget inner = file != null
        ? ClipOval(child: Image.file(file, width: size, height: size, fit: BoxFit.cover))
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: AppColors.paletteFor(s.userSeed), begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            alignment: Alignment.center,
            child: Text(s.userName.isNotEmpty ? s.userName.characters.first.toUpperCase() : 'P', style: ts(size * 0.38, FontWeight.w900, Colors.white)),
          );
    if (!ring) return inner;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [AppColors.pakGreen, AppColors.teal], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.surface),
        padding: const EdgeInsets.all(1.5),
        child: inner,
      ),
    );
  }
}

/// Pulsing green LIVE pill.
class LiveBadge extends StatefulWidget {
  final double fontSize;
  const LiveBadge({super.key, this.fontSize = 10});
  @override
  State<LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<LiveBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(gradient: AppColors.liveGradient, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
            child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
          ),
          const SizedBox(width: 4),
          Text('LIVE', style: ts(widget.fontSize, FontWeight.w900, Colors.white, spacing: 0.8)),
        ],
      ),
    );
  }
}

/// Host level chip — emerald tint on light, solid emerald on media.
class LevelChip extends StatelessWidget {
  final int level;
  final double fontSize;
  final bool onMedia;
  const LevelChip({super.key, required this.level, this.fontSize = 9, this.onMedia = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: onMedia ? AppColors.primary : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text('Lv.$level', style: ts(fontSize, FontWeight.w800, onMedia ? Colors.white : AppColors.primaryText)),
    );
  }
}

/// Wealth Level chip — gold coin on a soft gold tint.
class WealthChip extends StatelessWidget {
  final int level;
  final double fontSize;
  const WealthChip({super.key, required this.level, this.fontSize = 9.5});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.goldTint,
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.monetization_on, size: fontSize + 2.5, color: AppColors.goldText),
          const SizedBox(width: 3),
          Text('W$level', style: ts(fontSize, FontWeight.w800, AppColors.goldText)),
        ],
      ),
    );
  }
}

/// Charm Level chip — heart on a soft rose tint.
class CharmChip extends StatelessWidget {
  final int level;
  final double fontSize;
  final bool onMedia;
  const CharmChip({super.key, required this.level, this.fontSize = 9.5, this.onMedia = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: onMedia ? AppColors.rose : AppColors.rose.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.favorite, size: fontSize + 2, color: onMedia ? Colors.white : AppColors.rose),
          const SizedBox(width: 3),
          Text('C$level', style: ts(fontSize, FontWeight.w800, onMedia ? Colors.white : AppColors.rose)),
        ],
      ),
    );
  }
}

/// Animated level progress row: label + level, gradient bar, xp-to-next.
class LevelProgressRow extends StatelessWidget {
  final String label;
  final LevelInfo info;
  final List<Color> colors;
  final IconData icon;
  const LevelProgressRow({super.key, required this.label, required this.info, required this.colors, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: colors.last),
            const SizedBox(width: 6),
            Flexible(child: Text(label, style: ts(12, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 6),
            Text('Level ${info.level}', style: ts(11.5, FontWeight.w800, colors.last)),
            const Spacer(),
            Flexible(child: Text('${info.xpToNext} XP to Level ${info.level + 1}', style: ts(10.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 8,
            color: AppColors.surfaceAlt,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: info.progress),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: v.clamp(0.02, 1.0).toDouble(),
                  child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: colors))),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// TikTok-style blue verified tick shown next to verified hosts' names.
class VerifiedTick extends StatelessWidget {
  final double size;
  const VerifiedTick({super.key, this.size = 15});
  @override
  Widget build(BuildContext context) {
    return Icon(Icons.verified, size: size, color: const Color(0xFF20A2EE));
  }
}

/// Animated "video" cover for a live room — slowly drifting gradient
/// orbs + host initial watermark. Stands in for the real RTC video
/// surface until streaming is connected.
class AnimatedCover extends StatefulWidget {
  final int seed;
  final String watermark;
  final double orbScale;
  const AnimatedCover({super.key, required this.seed, required this.watermark, this.orbScale = 1});

  @override
  State<AnimatedCover> createState() => _AnimatedCoverState();
}

class _AnimatedCoverState extends State<AnimatedCover> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.paletteFor(widget.seed);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_c.value);
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [colors[0], colors[1], colors[1].withValues(alpha: 0.92)],
              begin: Alignment(-1 + t * 0.6, -1),
              end: Alignment(1, 1 - t * 0.6),
            ),
          ),
          child: CustomPaint(
            painter: _OrbsPainter(t, colors, widget.orbScale),
            child: Center(
              child: Text(
                widget.watermark,
                style: TextStyle(fontSize: 64 * widget.orbScale, fontWeight: FontWeight.w900, color: Colors.white.withValues(alpha: 0.16)),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OrbsPainter extends CustomPainter {
  final double t;
  final List<Color> colors;
  final double scale;
  _OrbsPainter(this.t, this.colors, this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(4);
    for (var i = 0; i < 5; i++) {
      final baseX = rnd.nextDouble() * size.width;
      final baseY = rnd.nextDouble() * size.height;
      final dx = math.sin(t * math.pi * 2 + i * 1.7) * 22 * scale;
      final dy = math.cos(t * math.pi * 2 + i * 2.3) * 18 * scale;
      final r = (26 + rnd.nextDouble() * 42) * scale;
      final paint = Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.20), Colors.white.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: Offset(baseX + dx, baseY + dy), radius: r));
      canvas.drawCircle(Offset(baseX + dx, baseY + dy), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbsPainter old) => old.t != t;
}

/// Primary gradient button with press-scale feedback and an optional
/// loading spinner (async actions disable + show progress).
class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Gradient gradient;
  final IconData? icon;
  final double height;
  final bool loading;

  /// Use dark ink label on light gradients (e.g. gold).
  final bool darkLabel;
  const GradientButton({
    super.key,
    required this.label,
    required this.onTap,
    this.gradient = AppColors.primaryGradient,
    this.icon,
    this.height = 50,
    this.loading = false,
    this.darkLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    return Pressable(
      onTap: enabled ? onTap : null,
      scaleTo: 0.98,
      child: AnimatedContainer(
        duration: AppMotion.med,
        height: height,
        decoration: BoxDecoration(
          gradient: enabled ? gradient : null,
          color: enabled ? null : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: enabled ? AppShadows.card : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2.4, color: darkLabel ? AppColors.premiumInk : Colors.white))
            else if (icon != null) ...[
              Icon(icon, size: 19, color: darkLabel ? AppColors.premiumInk : Colors.white),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                style: ts(15, FontWeight.w800, enabled ? (darkLabel ? AppColors.premiumInk : Colors.white) : AppColors.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Translucent pill used on top of media covers.
class GlassPill extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const GlassPill({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6)});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: child,
    );
  }
}

/// Small white card with the standard light-theme elevation.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  const SurfaceCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 20});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      child: child,
    );
  }
}

void showAppSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
}
