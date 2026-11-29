import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/app_config.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../services/security.dart';
import '../widgets/common.dart';
import '../widgets/payment_flow.dart';
import 'cashout_screen.dart';
import 'kyc_screen.dart';
import 'manual_payment_screen.dart';
import 'rewards_screen.dart';
import 'txn_history_screen.dart';

/// Wallet — REAL money flows only:
///  • Balances come from the server (ApiService.getWallet) and
///    are applied via AppState.applyServerWallet.
///  • Recharge = select package → checkout sheet creates a
///    payment order on the backend → JazzCash/EasyPaisa handoff →
///    server confirms → balance refreshes. While payments are
///    not connected the sheet shows "Payments are not live yet"
///    and NOTHING is credited. There is no local add-coins path.
///  • Payout requests go to the API; unconnected = unavailable.
///  • History comes from GET /wallet/transactions (empty state
///    until the backend feeds it).
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  int _selectedPkg = 2;
  bool _preparing = false;

  /// Coin packages from the admin (GET /config -> `coin_packages`,
  /// AppConfig.coinPackages). The selection is clamped — an admin
  /// with fewer packages than the saved index must never crash.
  List<CoinPackage> get _packages {
    final pkgs = AppConfig.coinPackages;
    if (_selectedPkg >= pkgs.length) _selectedPkg = pkgs.length - 1;
    if (_selectedPkg < 0) _selectedPkg = 0;
    return pkgs;
  }

  // Batch 8 (H-29): one distinct icon per coin pack.
  static const _packIcons = [
    Icons.monetization_on,
    Icons.stars_rounded,
    Icons.diamond_outlined,
    Icons.workspace_premium_rounded,
    Icons.emoji_events_rounded,
    Icons.rocket_launch_rounded,
  ];

  @override
  void initState() {
    super.initState();
    // Batch 11: no screenshots / screen recording while balances
    // are on screen.
    unawaited(ScreenSecurity.setSecure(true));
    ApiService.getWallet();
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    super.dispose();
  }

  Future<void> _recharge() async {
    if (_preparing) return;
    final p = _packages[_selectedPkg];
    // Batch 3: when the admin has set payment methods, the manual
    // flow runs (QR + Pay Now + screenshot/TID submit → admin) —
    // the "Payments are not live yet" dialog is gone. Otherwise
    // the gateway checkout sheet (with its honest state) runs.
    if (AppConfig.paymentMethods.isNotEmpty) {
      final submitted = await ManualPaymentScreen.show(
        context,
        kind: 'recharge',
        itemTitle: '${p.coins + p.bonus} coins',
        amountRs: p.priceRs,
        coins: p.coins + p.bonus,
      );
      if (!mounted) return;
      if (submitted) {
        showAppSnack(context, tr('pay.requestSent'));
        setState(() {});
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
      kind: 'recharge',
      refId: 'coins-${p.coins}',
      itemTitle: '${p.coins + p.bonus} coins',
      amountRs: p.priceRs,
    );
    if (!mounted) return;
    if (paid) {
      showAppSnack(context, 'Recharge confirmed — your balance is updated.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('wallet.title'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        actions: [
          IconButton(
            icon: const Icon(Icons.card_giftcard, size: 22),
            tooltip: 'Rewards',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RewardsScreen())),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Balance hero ----
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                    decoration: BoxDecoration(gradient: AppColors.premiumGradient, borderRadius: BorderRadius.circular(24), boxShadow: AppShadows.raised),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.monetization_on, size: 20, color: AppColors.gold),
                            const SizedBox(width: 7),
                            Text(tr('wallet.balance'), style: ts(12.5, FontWeight.w700, AppColors.onMediaMuted)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                              child: Row(
                                children: [
                                  const Icon(Icons.diamond, size: 13, color: Color(0xFF7DD3FC)),
                                  const SizedBox(width: 4),
                                  TweenAnimationBuilder<int>(
                                    tween: IntTween(begin: 0, end: s.diamonds),
                                    duration: const Duration(milliseconds: 700),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, v, _) => Text('$v', style: ts(12, FontWeight.w800, Colors.white)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TweenAnimationBuilder<int>(
                          tween: IntTween(begin: 0, end: s.coins),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (context, v, _) => Text('$v', style: ts(36, FontWeight.w900, Colors.white)),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Pressable(
                                onTap: _recharge,
                                child: Container(
                                  height: 44,
                                  decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(14)),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.add_circle_outline, size: 18, color: AppColors.premiumInk),
                                      const SizedBox(width: 7),
                                      Text(tr('wallet.recharge'), style: ts(14, FontWeight.w900, AppColors.premiumInk)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Pressable(
                                onTap: () {
                                  showAppSnack(context, 'Use the payout section below to cash out diamonds.');
                                },
                                child: Container(
                                  height: 44,
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.glassBorder)),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.payments_outlined, size: 18, color: Colors.white),
                                      const SizedBox(width: 7),
                                      Text(tr('wallet.cashOut'), style: ts(14, FontWeight.w800, Colors.white)),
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
                const SizedBox(height: 20),
                SectionHeader(title: '${tr('wallet.recharge')} coins'),
                const SizedBox(height: 6),
                Text('Pay securely with JazzCash or EasyPaisa. Coins are credited only after your payment is confirmed.', style: ts(12, FontWeight.w500, AppColors.textMuted, height: 1.4)),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 0.86),
                  itemCount: _packages.length,
                  itemBuilder: (context, i) {
                    final p = _packages[i];
                    final sel = i == _selectedPkg;
                    return FadeSlideIn(
                      index: i,
                      child: Pressable(
                        onTap: () => setState(() => _selectedPkg = i),
                        // Batch 8 (H-29): NO scale on select any
                        // more — the card never grows/shrinks, so
                        // the grid never jumps. The selected card
                        // is marked by its gold border + check only.
                        child: AnimatedContainer(
                          duration: AppMotion.fast,
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                          decoration: BoxDecoration(
                            color: sel ? AppColors.goldTint : AppColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: sel ? AppColors.gold : AppColors.border, width: sel ? 1.8 : 1),
                            boxShadow: AppShadows.card,
                          ),
                          child: Stack(
                            children: [
                              if (sel)
                                Positioned(
                                  top: 0,
                                  right: 2,
                                  child: Icon(Icons.check_circle, size: 17, color: AppColors.goldText),
                                ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  // Batch 8 (H-29): the POPULAR slot
                                  // is RESERVED on every card — a
                                  // non-popular pack shows the same
                                  // empty space, so all cards line up.
                                  SizedBox(
                                    height: 20,
                                    child: p.popular
                                        ? Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            margin: const EdgeInsets.only(bottom: 5),
                                            decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(7)),
                                            child: Text('POPULAR', style: ts(8.5, FontWeight.w900, AppColors.premiumInk, spacing: 0.6)),
                                          )
                                        : null,
                                  ),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        // Batch 8 (H-29): every pack
                                        // has its OWN icon now.
                                        Icon(_packIcons[i % _packIcons.length], size: 16, color: AppColors.goldText),
                                        const SizedBox(width: 4),
                                        Text('${p.coins}', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
                                      ],
                                    ),
                                  ),
                                  if (p.bonus > 0)
                                    FittedBox(fit: BoxFit.scaleDown, child: Text('+${p.bonus} bonus', style: ts(10.5, FontWeight.w800, AppColors.primary))),
                                  const SizedBox(height: 3),
                                  FittedBox(fit: BoxFit.scaleDown, child: Text(AppConfig.money(p.priceRs), style: ts(12, FontWeight.w700, AppColors.textSecondary))),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                GradientButton(
                  label: _preparing ? 'Preparing checkout…' : '${tr('wallet.recharge')} • ${AppConfig.money(_packages[_selectedPkg].priceRs)}',
                  icon: Icons.lock_outline,
                  gradient: AppColors.goldGradient,
                  darkLabel: true,
                  loading: _preparing,
                  onTap: _preparing ? null : _recharge,
                ),
                const SizedBox(height: 22),
                // ---- My top-up requests (Batch 3) ----
                AnimatedBuilder(
                  animation: AppState.instance,
                  builder: (context, _) {
                    final reqs = AppState.instance.pendingTopUps;
                    if (reqs.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionHeader(title: tr('pay.myRequests')),
                        const SizedBox(height: 4),
                        Text('The admin usually checks payments within 1–4 hours.', style: ts(12, FontWeight.w600, AppColors.textMuted)),
                        const SizedBox(height: 10),
                        SurfaceCard(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          child: Column(
                            children: [
                              for (var i = 0; i < reqs.length; i++) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(11)),
                                        child: Icon(Icons.receipt_long_outlined, size: 19, color: AppColors.goldText),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(reqs[i].itemTitle.isNotEmpty ? reqs[i].itemTitle : '${reqs[i].methodName} • ${AppConfig.money(reqs[i].amountRs)}', style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                            Text(reqs[i].itemTitle.isNotEmpty ? '${reqs[i].methodName} • ${AppConfig.money(reqs[i].amountRs)} • TID ${reqs[i].transactionId}' : 'TID ${reqs[i].transactionId}', style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(8)),
                                        child: Text(tr('pay.pending'), style: ts(11, FontWeight.w900, AppColors.goldText)),
                                      ),
                                    ],
                                  ),
                                ),
                                if (i < reqs.length - 1) const Divider(height: 1),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                      ],
                    );
                  },
                ),
                SectionHeader(title: '${tr('wallet.cashOut')} diamonds'),
                const SizedBox(height: 10),
                // Batch 2, system 3 — KYC status, tap to verify.
                AnimatedBuilder(
                  animation: s,
                  builder: (context, _) {
                    final kyc = AppState.instance.kycStatus;
                    final ok = kyc == KycStatus.approved;
                    return Pressable(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KycScreen())),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: ok ? const Color(0xFFE7F9EF) : AppColors.goldTint,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: ok ? const Color(0xFF16A34A).withValues(alpha: 0.35) : AppColors.gold.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(ok ? Icons.verified_user_rounded : Icons.badge_outlined, size: 20, color: ok ? const Color(0xFF16A34A) : AppColors.goldText),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                ok
                                    ? 'KYC verified — payouts unlocked'
                                    : kyc == KycStatus.pending
                                        ? 'KYC under review — payouts unlock after approval'
                                        : 'KYC required for payouts — tap to verify',
                                style: ts(12.5, FontWeight.w800, ok ? const Color(0xFF16A34A) : AppColors.goldText, height: 1.35),
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: ok ? const Color(0xFF16A34A) : AppColors.goldText),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                // Batch 7 (F-09): cash-out is a dedicated page now —
                // the inline section is gone; this opens CashoutScreen.
                Pressable(
                  onTap: () async {
                    await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(builder: (_) => const CashoutScreen()));
                  },
                  child: SurfaceCard(
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
                          child: Icon(Icons.diamond_outlined, size: 22, color: AppColors.primaryText),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Cash out', style: ts(14.5, FontWeight.w900, AppColors.textPrimary)),
                              Text('You have ${s.diamonds} diamonds — convert them to PKR', style: ts(11.5, FontWeight.w600, AppColors.textSecondary, height: 1.35)),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                // Batch 8 (H-27): Recharge and Cash-out history
                // are SEPARATE pages now — the inline list is gone.
                SectionHeader(title: tr('wallet.history')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  child: SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _historyRow(
                          Icons.arrow_downward_rounded,
                          'Recharge history',
                          'Coins you bought',
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const TxnHistoryScreen(filter: TxnHistoryFilter.recharge)),
                          ),
                        ),
                        const Divider(height: 1),
                        _historyRow(
                          Icons.arrow_upward_rounded,
                          'Cash-out history',
                          'Diamonds you cashed out',
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const TxnHistoryScreen(filter: TxnHistoryFilter.cashout)),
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

  Widget _historyRow(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 19, color: AppColors.primaryText),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                  Text(subtitle, style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
