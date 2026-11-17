import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Blue-tick verification (Batch 2, system 5 — Batch 3 changed
/// by the video).
///
/// ADMIN-GRANT ONLY (video [6:27–6:48]): the blue tick must NOT
/// be purchasable — it is granted officially, by the admin alone,
/// after reviewing the account's quality. The user can only
/// REQUEST one from here; the admin decides. The Batch-2 buy flow
/// (Weekly / Monthly / Lifetime purchase) was removed.
/// The tick shows next to the name on the profile, host profile,
/// chat and live rooms (VerifiedTick).
///
/// Expiry: an admin-granted tick can carry an expiry (e.g. a
/// Monthly grant); it stops showing the day it ends and the user
/// asks the admin to renew it. A Lifetime grant never expires; an
/// admin-granted tick can be revoked by the admin.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    AppState.instance.checkVerificationExpiry();
  }

  Future<void> _requestGrant() async {
    if (_requesting) return;
    setState(() => _requesting = true);
    final r = await ApiService.requestVerificationGrant();
    if (!mounted) return;
    setState(() => _requesting = false);
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    showAppSnack(context, 'Request sent to the admin. They review your account quality and decide.');
  }

  void _simulateGrant() {
    // DEMO ONLY (no backend connected): lets the tick be reviewed
    // everywhere (profile, chat, live). Labelled as such. Grants a
    // Monthly tick, as an admin would.
    AppState.instance.applyVerification(
      plan: VerificationPlanKind.monthly,
      expiresAt: DateTime.now().add(const Duration(days: 30)),
      grantedByAdmin: true,
    );
    showAppSnack(context, 'DEMO: tick granted by admin (testing only).');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('batch.verificationTitle'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Current status ----
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(17, 16, 17, 15),
                    decoration: BoxDecoration(
                      gradient: s.isVerified ? AppColors.primaryGradient : null,
                      color: s.isVerified ? null : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: s.isVerified ? Colors.transparent : AppColors.border),
                      boxShadow: AppShadows.card,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: s.isVerified ? Colors.white.withValues(alpha: 0.22) : AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                          child: Icon(Icons.verified_rounded, size: 26, color: s.isVerified ? Colors.white : AppColors.primaryText),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(child: Text(s.userName, style: ts(15.5, FontWeight.w900, s.isVerified ? Colors.white : AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                  if (s.isVerified) ...[const SizedBox(width: 5), const VerifiedTick(size: 17)],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                !s.isVerified
                                    ? 'Not verified yet — only the admin can grant a blue tick. Request one below.'
                                    : s.verificationPlan == VerificationPlanKind.lifetime
                                        ? 'Lifetime verified — never expires.'
                                        : 'Verified • ${s.verificationLabel} • ${s.verificationDaysLeft ?? 0} days left',
                                style: ts(12, FontWeight.w600, s.isVerified ? Colors.white.withValues(alpha: 0.85) : AppColors.textSecondary, height: 1.35),
                              ),
                              if (s.isVerified && s.verificationGrantedByAdmin)
                                Text('Granted by admin — the admin can revoke it.', style: ts(11.5, FontWeight.w600, s.isVerified ? Colors.white.withValues(alpha: 0.75) : AppColors.textMuted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (s.isVerified && s.verificationPlan != VerificationPlanKind.lifetime && (s.verificationDaysLeft ?? 99) <= 7) ...[
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.gold.withValues(alpha: 0.4))),
                      child: Row(
                        children: [
                          Icon(Icons.schedule_rounded, size: 19, color: AppColors.goldText),
                          const SizedBox(width: 9),
                          Expanded(child: Text('Your tick expires in ${s.verificationDaysLeft} days — ask the admin to renew it so it never drops.', style: ts(12.5, FontWeight.w700, AppColors.goldText, height: 1.4))),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                // ---- Ask the admin (the only way to get a tick) ----
                FadeSlideIn(
                  index: 2,
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Ask the admin for a blue tick', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                        const SizedBox(height: 6),
                        Text(
                          'The blue tick is granted officially by the admin after reviewing your account quality — it cannot be bought. You will be notified when they decide.',
                          style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                        ),
                        const SizedBox(height: 12),
                        Pressable(
                          onTap: _requesting ? null : _requestGrant,
                          child: Container(
                            height: 48,
                            decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.mark_email_read_outlined, size: 19, color: AppColors.primaryText),
                                const SizedBox(width: 8),
                                Text(
                                  s.verificationRequested ? 'Request sent — waiting for admin' : 'Request from admin',
                                  style: ts(13.5, FontWeight.w800, AppColors.textPrimary),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!ApiConfig.isConfigured) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _simulateGrant,
                            child: Text('DEMO: simulate admin grant — Monthly (testing only)', style: ts(11.5, FontWeight.w700, AppColors.textMuted)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
