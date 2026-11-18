import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'kyc_screen.dart';
import 'manual_payment_screen.dart';

/// Blue-tick verification (Batch 2, system 5 — Batch 3 changed by
/// the video — Batch 5 changed again by Boss).
///
/// PAID + admin gift + user request, with KYC MANDATORY (Boss,
/// 2026-11-18): the tick comes in four plans — Weekly / Monthly /
/// Yearly / Lifetime — priced by the admin (AppConfig.blueTickPlans,
/// /config `blue_tick_plans`). Buying runs the manual payment flow:
/// the user pays, submits the TID, and the request stays PENDING
/// until the admin confirms the payment — the tick activates only
/// then (or by an admin grant). The admin can also gift a tick, and
/// the user can request one — but NOTHING here works until KYC is
/// approved: buy and request are both locked behind the KYC gate.
/// The tick shows next to the name on the profile, host profile,
/// chat and live rooms (VerifiedTick).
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
  BlueTickPlan? _selected;
  bool _buying = false;

  @override
  void initState() {
    super.initState();
    AppState.instance.checkVerificationExpiry();
    _selected = AppConfig.blueTickPlans.length > 1 ? AppConfig.blueTickPlans[1] : AppConfig.blueTickPlans.first;
  }

  Future<void> _requestGrant() async {
    if (_requesting) return;
    if (AppState.instance.kycStatus != KycStatus.approved) {
      showAppSnack(context, 'Complete KYC verification first — the blue tick unlocks once KYC is approved.');
      return;
    }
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

  Future<void> _buy() async {
    final plan = _selected;
    if (plan == null || _buying) return;
    if (AppState.instance.kycStatus != KycStatus.approved) {
      showAppSnack(context, 'Complete KYC verification first — the blue tick unlocks once KYC is approved.');
      return;
    }
    setState(() => _buying = true);
    final submitted = await ManualPaymentScreen.show(
      context,
      kind: 'blue-tick',
      itemTitle: 'Blue tick — ${plan.label}',
      amountRs: plan.priceRs,
    );
    if (!mounted) return;
    setState(() => _buying = false);
    if (submitted) {
      showAppSnack(context, 'Payment request sent — the admin activates your blue tick after confirming the payment.');
    }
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
                                    ? 'Not verified yet — buy a plan below, or ask the admin for one.'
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
                // ---- Paid plans (Batch 5) ----
                // Always visible (Fix 5): the user sees the plans and
                // prices first; buying and requesting stay locked
                // behind KYC — the gate is on the actions, not the list.
                  FadeSlideIn(
                    index: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionHeader(title: 'Choose a plan'),
                        const SizedBox(height: 10),
                        for (final plan in AppConfig.blueTickPlans) ...[
                          Pressable(
                            onTap: () => setState(() => _selected = plan),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: _selected == plan ? AppColors.primary : AppColors.border, width: _selected == plan ? 1.6 : 1),
                                boxShadow: AppShadows.card,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(color: _selected == plan ? AppColors.primary : AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                                    child: Icon(Icons.verified_rounded, size: 21, color: _selected == plan ? Colors.white : AppColors.primaryText),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(plan.label, style: ts(14.5, FontWeight.w900, AppColors.textPrimary)),
                                        const SizedBox(height: 2),
                                        Text(
                                          plan.duration == null ? 'Never expires' : 'Valid for ${plan.duration!.inDays} days',
                                          style: ts(11.5, FontWeight.w600, AppColors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(AppConfig.money(plan.priceRs), style: ts(15, FontWeight.w900, AppColors.primaryText)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        GradientButton(
                          label: _selected == null ? 'Buy blue tick' : 'Buy • ${_selected!.label} ${AppConfig.money(_selected!.priceRs)}',
                          icon: Icons.verified_rounded,
                          loading: _buying,
                          onTap: _buying || _selected == null
                              ? null
                              : () {
                                  if (!kycOk) {
                                    showAppSnack(context, 'Complete KYC verification first — the blue tick unlocks once KYC is approved.');
                                    return;
                                  }
                                  _buy();
                                },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'You pay with JazzCash, EasyPaisa or bank — the admin activates your tick after confirming the payment. No tick is given before that.',
                          textAlign: TextAlign.center,
                          style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.45),
                        ),
                      ],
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
