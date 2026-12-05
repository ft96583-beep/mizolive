import 'dart:async';

import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/device_integrity.dart';
import '../services/localization.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'kyc_screen.dart';
import 'manual_payment_screen.dart';

/// Blue-tick verification (Batch 2, system 5 — Batch 3 changed by
/// the video — Batch 5 changed again by Boss — Batch 7 changed by
/// the Hamza review video).
///
/// BUY IS BACK (2026-12-05, Boss: "Ha lagao, proper working ho"):
/// Batch 7 had removed the Buy system; the plans below are now
/// wired to the real purchase flow — plans from the server
/// (GET /verification/plans, admin-set prices, never hard-coded),
/// Buy calls POST /verification/buy (creates a `pending_payment`
/// order), then the manual payment flow (TID + screenshot proof)
/// and the tick activates ONLY after the admin confirms the
/// payment. A pending payment never grants a tick (see
/// ApiService._applyVerificationJson). The request-from-admin
/// path (free grant) stays alongside the paid path. NOTHING here
/// works until KYC is approved: buying stays locked behind the
/// KYC gate. The tick shows next to the name on the profile, host
/// profile, chat and live rooms (VerifiedTick).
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
  // M6 buy flow: server plans (prices from the admin, never
  // hard-coded), the selected plan and the in-flight buy.
  List<VerificationPlanOption> _plans = [];
  bool _loadingPlans = true;
  int _selectedPlan = 0;
  bool _buying = false;

  @override
  void initState() {
    super.initState();
    // Batch 14: paid-plan purchase details must never appear
    // in a screenshot / screen recording.
    unawaited(ScreenSecurity.setSecure(true));
    AppState.instance.checkVerificationExpiry();
    _loadPlans();
  }

  /// Plans come from GET /verification/plans. In demo mode (no
  /// backend) that call returns the AppConfig defaults; connected,
  /// an empty server list means the admin has not set plans yet —
  /// the honest "not set yet" state shows instead of demo prices.
  Future<void> _loadPlans() async {
    final r = await ApiService.getVerificationPlans();
    if (!mounted) return;
    final plans = r.isSuccess
        ? r.data!
              .map(VerificationPlanOption.fromJson)
              .whereType<VerificationPlanOption>()
              .toList()
        : <VerificationPlanOption>[];
    setState(() {
      _plans = plans;
      _loadingPlans = false;
      if (_selectedPlan >= _plans.length) _selectedPlan = 0;
    });
    if (!r.isSuccess) {
      showAppSnack(context, r.message);
    }
  }

  /// Buy the selected plan, proper working: order first
  /// (POST /verification/buy → `pending_payment`, never a grant),
  /// then the manual payment flow for the TID + screenshot proof.
  /// The tick activates only after the admin confirms the payment.
  Future<void> _buyPlan() async {
    if (_buying || _plans.isEmpty) return;
    final plan = _plans[_selectedPlan];
    if (AppState.instance.kycStatus != KycStatus.approved) {
      showAppSnack(context, 'Complete KYC verification first — the blue tick unlocks once KYC is approved.');
      return;
    }
    // Batch 14 — tampered device: money-moving actions refused.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Blue tick purchase')) return;
    if (!mounted) return;
    // No payment method set yet: creating the order now would
    // strand it (the user could never pay for it), so stop here.
    if (AppConfig.paymentMethods.isEmpty) {
      showAppSnack(context, 'Payment methods are not set yet — the admin will add them soon.');
      return;
    }
    setState(() => _buying = true);
    final r = await ApiService.buyVerification(plan.id);
    if (!mounted) return;
    setState(() => _buying = false);
    if (!r.isSuccess) {
      showAppSnack(context, r.message);
      return;
    }
    // Order created (pending_payment). The user now pays manually;
    // itemTitle carries the plan id so the server resolves the
    // exact plan bought when the admin approves the payment.
    final submitted = await ManualPaymentScreen.show(
      context,
      kind: 'blue-tick',
      itemTitle: 'Blue Tick — ${plan.id}',
      amountRs: plan.priceRs,
    );
    if (!mounted) return;
    if (submitted) {
      showAppSnack(context, 'Request sent — the admin will confirm your payment, then your blue tick activates.');
    }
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

  String _kycNote(AppState s) {
    return switch (s.kycStatus) {
      KycStatus.approved => '',
      KycStatus.pending => 'Your KYC is under review — the admin will verify your documents. The blue tick unlocks once KYC is approved.',
      KycStatus.rejected => 'Your KYC was rejected${s.kycRejectReason == null ? '' : ' — ${s.kycRejectReason}'}. Please resubmit your documents to unlock the blue tick.',
      KycStatus.none => 'Blue tick needs KYC verification first — verify your CNIC once and the tick unlocks.',
    };
  }

  /// One selectable plan row — label + duration + server price.
  Widget _planRow(int index) {
    final plan = _plans[index];
    final selected = index == _selectedPlan;
    return Pressable(
      onTap: () => setState(() => _selectedPlan = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected ? AppColors.primaryText : AppColors.textMuted,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plan.label, style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(plan.durationText, style: ts(12, FontWeight.w600, AppColors.textSecondary)),
                ],
              ),
            ),
            Text(AppConfig.money(plan.priceRs), style: ts(14.5, FontWeight.w900, AppColors.primaryText)),
          ],
        ),
      ),
    );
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
                                    ? 'Not verified yet — buy a plan below or ask the admin for a blue tick.'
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
                  // ---- Buy a blue tick (M6, Boss 2026-12-05) ----
                // Plans are server-priced; buying is KYC-locked and
                // the tick activates only after the admin confirms
                // the manual payment — never from the Buy tap.
                if (kycOk) ...[
                  const SizedBox(height: 20),
                  FadeSlideIn(
                    index: 3,
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Buy a blue tick', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                          const SizedBox(height: 6),
                          Text(
                            'Pick a plan and pay with JazzCash, EasyPaisa or bank. The admin confirms your payment and the tick activates — it is never instant.',
                            style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                          ),
                          const SizedBox(height: 14),
                          if (_loadingPlans)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 18),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (_plans.isEmpty)
                            Text(
                              'Blue tick plans are not set yet — the admin will add them soon.',
                              style: ts(12.5, FontWeight.w600, AppColors.textSecondary, height: 1.45),
                            )
                          else ...[
                            for (var i = 0; i < _plans.length; i++) ...[
                              _planRow(i),
                              if (i < _plans.length - 1) const SizedBox(height: 10),
                            ],
                            const SizedBox(height: 14),
                            GradientButton(
                              label: 'Buy ${_plans[_selectedPlan].label} — ${AppConfig.money(_plans[_selectedPlan].priceRs)}',
                              icon: Icons.verified_rounded,
                              loading: _buying,
                              onTap: _buying ? null : _buyPlan,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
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
