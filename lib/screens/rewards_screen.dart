import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/app_config.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/payment_flow.dart';
import '../widgets/remote_media.dart';

/// Rewards: daily check-in + daily tasks. Grants are decided by
/// the SERVER (POST /rewards/...). The app never adds coins on
/// its own: while the service is not connected, claiming shows
/// the professional unavailable state and nothing is granted.
/// Task progress numbers are the real local activity counters.
/// Reward amounts and terms are admin-manageable (video issue
/// #24): they come from AppConfig, which the server can replace
/// through GET /config — nothing is hard-coded here.
class RewardsScreen extends StatelessWidget {
  const RewardsScreen({super.key});

  Future<void> _claimCheckIn(BuildContext context) async {
    final r = await ApiService.claimCheckIn();
    if (!context.mounted) return;
    if (r.isUnavailable) {
      await showServiceUnavailableSheet(
        context,
        title: 'Rewards are not live yet',
        message: 'Daily check-in rewards will be available as soon as the service is connected. No coins were added.',
      );
      return;
    }
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    // Server granted the reward and returned the new balance.
    // API integration A6 (B7): the backend returns {coins: <reward>,
    // balance_coins: <new balance>} — applying `coins` as the balance
    // used to corrupt the displayed wallet. Use balance_coins when
    // present; otherwise refresh the wallet from the server.
    final d = r.data ?? const {};
    if (d['balance_coins'] is num) {
      AppState.instance.applyServerWallet(
        coins: (d['balance_coins'] as num).toInt(),
      );
    } else {
      await ApiService.refreshWallet();
    }
    showAppSnack(context, 'Check-in reward added to your wallet.');
  }

