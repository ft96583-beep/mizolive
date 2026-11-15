import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import 'common.dart';

/// Staggered entrance for grid cards: fade + gentle rise, delay by index.
class CardEntrance extends StatelessWidget {
  final int index;
  final Widget child;
  const CardEntrance({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + (index % 6) * 70),
      curve: Curves.easeOutCubic,
      builder: (context, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: c),
      ),
      child: child,
    );
  }
}

/// Skeleton placeholder card shown while the feed loads — a soft
/// light shimmer sweep (transform/opacity only).
class SkeletonCard extends StatefulWidget {
  const SkeletonCard({super.key});
  @override
  State<SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<SkeletonCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: AppColors.border)),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return Stack(
            fit: StackFit.expand,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Container(color: AppColors.surfaceAlt)),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        const CircleAvatar(radius: 15, backgroundColor: Color(0xFFE7ECEB)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(height: 9, width: 70, decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(5))),
                              const SizedBox(height: 6),
                              Container(height: 8, width: 44, decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(5))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Positioned.fill(
                child: FractionalTranslation(
                  translation: Offset(-1.2 + _c.value * 2.4, 0),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.55), Colors.white.withValues(alpha: 0)],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Live room card used by Home, Discover, Search and profile grids.
/// White footer with dark ink under the animated media cover.
class LiveRoomCard extends StatelessWidget {
  final LiveRoom room;
  final VoidCallback onTap;
  const LiveRoomCard({super.key, required this.room, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final host = room.host;
    return Pressable(
      onTap: onTap,
      scaleTo: 0.97,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedCover(seed: room.seed, watermark: host.initials),
                  Positioned(top: 8, left: 8, child: room.isAudio ? const _TagPill(icon: Icons.headphones, label: 'AUDIO') : const LiveBadge()),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GlassPill(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.visibility, size: 12, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(AppData.formatCount(room.viewers), style: ts(11, FontWeight.w800, Colors.white)),
                        ],
                      ),
                    ),
                  ),
                  if (room.isPk)
                    const Positioned(
                      bottom: 8,
                      right: 8,
                      child: _TagPill(icon: Icons.sports_mma, label: 'PK', color: AppColors.goldDeep),
                    ),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 8,
                    child: Text(room.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(13, FontWeight.w800, Colors.white, height: 1.25)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Row(
                children: [
                  AvatarCircle(host: host, size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12.5, FontWeight.w800, AppColors.textPrimary))),
                            if (host.verified) ...[
                              const SizedBox(width: 4),
                              const VerifiedTick(size: 13),
                            ],
                          ],
                        ),
                        Text(room.category, style: ts(11, FontWeight.w600, AppColors.textMuted)),
                      ],
                    ),
                  ),
                  LevelChip(level: host.level),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _TagPill({required this.icon, required this.label, this.color = AppColors.pakGreen});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: Colors.white),
          const SizedBox(width: 4),
          Text(label, style: ts(10, FontWeight.w900, Colors.white, spacing: 0.7)),
        ],
      ),
    );
  }
}
