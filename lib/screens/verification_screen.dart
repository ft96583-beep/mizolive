import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/payment_flow.dart';

/// Blue-tick verification (Batch 2, system 5).
///
/// A user can BUY a tick (Weekly / Monthly / Lifetime — prices
/// come from AppConfig, i.e. the admin panel, never hard-coded)
/// or ASK the admin for one (grant path — the admin judges the
/// account's quality). The tick shows next to the name on the
/// profile, host profile, chat and live rooms (VerifiedTick).
///
/// Expiry: Weekly/Monthly ticks stop showing the day they end
/// (renew prompt appears); Lifetime never expires; an
/// admin-granted tick can be revoked by the admin.
///
/// Money honesty: buying is a payment flow. While payments are
/// not connected, Buy always shows the honest "not live yet"
/// sheet — a purchase is NEVER faked. In demo mode (no backend)
/// each plan card also offers an explicitly labelled DEMO button
/// to simulate an admin grant for review.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  List<VerificationPlanOption> _plans = AppConfig.verificationPlans;
  bool _loadingPlans = true;
  bool _buying = false;
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    AppState.instance.checkVerificationExpiry();
    _loadPlans();
  }

  Future<void> _loadPlans() async {
    final r = await ApiService.getVerificationPlans();
    if (!mounted) return;
    setState(() {
      _loadingPlans = false;
      if (r.isSuccess && (r.data ?? const []).isNotEmpty) {
        _plans = (r.data ?? []).map(VerificationPlanOption.fromJson).whereType<VerificationPlanOption>().toList();
      }
    });
  }

  VerificationPlanKind? _kindFor(String planId) {
    return switch (planId) {
      'weekly' => VerificationPlanKind.weekly,
      'monthly' => VerificationPlanKind.monthly,
      'lifetime' => VerificationPlanKind.lifetime,
      _ => null,
    };
  }

  Future<void> _buy(VerificationPlanOption plan) async {
    if (_buying) return;
    setState(() => _buying = true);
    final r = await ApiService.buyVerification(plan.id);
    if (!mounted) return;
    setState(() => _buying = false);
    if (r.isUnavailable) {
      await showServiceUnavailableSheet(
        context,
        title: 'Payments are not live yet',
        message: 'Blue tick purchase will be available once payments are connected. You have not been charged anything.',
        summaryLabel: plan.label,
        summaryValue: 'Rs ${plan.priceRs}',
      );
      return;
    }
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    showAppSnack(context, 'Blue tick active — welcome to verified.');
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

  void _simulateGrant(VerificationPlanOption plan) {
    // DEMO ONLY (no backend connected): lets the tick be reviewed
    // everywhere (profile, chat, live). Labelled as such.
    final kind = _kindFor(plan.id);
    if (kind == null) return;
    final expires = kind == VerificationPlanKind.lifetime ? null : DateTime.now().add(Duration(days: plan.durationDays));
    AppState.instance.applyVerification(plan: kind, expiresAt: expires, grantedByAdmin: true);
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
                                    ? 'Not verified yet — buy a plan or ask the admin.'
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
                          Expanded(child: Text('Your tick expires in ${s.verificationDaysLeft} days — renew below so it never drops.', style: ts(12.5, FontWeight.w700, AppColors.goldText, height: 1.4))),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const SectionHeader(title: 'Choose a plan'),
                const SizedBox(height: 6),
                Text('Prices are set by the admin. Payment is confirmed by the server — nothing is charged from this screen alone.', style: ts(12, FontWeight.w500, AppColors.textMuted, height: 1.4)),
                const SizedBox(height: 12),
                if (_loadingPlans)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 26), child: Center(child: CircularProgressIndicator(color: AppColors.primary)))
                else
                  Column(
                    children: List.generate(_plans.length, (i) {
                      final plan = _plans[i];
                      final isActive = s.isVerified && s.verificationLabel == plan.label;
                      return FadeSlideIn(
                        index: i,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 11),
                          padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: isActive ? AppColors.primary : AppColors.border, width: isActive ? 1.8 : 1),
                            boxShadow: AppShadows.card,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(13)),
                                    child: const Icon(Icons.verified_rounded, size: 23, color: Colors.white),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(plan.label, style: ts(15.5, FontWeight.w900, AppColors.textPrimary)),
                                            if (isActive) ...[
                                              const SizedBox(width: 7),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(7)),
                                                child: Text('ACTIVE', style: ts(9, FontWeight.w900, AppColors.primaryText, spacing: 0.6)),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text(plan.durationText, style: ts(12, FontWeight.w600, AppColors.textMuted)),
                                      ],
                                    ),
                                  ),
                                  Text('Rs ${plan.priceRs}', style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                                ],
                              ),
                              const SizedBox(height: 13),
                              GradientButton(
                                label: isActive ? 'Current plan' : 'Buy • Rs ${plan.priceRs}',
                                icon: Icons.lock_outline,
                                loading: _buying,
                                height: 46,
                                onTap: (isActive || _buying) ? null : () => _buy(plan),
                              ),
                              if (!ApiConfig.isConfigured) ...[
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => _simulateGrant(plan),
                                  child: Text('DEMO: simulate admin grant — ${plan.label} (testing only)', style: ts(11.5, FontWeight.w700, AppColors.textMuted)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                const SizedBox(height: 8),
                FadeSlideIn(
                  index: 4,
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Ask the admin instead', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                        const SizedBox(height: 6),
                        Text(
                          'The admin can grant a tick after reviewing your account quality — no payment needed. You will be notified when they decide.',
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
