import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../data/vidlive.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Coin Market (Batch 4B — Boss, market rework).
///
/// Sellers only — users do NOT post listings. The sellers are the
/// admin's Official sellers (GET /config -> `market_sellers`) plus
/// approved user-sellers; DEMO seeds stand in until the backend
/// serves real ones. A user may apply to become a Coin Seller
/// from Level 10 (Boss: minimum level ten); the application stays
/// pending until the admin approves. Badges: Official / New / Old.
/// Chat with a seller and real trading need the backend — the
/// buttons say so honestly instead of faking it. "My trades" is
/// the history; it is empty until a real trade is recorded.
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  /// Recent Transactions sheet (Batch 7, F-30): the wallet
  /// ledger from GET /wallet/transactions — empty state until
  /// the backend feeds it.
  Future<void> _showRecentTransactions() async {
    final r = await ApiService.getTransactions();
    if (!mounted) return;
    final txns = r.isSuccess ? (r.data ?? <Txn>[]) : <Txn>[];
    final failed = !r.isSuccess;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              Text('Recent Transactions', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 12),
              if (failed)
                Text('Could not load transactions right now — please try again later.', style: ts(12.5, FontWeight.w600, AppColors.textSecondary, height: 1.4))
              else if (txns.isEmpty)
                Text('No transactions yet — your coin and diamond history will show here.', style: ts(12.5, FontWeight.w600, AppColors.textSecondary, height: 1.4))
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: txns.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final t = txns[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(color: t.isDiamond ? const Color(0xFFE0F2FE) : AppColors.goldTint, borderRadius: BorderRadius.circular(11)),
                              child: Icon(t.isDiamond ? Icons.diamond : Icons.monetization_on_outlined, size: 19, color: t.isDiamond ? AppColors.sky : AppColors.goldText),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.title, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text('${t.subtitle} • ${t.when}', style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            Text('${t.isCredit ? '+' : '−'}${t.amount}', style: ts(13.5, FontWeight.w900, t.isCredit ? const Color(0xFF16A34A) : AppColors.textPrimary)),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _badgeFilter = 'All';
  static const _filters = ['All', 'Official', 'New', 'Old'];

  void _applySeller() {
    AppState.instance.applyForSeller();
    showAppSnack(context, 'Application sent — the admin will review it.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Market', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          // Admin sellers replace the DEMO seeds when the server
          // sent any; otherwise the seeds show (labelled DEMO).
          final all = AppConfig.marketSellers.isNotEmpty ? AppConfig.marketSellers : s.marketListings;
          final shown = _badgeFilter == 'All' ? all : all.where((m) => m.badge == _badgeFilter).toList();
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Anti-cheating warning ----
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(15, 13, 15, 12),
                    decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.gold.withValues(alpha: 0.4))),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.warning_amber_rounded, size: 21, color: AppColors.goldText),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Trade at your own risk — Mizo Live does not hold payments. Check the seller, confirm the payment method first, and never pay outside the agreed method. Report suspicious listings.',
                            style: ts(12, FontWeight.w700, AppColors.goldText, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Batch 7 (F-30 — Hamza video): Recent Transactions
                // — the wallet ledger, right at the top.
                FadeSlideIn(
                  index: 1,
                  child: Pressable(
                    onTap: _showRecentTransactions,
                    child: SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      child: Row(
                        children: [
                          Container(width: 38, height: 38, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)), child: Icon(Icons.receipt_long_outlined, size: 19, color: AppColors.primaryText)),
                          const SizedBox(width: 12),
                          Expanded(child: Text('Recent Transactions', style: ts(14, FontWeight.w800, AppColors.textPrimary))),
                          Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // ---- Become a Coin Seller ----
                const FadeSlideIn(index: 1, child: SectionHeader(title: 'Become a Coin Seller')),
                const SizedBox(height: 10),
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
                              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
                              child: Icon(Icons.store_rounded, size: 22, color: AppColors.primaryText),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Sell coins to other users. Sellers are checked by the admin — buyers see your badge.',
                                style: ts(12.5, FontWeight.w600, AppColors.textSecondary, height: 1.4),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 13),
                        if (s.sellerApplicationStatus == 'approved')
                          Text('You are an approved Coin Seller — your offers will appear here once the backend connects.', style: ts(13, FontWeight.w700, AppColors.pakGreen, height: 1.4))
                        else if (s.sellerApplicationStatus == 'pending')
                          Text('Application sent — the admin will review it. You will be notified once approved.', style: ts(13, FontWeight.w700, AppColors.textSecondary, height: 1.4))
                        else if (s.canApplyForSeller)
                          GradientButton(label: 'Apply to sell coins', icon: Icons.store_rounded, onTap: _applySeller)
                        else
                          Text('Coin sellers need Level 10 — you are Level ${s.userLevel}. Keep hosting and gifting to level up.', style: ts(13, FontWeight.w700, AppColors.textSecondary, height: 1.4)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // ---- Badge filters ----
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _filters.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final f = _filters[i];
                      final active = _badgeFilter == f;
                      return Pressable(
                        onTap: () => setState(() => _badgeFilter = f),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                          decoration: BoxDecoration(
                            color: active ? AppColors.primary : AppColors.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: active ? AppColors.primary : AppColors.border),
                          ),
                          alignment: Alignment.center,
                          child: Text(f, style: ts(12.5, FontWeight.w800, active ? Colors.white : AppColors.textSecondary)),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                const FadeSlideIn(index: 3, child: SectionHeader(title: 'Coin sellers')),
                const SizedBox(height: 10),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('No sellers in this filter yet.', style: ts(13, FontWeight.w600, AppColors.textMuted)),
                  ),
                for (var i = 0; i < shown.length; i++) ...[
                  FadeSlideIn(
                    index: 3,
                    child: _sellerCard(context, s, shown[i]),
                  ),
                ],
                const SizedBox(height: 18),
                // ---- My trades (history) ----
                const FadeSlideIn(index: 4, child: SectionHeader(title: 'My trades')),
                const SizedBox(height: 10),
                if (s.tradeHistory.isEmpty)
                  FadeSlideIn(
                    index: 4,
                    child: SurfaceCard(
                      child: Text('No trades yet — your completed coin trades will show here.', style: ts(13, FontWeight.w600, AppColors.textMuted, height: 1.4)),
                    ),
                  )
                else
                  for (final t in s.tradeHistory) ...[
                    FadeSlideIn(
                      index: 4,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                        child: Row(
                          children: [
                            Icon(Icons.receipt_long_rounded, size: 20, color: AppColors.primaryText),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${t.coins} coins from ${t.sellerName}', style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text('Completed trade', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                                ],
                              ),
                            ),
                            Text(AppConfig.money(t.priceRs), style: ts(13.5, FontWeight.w900, AppColors.primaryText)),
                          ],
                        ),
                      ),
                    ),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sellerCard(BuildContext context, AppState s, MarketListing m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(m.sellerHandle.hashCode.abs()), begin: Alignment.topLeft, end: Alignment.bottomRight)),
                alignment: Alignment.center,
                child: Text(m.sellerName.isNotEmpty ? m.sellerName.characters.first.toUpperCase() : 'P', style: ts(17, FontWeight.w900, Colors.white)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(m.sellerName, style: ts(14, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        if (m.badge.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: m.badge == 'Official' ? AppColors.goldTint : AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(7)),
                            child: Text(m.badge, style: ts(9, FontWeight.w900, m.badge == 'Official' ? AppColors.goldText : AppColors.textMuted, spacing: 0.5)),
                          ),
                        ],
                      ],
                    ),
                    Text(m.sellerHandle, style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (m.isDemo)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(7)),
                  child: Text('DEMO', style: ts(9, FontWeight.w900, AppColors.textMuted, spacing: 0.6)),
                ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Icon(Icons.monetization_on_outlined, size: 18, color: AppColors.goldText),
              const SizedBox(width: 5),
              Text('${m.coins} coins', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
              const Spacer(),
              Text(AppConfig.money(m.priceRs), style: ts(15, FontWeight.w900, AppColors.primaryText)),
            ],
          ),
          const SizedBox(height: 5),
          Text('Payment: ${m.paymentMethod}', style: ts(12, FontWeight.w600, AppColors.textSecondary)),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: () => showAppSnack(context, 'Chat with the seller opens when the backend connects — this is a preview listing.'),
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                    alignment: Alignment.center,
                    child: Text('Chat with seller', style: ts(13, FontWeight.w800, AppColors.primaryText)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Pressable(
                onTap: () => _showReportSheet(context, s, m),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
                  alignment: Alignment.center,
                  child: Text(s.reportedListingIds.contains(m.id) ? 'Reported' : 'Report', style: ts(13, FontWeight.w800, AppColors.textSecondary)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Report with a reason (Batch 5 — Boss: tapping Report must
  /// ASK first — 5 reasons + Other with free text — then the
  /// report goes to the admin). Tapping an already-reported
  /// listing shows the reason that was sent.
  void _showReportSheet(BuildContext context, AppState s, MarketListing m) {
    if (s.reportedListingIds.contains(m.id)) {
      final reason = s.reportedListingReasons[m.id] ?? 'No reason given';
      showAppSnack(context, 'You reported this listing: $reason');
      return;
    }
    const reasons = [
      'Scam or fraud',
      'Fewer coins than promised',
      'Abusive language',
      'Fake listing',
      'Payment problem',
    ];
    String selected = reasons.first;
    final otherCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Report this listing', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 4),
              Text('Why are you reporting ${m.sellerName}? The admin reviews every report.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
              const SizedBox(height: 14),
              for (final r in reasons)
                Pressable(
                  onTap: () => setSheetState(() => selected = r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Icon(selected == r ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 21, color: selected == r ? AppColors.primary : AppColors.textMuted),
                        const SizedBox(width: 10),
                        Expanded(child: Text(r, style: ts(13.5, FontWeight.w700, AppColors.textPrimary))),
                      ],
                    ),
                  ),
                ),
              Pressable(
                onTap: () => setSheetState(() => selected = 'Other'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Icon(selected == 'Other' ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 21, color: selected == 'Other' ? AppColors.primary : AppColors.textMuted),
                      const SizedBox(width: 10),
                      Expanded(child: Text('Other — write your own reason', style: ts(13.5, FontWeight.w700, AppColors.textPrimary))),
                    ],
                  ),
                ),
              ),
              if (selected == 'Other') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: otherCtrl,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Your reason', hintText: 'e.g. isne scam kiya hai, coins kam diye hain…'),
                ),
              ],
              const SizedBox(height: 16),
              GradientButton(
                label: 'Send report to admin',
                icon: Icons.flag_outlined,
                onTap: () async {
                  final reason = selected == 'Other' ? otherCtrl.text.trim() : selected;
                  if (reason.isEmpty) {
                    showAppSnack(ctx, 'Please write the reason first.');
                    return;
                  }
                  AppState.instance.reportListing(m.id, reason: reason);
                  if (ApiConfig.isConfigured) {
                    await ApiService.reportMarketListing(listingId: m.id, reason: reason);
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (context.mounted) showAppSnack(context, 'Report sent to the admin.');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
