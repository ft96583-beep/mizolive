import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/device_integrity.dart';
import '../services/localization.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'kyc_screen.dart';

/// Blue-tick verification (Batch 2, system 5 — Batch 3 changed by
/// the video — Batch 5 changed again by Boss — Batch 7 changed by
/// the Hamza review video).
///
/// REQUEST-FROM-ADMIN ONLY (Batch 7, F-14): Hamza removed the Buy
/// system — the page shows NO plans and NO Buy button. Pricing is
/// decided later by the admin ("baad mein decide karenge"), so the
/// plans stay defined in AppConfig.blueTickPlans as the admin's
/// reference only. The user requests a tick from the admin (or the
/// admin gifts one) — NOTHING here works until KYC is approved:
/// the request stays locked behind the KYC gate. The tick shows
/// next to the name on the profile, host profile, chat and live
/// rooms (VerifiedTick).
///
/// Expiry: a Weekly/Monthly/Yearly tick stops showing the day it
/// ends and the user renews it. A Lifetime tick never expires; an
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
    // Batch 14: paid-plan purchase details must never appear
    // in a screenshot / screen recording.
    unawaited(ScreenSecurity.setSecure(true));
    AppState.instance.checkVerificationExpiry();
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    super.dispose();
  }

  Future<void> _requestGrant() async {
    if (_requesting) return;
    if (AppState.instance.kycStatus != KycStatus.approved) {
      showAppSnack(context, 'Complete KYC verification first — the blue tick unlocks once KYC is approved.');
      return;
    }
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): money-moving actions are refused; the app
    // itself keeps working.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Blue tick request')) return;
    if (!mounted) return;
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

  String _kycNote(AppState s) {
    return switch (s.kycStatus) {
      KycStatus.approved => '',
      KycStatus.pending => 'Your KYC is under review — the admin will verify your documents. The blue tick unlocks once KYC is approved.',
      KycStatus.rejected => 'Your KYC was rejected${s.kycRejectReason == null ? '' : ' — ${s.kycRejectReason}'}. Please resubmit your documents to unlock the blue tick.',
      KycStatus.none => 'Blue tick needs KYC verification first — verify your CNIC once and the tick unlocks.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final kycOk = s.kycStatus == KycStatus.approved;
    final hasPendingPurchase = s.pendingTopUps.any((r) => r.purpose == 'blue-tick' && r.status == 'pending');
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
                                    ? 'Not verified yet — ask the admin for a blue tick.'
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
                          Expanded(child: Text('Your tick expires in ${s.verificationDaysLeft} days — renew it below so it never drops.', style: ts(12.5, FontWeight.w700, AppColors.goldText, height: 1.4))),
                        ],
                      ),
                    ),
                  ),
                ],
                if (hasPendingPurchase) ...[
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.gold.withValues(alpha: 0.4))),
                      child: Row(
                        children: [
                          Icon(Icons.hourglass_top_rounded, size: 19, color: AppColors.goldText),
                          const SizedBox(width: 9),
                          Expanded(child: Text('Payment request sent — your blue tick activates once the admin confirms the payment.', style: ts(12.5, FontWeight.w700, AppColors.goldText, height: 1.4))),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                // ---- KYC gate (Batch 5: KYC is mandatory) ----
                if (!kycOk)
                  FadeSlideIn(
                    index: 2,
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(13)),
                                child: Icon(Icons.badge_outlined, size: 22, color: AppColors.goldText),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text('KYC verification required', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(_kycNote(s), style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                          const SizedBox(height: 12),
                          GradientButton(
                            label: s.kycStatus == KycStatus.rejected ? 'Resubmit KYC' : 'Complete KYC verification',
                            icon: Icons.badge_outlined,
                            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KycScreen())),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // ---- Ask the admin (gift / request path) ----
                  FadeSlideIn(
                    index: 3,
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Ask the admin for a blue tick', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                          const SizedBox(height: 6),
                          Text(
                            'The admin can also gift you a blue tick after reviewing your account quality. You will be notified when they decide.',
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
