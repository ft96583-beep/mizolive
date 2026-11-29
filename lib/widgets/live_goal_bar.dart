import 'package:flutter/material.dart';

import '../data/live_goal.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Live goal bar (2026-11-29, Boss-approved) — the goal progress
/// strip shown in a live room to host AND viewers.
///
/// Every number shown here comes from the SERVER (`LiveGoal` as
/// returned by GET /live/goal — verified gift sends only). This
/// widget computes nothing about progress: it renders
/// [goal.earnedDiamonds], [goal.remainingDiamonds] and
/// [goal.percent] as-is, so a tampered client cannot fake the bar.
class LiveGoalBar extends StatelessWidget {
  const LiveGoalBar({
    super.key,
    required this.goal,
    required this.isHost,
    this.onSetNewGoal,
    this.onCancelGoal,
  });

  final LiveGoal goal;

  /// True when the signed-in user is the room host.
  final bool isHost;

  /// Host only, shown when the goal is complete: open the
  /// set-a-new-goal flow.
  final VoidCallback? onSetNewGoal;

  /// Host only, shown while the goal is active: cancel it.
  final VoidCallback? onCancelGoal;

  @override
  Widget build(BuildContext context) {
    final done = goal.isCompleted;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.diamond_rounded, size: 15, color: AppColors.gold),
                const SizedBox(width: 6),
                Text(
                  done ? 'Goal complete!' : 'Live goal',
                  style: ts(12.5, FontWeight.w800, Colors.white),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${goal.earnedDiamonds} / ${goal.targetDiamonds} diamonds',
                    style: ts(12, FontWeight.w700, AppColors.onMediaMuted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text('${goal.percent}%', style: ts(12.5, FontWeight.w900, AppColors.goldSoft)),
                if (isHost && goal.isActive && onCancelGoal != null) ...[
                  const SizedBox(width: 6),
                  Pressable(
                    onTap: onCancelGoal,
                    child: const Icon(Icons.close_rounded, size: 16, color: AppColors.onMediaMuted),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: (goal.percent / 100).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: Colors.white.withValues(alpha: 0.22),
                valueColor: AlwaysStoppedAnimation<Color>(done ? AppColors.pakGreen : AppColors.gold),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    done ? 'Thank you — the room smashed the goal!' : '${goal.remainingDiamonds} more to go',
                    style: ts(11.5, FontWeight.w600, AppColors.onMediaMuted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isHost && done && onSetNewGoal != null)
                  Pressable(
                    onTap: onSetNewGoal,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(99)),
                      child: Text('New goal', style: ts(11, FontWeight.w900, Colors.black)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