  Future<void> _claimTask(BuildContext context, _TaskDef t) async {
    final r = await ApiService.claimTask(t.id);
    if (!context.mounted) return;
    if (r.isUnavailable) {
      await showServiceUnavailableSheet(
        context,
        title: 'Rewards are not live yet',
        message: 'Task rewards will be available as soon as the service is connected. No coins were added.',
        summaryLabel: t.title,
        summaryValue: '+${t.reward} coins',
      );
      return;
    }
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    // Server confirmed the claim; mark it locally and sync balance.
    AppState.instance.claimTask(t.id, 0);
    await ApiService.refreshWallet();
    if (context.mounted) showAppSnack(context, 'Task reward added to your wallet.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Rewards', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          final tasks = _tasksFor(s);
          // Batch 4 (video): a little more top room — the hero's
          // header looked cut against the AppBar.
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Check-in hero (emerald) ----
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 17, 18, 16),
                    decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(24), boxShadow: AppShadows.raised),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            // Batch 3: the admin can set the check-in
                            // logo from the panel (AppConfig) — the
                            // built-in calendar icon is the fallback.
                            AppConfig.checkInLogoUrl.isNotEmpty
                                ? RemoteMedia(url: AppConfig.checkInLogoUrl, size: 21, borderRadius: 6, fallbackIcon: Icons.calendar_month_rounded)
                                : const Icon(Icons.calendar_month_rounded, size: 21, color: Colors.white),
                            const SizedBox(width: 9),
                            Flexible(child: Text('Daily check-in', style: ts(16, FontWeight.w900, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(9)),
                              child: Text('Day ${s.checkInStreak == 0 ? 1 : s.checkInStreak} of 7', style: ts(11, FontWeight.w800, Colors.white)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('Come back every day — rewards grow through the week and reset on day 8.', style: ts(12, FontWeight.w500, Colors.white.withValues(alpha: 0.85), height: 1.4)),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(7, (i) {
                            final done = i < s.checkInStreak;
                            final isNext = i == s.checkInStreak;
                            return Column(
                              children: [
                                AnimatedContainer(
                                  duration: AppMotion.med,
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: done ? AppColors.gold : (isNext ? Colors.white : Colors.white.withValues(alpha: 0.18)),
                                    shape: BoxShape.circle,
                                    border: isNext ? Border.all(color: AppColors.gold, width: 2) : null,
                                  ),
                                  child: Icon(
                                    done ? Icons.check_rounded : Icons.monetization_on,
                                    size: 18,
                                    color: done ? AppColors.premiumInk : (isNext ? AppColors.goldText : Colors.white),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text('${AppConfig.checkInRewards[i]}', style: ts(10.5, FontWeight.w800, Colors.white)),
                              ],
                            );
                          }),
                        ),
                        const SizedBox(height: 15),
                        Pressable(
                          onTap: () => _claimCheckIn(context),
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.redeem_rounded, size: 19, color: AppColors.primaryText),
                                const SizedBox(width: 8),
                                Flexible(child: Text('Claim today\'s reward', style: ts(14, FontWeight.w900, AppColors.primaryText), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Daily tasks'),
                const SizedBox(height: 12),
                for (var i = 0; i < tasks.length; i++) ...[
                  FadeSlideIn(index: i + 1, child: _taskRow(context, s, tasks[i])),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 6),
                Center(
                  child: Text('Rewards are credited by the server after each claim.', style: ts(11.5, FontWeight.w500, AppColors.textMuted)),
                ),
                const SizedBox(height: 16),
                // ---- Terms (admin-managed via AppConfig) ----
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.rule_outlined, size: 18, color: AppColors.primaryText),
                          const SizedBox(width: 8),
                          Text('Reward terms', style: ts(13.5, FontWeight.w800, AppColors.textPrimary)),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(AppConfig.rewardsTerms, style: ts(12, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _taskRow(BuildContext context, AppState s, _TaskDef t) {
    final progress = t.progressOf(s);
    final complete = progress >= t.goal;
    final claimed = s.taskClaimed(t.id);
    // Batch 8 (H-32): tapping the task itself opens its detail
    // — what to do, how far along you are, and the reward.
    return Pressable(
      onTap: () => _showTaskDetail(context, s, t),
      child: SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
              child: Icon(t.icon, size: 21, color: AppColors.primaryText),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Text(claimed ? 'Reward claimed' : '$progress of ${t.goal} • +${t.reward} coins', style: ts(11.5, FontWeight.w600, claimed ? AppColors.primary : AppColors.textMuted)),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: t.goal == 0 ? 0 : (progress / t.goal).clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: AppColors.surfaceAlt,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (claimed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(18)),
                child: Text('Done', style: ts(12, FontWeight.w800, AppColors.textMuted)),
              )
            else
              Pressable(
                onTap: complete ? () => _claimTask(context, t) : null,
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(gradient: complete ? AppColors.primaryGradient : null, color: complete ? null : AppColors.surfaceAlt, borderRadius: BorderRadius.circular(18)),
                  child: Text('Claim', style: ts(12.5, FontWeight.w800, complete ? Colors.white : AppColors.textMuted)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Task detail (Batch 8, H-32): how to do it, your progress,
  /// and the reward — with Claim right there when it is done.
  void _showTaskDetail(BuildContext context, AppState s, _TaskDef t) {
    final progress = t.progressOf(s);
    final complete = progress >= t.goal;
    final claimed = s.taskClaimed(t.id);
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(t.title, style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.howTo, style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
            const SizedBox(height: 12),
            Text(claimed ? 'Reward claimed' : 'Progress: $progress of ${t.goal}', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text('Reward: +${t.reward} coins', style: ts(13, FontWeight.w800, AppColors.primaryText)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Close', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          if (!claimed && complete)
            TextButton(
              onPressed: () {
                Navigator.of(dctx).pop();
                _claimTask(context, t);
              },
              child: Text('Claim reward', style: ts(13.5, FontWeight.w800, AppColors.primary)),
            ),
        ],
      ),
    );
  }

  List<_TaskDef> _tasksFor(AppState s) => [
        _TaskDef(id: 'watch3', title: 'Watch 3 live rooms', icon: Icons.live_tv_outlined, goal: 3, reward: AppConfig.taskRewards['watch3'] ?? 30, progressOf: (s) => s.roomsWatched, howTo: 'Open any live room from Home and watch — each room you open counts once.'),
        _TaskDef(id: 'gift1', title: 'Send your first gift', icon: Icons.card_giftcard, goal: 1, reward: AppConfig.taskRewards['gift1'] ?? 25, progressOf: (s) => s.giftsSentCount, howTo: 'Send any gift in a live room or a chat — the first gift completes this task.'),
        _TaskDef(id: 'host1', title: 'Host a live session', icon: Icons.videocam_outlined, goal: 1, reward: AppConfig.taskRewards['host1'] ?? 50, progressOf: (s) => s.livesHosted, howTo: 'Tap Go Live on Home and start a live session.'),
        _TaskDef(id: 'follow2', title: 'Follow 2 hosts', icon: Icons.person_add_alt_outlined, goal: 2, reward: AppConfig.taskRewards['follow2'] ?? 20, progressOf: (s) => s.following, howTo: 'Follow any two hosts from their profile or a live room.'),
      ];
}

class _TaskDef {
  final String id;
  final String title;
  final IconData icon;
  final int goal;
  final int reward;
  final int Function(AppState) progressOf;
  final String howTo;
  const _TaskDef({required this.id, required this.title, required this.icon, required this.goal, required this.reward, required this.progressOf, required this.howTo});
}
