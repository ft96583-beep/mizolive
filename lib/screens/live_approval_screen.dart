import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/share_sheet.dart';
import 'search_screen.dart';

/// First-time live approval (Batch 2, system 2).
///
/// The first time a host goes live, an admin must approve them.
/// States: notRequested -> pending -> approved / rejected.
/// While pending the user sees "Your verification is pending",
/// the admin-set ETA, and actions to grow their audience while
/// waiting. Once approved, Go Live opens the room directly.
///
/// Pops `true` when the host may proceed to go live, `false`/
/// null otherwise. In demo mode (no backend) there is no admin
/// yet, so the screen offers an explicitly labelled DEMO button
/// to simulate the admin's approval for review — it never
/// pretends to be a real approval.
class LiveApprovalScreen extends StatefulWidget {
  const LiveApprovalScreen({super.key});

  @override
  State<LiveApprovalScreen> createState() => _LiveApprovalScreenState();
}

class _LiveApprovalScreenState extends State<LiveApprovalScreen> {
  bool _busy = false;

  Future<void> _request() async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = await ApiService.requestLiveApproval();
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.isError) showAppSnack(context, r.message);
  }

  void _simulateApproval() {
    // DEMO ONLY (no backend connected): lets the flow be
    // reviewed end to end. Labelled as such on the button.
    AppState.instance.applyLiveApproval(status: LiveApprovalStatus.approved);
    if (mounted) Navigator.of(context).pop(true);
  }

  void _openSearch() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SearchScreen(
        onOpenRoom: (_) {},
        onOpenHost: (_) {},
      ),
    ));
  }

  /// Batch 6: the profile link comes from the admin-set base
  /// (mizolive.store/u/<id>) and opens the share sheet — no more
  /// hard-coded mizolive.app link, no auto-copy.
  Future<void> _shareProfile() async {
    final s = AppState.instance;
    await ShareSheet.show(context, title: 'Share your profile', link: AppConfig.profileLink(s.userId));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('batch.liveApprovalTitle'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop(false)),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          final status = s.liveApprovalStatus;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (status == LiveApprovalStatus.notRequested) ...[
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primarySoft),
                            child: Icon(Icons.verified_user_outlined, size: 34, color: AppColors.primaryText),
                          ),
                          const SizedBox(height: 14),
                          Text('First live needs approval', style: ts(18, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            'The first time you go live, an admin reviews your account and approves you. After that you can go live any time. Approval usually covers your profile, age and community rules.',
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GradientButton(label: 'Request approval', icon: Icons.send_rounded, loading: _busy, onTap: _busy ? null : _request),
                ],
                if (status == LiveApprovalStatus.pending) ...[
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.goldTint),
                            child: Icon(Icons.hourglass_top_rounded, size: 34, color: AppColors.goldText),
                          ),
                          const SizedBox(height: 14),
                          Text(tr('live.approvalPending'), style: ts(18, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            s.liveApprovalEtaText != null
                                ? '${tr('live.approvalEta')}\n${s.liveApprovalEtaText}'
                                : tr('live.approvalReviewing'),
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                          if (s.liveApprovalEtaAt != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'ETA: ${s.liveApprovalEtaAt}',
                              style: ts(12.5, FontWeight.w700, AppColors.textPrimary),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Grow while waiting.
                  FadeSlideIn(
                    index: 1,
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.trending_up_rounded, size: 20, color: AppColors.primaryText),
                              const SizedBox(width: 9),
                              Expanded(child: Text('Tab tak aap following/followers barhao', style: ts(14.5, FontWeight.w900, AppColors.textPrimary))),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Grow your audience while the admin reviews you — a bigger audience means a bigger first live.',
                            style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: GradientButton(label: 'Find hosts to follow', icon: Icons.search_rounded, height: 46, onTap: _openSearch),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Pressable(
                                  onTap: _shareProfile,
                                  child: Container(
                                    height: 46,
                                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.share_rounded, size: 17, color: AppColors.primaryText),
                                        const SizedBox(width: 6),
                                        Text('Share profile', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (!ApiConfig.isConfigured) ...[
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: _simulateApproval,
                      child: Text('DEMO: simulate admin approval (testing only)', style: ts(12.5, FontWeight.w700, AppColors.textMuted)),
                    ),
                  ],
                ],
                if (status == LiveApprovalStatus.rejected) ...[
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.rose.withValues(alpha: 0.10)),
                            child: const Icon(Icons.cancel_outlined, size: 34, color: AppColors.rose),
                          ),
                          const SizedBox(height: 14),
                          Text('Approval not granted', style: ts(18, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          if (s.liveApprovalRejectReason != null) ...[
                            const SizedBox(height: 8),
                            Text(s.liveApprovalRejectReason!, style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5), textAlign: TextAlign.center),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            'Fix what the admin mentioned and request again. Your profile and content stay as they are.',
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GradientButton(label: 'Request again', icon: Icons.refresh_rounded, loading: _busy, onTap: _busy ? null : _request),
                ],
                if (status == LiveApprovalStatus.approved) ...[
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE7F9EF)),
                            child: const Icon(Icons.check_circle_rounded, size: 36, color: Color(0xFF16A34A)),
                          ),
                          const SizedBox(height: 14),
                          Text('You are approved!', style: ts(18, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            'The admin approved your first live. You can go live any time now.',
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GradientButton(label: tr('live.startLive'), icon: Icons.sensors_rounded, onTap: () => Navigator.of(context).pop(true)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
