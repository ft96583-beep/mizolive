import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../state/room_controller.dart';
import 'common.dart';

/// Animated speaking ring: a soft expanding halo shown around a
/// seat whose mic is live (host seat and occupied guest seats).
class SpeakingRing extends StatefulWidget {
  final Widget child;
  final bool active;
  final Color color;
  const SpeakingRing({super.key, required this.child, required this.active, this.color = AppColors.pakGreen});

  @override
  State<SpeakingRing> createState() => _SpeakingRingState();
}

class _SpeakingRingState extends State<SpeakingRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Transform.scale(
                scale: 1 + t * 0.20,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: widget.color.withValues(alpha: (1 - t) * 0.55), width: 2),
                  ),
                ),
              ),
            ),
            child!,
          ],
        );
      },
      child: widget.child,
    );
  }
}

/// One multi-guest seat, TT Live style. States:
///  • empty — invite/request affordance,
///  • requested-by-me — my avatar with a waiting pulse,
///  • filled — the guest's avatar (pop-in animation) with a
///    speaking ring while their mic is live and a name label.
class GuestSeatTile extends StatelessWidget {
  final GuestSeat seat;
  final bool requestedByMe;
  final bool isMySeat;
  final VoidCallback? onTap;
  final double size;
  const GuestSeatTile({super.key, required this.seat, this.requestedByMe = false, this.isMySeat = false, this.onTap, this.size = 52});

  @override
  Widget build(BuildContext context) {
    final guest = seat.guest;
    final Widget circle;
    final String label;
    if (guest != null) {
      label = isMySeat ? 'You' : guest.name.split(' ').first;
      circle = TweenAnimationBuilder<double>(
        key: ValueKey('seat-${seat.index}-${guest.id}'),
        tween: Tween(begin: 0.4, end: 1),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutBack,
        builder: (context, t, child) => Transform.scale(scale: t, child: child),
        child: SpeakingRing(
          active: seat.micLive,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AvatarCircle(host: guest, size: size),
              if (seat.micLive)
                Positioned(
                  bottom: -2,
                  right: -2,
                  child: Container(
                    width: 17,
                    height: 17,
                    decoration: BoxDecoration(color: AppColors.pakGreen, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.4)),
                    child: const Icon(Icons.mic_rounded, size: 10, color: Colors.white),
                  ),
                ),
            ],
          ),
        ),
      );
    } else if (requestedByMe) {
      label = 'Waiting…';
      circle = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutBack,
        builder: (context, t, child) => Transform.scale(scale: t, child: child),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.gold.withValues(alpha: 0.22), border: Border.all(color: AppColors.gold, width: 1.6)),
          child: const Icon(Icons.pan_tool_rounded, size: 21, color: AppColors.goldSoft),
        ),
      );
    } else {
      label = 'Seat';
      circle = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.30), border: Border.all(color: AppColors.glassBorder)),
        child: const Icon(Icons.person_add_alt_1_outlined, size: 20, color: Colors.white),
      );
    }
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: size + 14,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            circle,
            const SizedBox(height: 4),
            Text(label, style: ts(10, FontWeight.w700, AppColors.onMediaMuted), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Host-side banner for an incoming seat request: who is asking,
/// with Accept / Decline. Slides and fades in.
class SeatRequestBanner extends StatelessWidget {
  final SeatRequest request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  const SeatRequestBanner({super.key, required this.request, required this.onAccept, required this.onDecline});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.med,
      curve: AppMotion.enter,
      builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, -8 * (1 - t)), child: child)),
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.glassBorder)),
        child: Row(
          children: [
            AvatarCircle(host: request.user, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${request.user.name} wants to join', style: ts(12.5, FontWeight.w800, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('Seat ${request.seatIndex + 1} • tap accept to bring them on', style: ts(10.5, FontWeight.w600, AppColors.onMediaMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: onDecline,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
                child: Text('Decline', style: ts(11.5, FontWeight.w800, Colors.white)),
              ),
            ),
            const SizedBox(width: 7),
            Pressable(
              onTap: onAccept,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                decoration: BoxDecoration(gradient: AppColors.liveGradient, borderRadius: BorderRadius.circular(14)),
                child: Text('Accept', style: ts(11.5, FontWeight.w900, Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
