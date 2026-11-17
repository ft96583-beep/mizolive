import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Coin Market (Batch 3 — VidLive): users sell coins to each
/// other. Listings show the seller, an Officially/New badge, the
/// coins + price + payment method. DEMO seeds are labelled; a
/// listing the user posts shows with no DEMO label.
/// Anti-cheating, frontend side: the "trade at your own risk"
/// warning on top, the Officially badge only for verified sellers,
/// and Report on every listing. Real trading and seller chat need
/// the backend — the buttons say so honestly instead of faking it.
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  final _coins = TextEditingController();
  final _price = TextEditingController();
  String _method = 'Easypaisa';
  static const _methods = ['Easypaisa', 'JazzCash', 'Bank Transfer'];

  @override
  void dispose() {
    _coins.dispose();
    _price.dispose();
    super.dispose();
  }

  void _post() {
    final coins = int.tryParse(_coins.text.trim());
    final price = int.tryParse(_price.text.trim());
    if (coins == null || coins <= 0) {
      showAppSnack(context, 'Please enter the coins you want to sell.');
      return;
    }
    if (price == null || price <= 0) {
      showAppSnack(context, 'Please enter your asking price.');
      return;
    }
    AppState.instance.addMarketListing(coins: coins, priceRs: price, paymentMethod: _method);
    _coins.clear();
    _price.clear();
    showAppSnack(context, 'Listing posted — buyers will see it here.');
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
                            'Trade at your own risk — Pak Live does not hold payments. Check the seller, confirm the payment method first, and never pay outside the agreed method. Report suspicious listings.',
                            style: ts(12, FontWeight.w700, AppColors.goldText, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 1, child: SectionHeader(title: 'Sell your coins')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 2,
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _coins,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(labelText: 'Coins', hintText: 'e.g. 1000', prefixIcon: Icon(Icons.monetization_on_outlined, size: 20)),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: TextField(
                                controller: _price,
                                keyboardType: TextInputType.number,
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(labelText: 'Price', hintText: 'e.g. 550', prefixIcon: Icon(Icons.payments_outlined, size: 20)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: _method,
                          decoration: const InputDecoration(labelText: 'Payment method', prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 20)),
                          items: [for (final m in _methods) DropdownMenuItem(value: m, child: Text(m))],
                          onChanged: (v) {
                            if (v != null) setState(() => _method = v);
                          },
                        ),
                        const SizedBox(height: 13),
                        GradientButton(label: 'Post listing', icon: Icons.add_rounded, onTap: _post),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 3, child: SectionHeader(title: 'Coin listings')),
                const SizedBox(height: 10),
                for (var i = 0; i < s.marketListings.length; i++) ...[
                  FadeSlideIn(
                    index: 3,
                    child: Container(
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
                                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(s.marketListings[i].sellerHandle.hashCode.abs()), begin: Alignment.topLeft, end: Alignment.bottomRight)),
                                alignment: Alignment.center,
                                child: Text(s.marketListings[i].sellerName.isNotEmpty ? s.marketListings[i].sellerName.characters.first.toUpperCase() : 'P', style: ts(17, FontWeight.w900, Colors.white)),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(child: Text(s.marketListings[i].sellerName, style: ts(14, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                        if (s.marketListings[i].badge.isNotEmpty) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(color: s.marketListings[i].badge == 'Officially' ? AppColors.goldTint : AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(7)),
                                            child: Text(s.marketListings[i].badge, style: ts(9, FontWeight.w900, s.marketListings[i].badge == 'Officially' ? AppColors.goldText : AppColors.textMuted, spacing: 0.5)),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(s.marketListings[i].sellerHandle, style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                              if (s.marketListings[i].isDemo)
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
                              Text('${s.marketListings[i].coins} coins', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                              const Spacer(),
                              Text(AppConfig.money(s.marketListings[i].priceRs), style: ts(15, FontWeight.w900, AppColors.primaryText)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text('Payment: ${s.marketListings[i].paymentMethod}', style: ts(12, FontWeight.w600, AppColors.textSecondary)),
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
                                onTap: s.reportedListingIds.contains(s.marketListings[i].id)
                                    ? null
                                    : () {
                                        AppState.instance.reportListing(s.marketListings[i].id);
                                        showAppSnack(context, 'Listing reported — the admin will review it.');
                                      },
                                child: Container(
                                  height: 42,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
                                  alignment: Alignment.center,
                                  child: Text(s.reportedListingIds.contains(s.marketListings[i].id) ? 'Reported' : 'Report', style: ts(13, FontWeight.w800, AppColors.textSecondary)),
                                ),
                              ),
                            ],
                          ),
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
}
