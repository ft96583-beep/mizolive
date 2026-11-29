import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/app_config.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/payment_flow.dart';
import '../widgets/remote_media.dart';
import 'manual_payment_screen.dart';

/// Premium plans (product configuration).
class _PremiumPlan {
  final String id;
  final String name;
  final int priceRs;
  final String period;
  final List<Color> colors;
  final List<String> perks;
  const _PremiumPlan({required this.id, required this.name, required this.priceRs, required this.period, required this.colors, required this.perks});
}

/// Premium plans come from the ADMIN, not from this file:
/// GET /config -> `vip_tiers` (AppConfig.vipTiers). The local
/// list below is only the fallback for when the server sent no
/// tiers at all (it always sends them — the seed has all three).
/// Colours are presentation only; price, period and perks are
/// the admin's. The old hardcoded Rs 299 / 599 / 1999 list is
/// gone — the server's tiers are Rs 499 / 999 / 1999.
List<_PremiumPlan> _plansFromTiers() {
  const fallbackPerks = {
    'vip-silver': ['Silver name frame', 'Premium badge on profile', 'Priority in chat'],
    'vip-gold': ['Golden name frame & entry banner', 'Premium badge + chat bubble style', 'Priority support', 'Exclusive gift discounts'],
    'vip-diamond': ['Diamond frame & animated entry', 'All Gold perks', 'Top placement in rooms', 'Dedicated support line'],
  };
  const fallbackColors = {
    'vip-silver': [Color(0xFFC7D2DC), Color(0xFF7E8FA0)],
    'vip-gold': [Color(0xFFFFD34D), Color(0xFFC07F00)],
    'vip-diamond': [Color(0xFF67E8F9), Color(0xFF2563EB)],
  };
  final tiers = AppConfig.vipTiers;
  if (tiers.isEmpty) {
    return const [
      _PremiumPlan(id: 'vip-silver', name: 'Silver', priceRs: 299, period: '/month', colors: [Color(0xFFC7D2DC), Color(0xFF7E8FA0)], perks: ['Silver name frame', 'Premium badge on profile', 'Priority in chat']),
      _PremiumPlan(id: 'vip-gold', name: 'Gold', priceRs: 599, period: '/month', colors: [Color(0xFFFFD34D), Color(0xFFC07F00)], perks: ['Golden name frame & entry banner', 'Premium badge + chat bubble style', 'Priority support', 'Exclusive gift discounts']),
      _PremiumPlan(id: 'vip-diamond', name: 'Diamond', priceRs: 1999, period: '/month', colors: [Color(0xFF67E8F9), Color(0xFF2563EB)], perks: ['Diamond frame & animated entry', 'All Gold perks', 'Top placement in rooms', 'Dedicated support line']),
    ];
  }
  return tiers
      .map(
        (t) => _PremiumPlan(
          id: t.id,
          name: t.name,
          priceRs: t.priceRs,
          period: t.period,
          colors: fallbackColors[t.id] ?? const [Color(0xFFF5B301), Color(0xFFFF7A1A)],
          perks: t.perks.isNotEmpty ? t.perks : (fallbackPerks[t.id] ?? const <String>[]),
        ),
      )
      .toList();
}

