import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// VidLive Shop (Batch 3): frames, entry banners, chat bubbles
/// and pets, bought with coins. The catalogue is admin-managed
/// (AppConfig.shopItems); prices are coins, never rupees. Buying
/// really deducts the balance — insufficient coins means no
/// purchase. Frames can be equipped and show as a ring on the
/// profile avatar.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);

  static const _kinds = ['frame', 'banner', 'bubble', 'pet'];
  static const _labels = ['Frames', 'Banners', 'Bubbles', 'Pets'];

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  IconData _iconForKind(String kind) {
    return switch (kind) {
      'frame' => Icons.filter_frames_outlined,
      'banner' => Icons.flag_outlined,
      'bubble' => Icons.chat_bubble_outline,
      'pet' => Icons.pets,
      _ => Icons.card_giftcard,
    };
  }

  void _buy(ShopItem item) {
    final ok = AppState.instance.buyShopItem(item);
    if (!mounted) return;
    if (ok) {
      showAppSnack(context, 'You own ${item.name} now.');
    } else {
      showAppSnack(context, 'Not enough coins — recharge first.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Shop', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: AppColors.primaryText,
          unselectedLabelColor: AppColors.textMuted,
          indicatorColor: AppColors.primary,
          tabs: [for (final l in _labels) Tab(text: l)],
        ),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
                child: SurfaceCard(
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(12)),
                        child: Icon(Icons.monetization_on_outlined, size: 22, color: AppColors.goldText),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Your coins', style: ts(11.5, FontWeight.w700, AppColors.textMuted)),
                            Text('${s.coins}', style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                          ],
                        ),
                      ),
                      Text('Prices are set by the admin', style: ts(11, FontWeight.w600, AppColors.textMuted)),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    for (var k = 0; k < _kinds.length; k++) _kindList(_kinds[k]),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _kindList(String kind) {
    final s = AppState.instance;
    final items = AppConfig.shopItems.where((it) => it.kind == kind).toList();
    if (items.isEmpty) {
      return Center(child: Text('Nothing here yet.', style: ts(13, FontWeight.w600, AppColors.textMuted)));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        final owned = s.ownedShopItemIds.contains(item.id);
        final equipped = s.equippedFrameId == item.id;
        return FadeSlideIn(
          index: i,
          child: Container(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Batch 4 (video): bubbles show a real preview
                    // of the bubble itself, not a generic icon.
                    if (item.kind == 'bubble')
                      Container(
                        width: 72,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        decoration: BoxDecoration(gradient: LinearGradient(colors: item.gradientColors, begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(14)),
                        child: Text('Hey, let’s chat!', style: ts(11, FontWeight.w800, Colors.white, height: 1.25), maxLines: 2, overflow: TextOverflow.ellipsis),
                      )
                    else
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(gradient: LinearGradient(colors: item.gradientColors, begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(14)),
                        child: Icon(_iconForKind(item.kind), size: 24, color: Colors.white),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(child: Text(item.name, style: ts(14.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              if (item.isVip) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(7)),
                                  child: Text('VIP', style: ts(9, FontWeight.w900, AppColors.goldText, spacing: 0.6)),
                                ),
                              ],
                            ],
                          ),
                          Text('${item.durationText} • ${item.description}', style: ts(11.5, FontWeight.w600, AppColors.textMuted, height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
                if (item.voiceLine.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Text('“${item.voiceLine}”', style: ts(12, FontWeight.w600, AppColors.textSecondary, height: 1.35)),
                ],
                const SizedBox(height: 11),
                Row(
                  children: [
                    Icon(Icons.monetization_on_outlined, size: 17, color: AppColors.goldText),
                    const SizedBox(width: 5),
                    Text('${item.priceCoins} coins', style: ts(14, FontWeight.w900, AppColors.textPrimary)),
                    const Spacer(),
                    if (owned && item.kind == 'frame')
                      Pressable(
                        onTap: () {
                          AppState.instance.equipFrame(equipped ? null : item.id);
                          if (mounted) showAppSnack(context, equipped ? 'Frame removed.' : '${item.name} equipped — it shows on your profile photo.');
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(color: equipped ? AppColors.primary : AppColors.surfaceAlt, border: Border.all(color: equipped ? AppColors.primary : AppColors.border), borderRadius: BorderRadius.circular(999)),
                          child: Text(equipped ? 'Equipped' : 'Equip', style: ts(12.5, FontWeight.w800, equipped ? Colors.white : AppColors.textPrimary)),
                        ),
                      )
                    else if (owned)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(999)),
                        child: Text('Owned', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                      )
                    else
                      Pressable(
                        onTap: () => _buy(item),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(999)),
                          child: Text('Buy • ${item.priceCoins}', style: ts(12.5, FontWeight.w800, AppColors.premiumInk)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