/// Premium Club. Subscribing runs the REAL checkout: backend order
/// → JazzCash/EasyPaisa handoff → server confirmation. Only a
/// server-confirmed payment activates Premium
/// (applyServerPremium). While payments are not connected, the
/// checkout sheet shows the honest unavailable state and nothing
/// is activated.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  int _selected = 1;
  bool _preparing = false;

  /// Plans from the admin's vip_tiers (see _plansFromTiers).
  /// The selection is clamped — an admin with fewer tiers than
  /// the saved index must never crash the screen.
  List<_PremiumPlan> get _plans {
    final plans = _plansFromTiers();
    if (_selected >= plans.length) _selected = plans.length - 1;
    if (_selected < 0) _selected = 0;
    return plans;
  }

  Future<void> _subscribe() async {
    if (_preparing) return;
    final plan = _plans[_selected];
    // Batch 3: with admin-set payment methods the manual flow
    // runs (QR + Pay Now + proof → admin). A manual request is
    // NOT a payment confirmation — Premium activates only when
    // the admin confirms it, never from the request itself.
    if (AppConfig.paymentMethods.isNotEmpty) {
      final submitted = await ManualPaymentScreen.show(
        context,
        kind: 'vip',
        itemTitle: '${plan.name} Premium',
        amountRs: plan.priceRs,
      );
      if (!mounted) return;
      if (submitted) {
        showAppSnack(context, 'Request sent — the admin will confirm your payment, then ${plan.name} Premium activates.');
      }
      return;
    }
    // Brief preparing animation on the button before the checkout
    // sheet opens (the sheet itself reports the honest state).
    setState(() => _preparing = true);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    setState(() => _preparing = false);
    final paid = await showCheckoutSheet(
      context,
      kind: 'vip',
      refId: plan.id,
      itemTitle: '${plan.name} Premium',
      amountRs: plan.priceRs,
    );
    if (!mounted) return;
    if (paid) {
      // The server confirmed payment for exactly this plan order;
      // only now is Premium applied.
      AppState.instance.applyServerPremium(plan.name);
      showAppSnack(context, '${plan.name} Premium is now active on your account.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Premium Club', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Status hero ----
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                    decoration: BoxDecoration(gradient: AppColors.premiumGradient, borderRadius: BorderRadius.circular(24), boxShadow: AppShadows.raised),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(14)),
                              child: const Icon(Icons.workspace_premium, size: 26, color: AppColors.premiumInk),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.isPremium ? '${s.premiumPlanName} Premium' : 'Not a Premium member yet', style: ts(17.5, FontWeight.w900, Colors.white)),
                                  Text(s.isPremium ? 'Your premium perks are active' : 'Unlock the premium Mizo Live experience', style: ts(12, FontWeight.w500, AppColors.onMediaMuted)),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(color: s.isPremium ? AppColors.pakGreen : Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                              child: Text(s.isPremium ? 'ACTIVE' : 'INACTIVE', style: ts(10, FontWeight.w900, Colors.white, spacing: 0.7)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final perk in ['Golden frames', 'Entry banners', 'Premium badge', 'Priority support'])
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.glassBorder)),
                                child: Text(perk, style: ts(11, FontWeight.w700, Colors.white)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // ---- Preview on your profile (Batch 6, V1-F4):
                // the selected plan, shown the way it will look on
                // the user's own profile — frame, badge + entry
                // banner sample — before they pay.
                const SectionHeader(title: 'Preview on your profile'),
                const SizedBox(height: 12),
                FadeSlideIn(
                  index: 1,
                  child: SurfaceCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: _plans[_selected].colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
                              child: Container(
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                                padding: const EdgeInsets.all(1.5),
                                child: const UserAvatar(size: 52),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(child: Text(s.userName, style: ts(15.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                      const SizedBox(width: 5),
                                      const VerifiedTick(size: 15),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(gradient: LinearGradient(colors: _plans[_selected].colors), borderRadius: BorderRadius.circular(7)),
                                    child: Text('${_plans[_selected].name} Premium', style: ts(10.5, FontWeight.w900, Colors.white)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                          decoration: BoxDecoration(gradient: LinearGradient(colors: _plans[_selected].colors, begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              const Icon(Icons.workspace_premium, size: 17, color: Colors.white),
                              const SizedBox(width: 8),
                              Expanded(child: Text('${s.userName} entered with ${_plans[_selected].name} Premium', style: ts(12, FontWeight.w800, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text('This is how ${_plans[_selected].name} will look on your profile and when you enter a room.', style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Choose your plan'),
                const SizedBox(height: 12),
                for (var i = 0; i < _plans.length; i++) ...[
                  FadeSlideIn(index: i + 1, child: _planCard(i)),
                  const SizedBox(height: 12),
                ],
                // ---- Entry banners (Batch 3): admin-set banners
                // (AppConfig.entryBanners); the defaults are bundled
                // gradient previews until the admin sets real art.
                const SizedBox(height: 8),
                const SectionHeader(title: 'Entry banners'),
                const SizedBox(height: 12),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AppConfig.entryBanners.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final b = AppConfig.entryBanners[i];
                      final palette = AppColors.coverPalettes[i % AppColors.coverPalettes.length];
                      return Container(
                        width: 150,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: palette, begin: Alignment.topLeft, end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: AppShadows.card,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (b.imageUrl.isNotEmpty) RemoteMedia(url: b.imageUrl, size: 92, borderRadius: 16),
                            Align(
                              alignment: Alignment.bottomLeft,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35)),
                                child: Text(b.name, style: ts(12, FontWeight.w800, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 4),
                GradientButton(
                  label: _preparing
                      ? 'Preparing checkout…'
                      : (s.isPremium && s.premiumPlanName == _plans[_selected].name ? 'This plan is active' : 'Subscribe • ${AppConfig.money(_plans[_selected].priceRs)}${_plans[_selected].period}'),
                  icon: Icons.lock_outline,
                  gradient: AppColors.goldGradient,
                  darkLabel: true,
                  loading: _preparing,
                  onTap: _preparing || (s.isPremium && s.premiumPlanName == _plans[_selected].name) ? null : _subscribe,
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text('Pay securely with JazzCash or EasyPaisa. Premium activates only after your payment is confirmed.', textAlign: TextAlign.center, style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _featureLabel(String feature) => switch (feature) {
        'visitors' => 'See who visited your profile',
        _ => feature,
      };

  Widget _planCard(int i) {
    final p = _plans[i];
    final sel = i == _selected;
    final active = AppState.instance.isPremium && AppState.instance.premiumPlanName == p.name;
    return Pressable(
      onTap: () => setState(() => _selected = i),
      child: AnimatedScale(
        scale: sel ? 1.015 : 1.0,
        duration: AppMotion.fast,
        curve: AppMotion.enter,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sel ? AppColors.gold : AppColors.border, width: sel ? 1.8 : 1),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(gradient: LinearGradient(colors: p.colors), borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.workspace_premium, size: 22, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: ts(15.5, FontWeight.w900, AppColors.textPrimary)),
                        Text('${AppConfig.money(p.priceRs)}${p.period}', style: ts(12.5, FontWeight.w700, AppColors.goldText)),
                      ],
                    ),
                  ),
                  if (active)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(7)),
                      child: Text('ACTIVE', style: ts(9.5, FontWeight.w900, Colors.white, spacing: 0.6)),
                    )
                  else
                    AnimatedScale(
                      scale: sel ? 1 : 0.4,
                      duration: AppMotion.med,
                      curve: Curves.easeOutBack,
                      child: Icon(Icons.check_circle, size: 21, color: AppColors.goldText),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              for (final perk in p.perks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.check_rounded, size: 15, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text(perk, style: ts(12.5, FontWeight.w600, AppColors.textSecondary))),
                    ],
                  ),
                ),
              // Batch 5 (Boss): the admin decides which plan gets
              // which feature — the plan's feature list comes from
              // /config `plan_features`, not from this file.
              for (final f in AppConfig.planFeatures[p.id] ?? const <String>[])
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.star_rounded, size: 15, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_featureLabel(f), style: ts(12.5, FontWeight.w700, AppColors.textPrimary))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
