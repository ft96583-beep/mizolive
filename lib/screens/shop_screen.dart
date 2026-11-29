import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../data/chat_request.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'premium_screen.dart';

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
  late final TabController _tabs = TabController(length: 7, vsync: this);

  // Batch 7 (F-07 — Hamza video): Cars, Special cards and
  // Backgrounds join Frames, Banners, Bubbles and Pets.
  static const _kinds = ['frame', 'banner', 'bubble', 'pet', 'car', 'card', 'background'];
  static const _labels = ['Frames', 'Banners', 'Bubbles', 'Pets', 'Cars', 'Special Cards', 'Backgrounds'];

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
      'car' => Icons.directions_car_rounded,
      'card' => Icons.credit_card_rounded,
      'background' => Icons.wallpaper_rounded,
      _ => Icons.card_giftcard,
    };
  }

  Future<void> _buy(ShopItem item) async {
    // Server-first (2026-11-29): POST /shop/buy charges the
    // coins AND grants the item on the server; the app applies
    // only the server-confirmed balance. The local-only path
    // runs solely when the service is not connected at all.
    final r = await ApiService.buyShopItem(item.id);
    if (!mounted) return;
    if (r.isSuccess) {
      final coins = (r.data?['coins'] as num?)?.toInt();
      AppState.instance.applyServerShopPurchase(item, coins: coins);
      showAppSnack(context, 'You own ${item.name} now.');
      return;
    }
    if (r.isUnavailable) {
      final ok = AppState.instance.buyShopItem(item);
      if (!mounted) return;
      showAppSnack(context, ok ? 'You own ${item.name} now.' : 'Not enough coins — recharge first.');
      return;
    }
    showAppSnack(context, r.message);
  }

  /// Send to a friend (Batch 7, F-07): the friend-list picker
  /// opens, the sender pays the coins, and the friend gets the
  /// item. Server-first (2026-11-29): POST /shop/send grants
  /// the item to the friend on the server (friend_id = the
  /// friend's public id). Demo names have no server id, so they
  /// keep the old local path, labelled DEMO.
  void _sendItem(ShopItem item) {
    final s = AppState.instance;
    final friends = s.chatRequests.where((r) => r.status == ChatRequestStatus.accepted).toList();
    // Demo friends when no accepted chats exist yet.
    final demo = <String>['Ayesha Khan', 'Bilal Ahmed', 'Sara Malik'];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bctx) => Container(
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
              Text('Send ${item.name} to a friend', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 4),
              Text('${item.priceCoins} coins — you pay, they receive it.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary)),
              const SizedBox(height: 12),
              for (final name in friends.isNotEmpty ? friends.map((r) => r.peerName).toList() : demo)
                Pressable(
                  onTap: () async {
                    Navigator.of(bctx).pop();
                    final match = friends.where((r) => r.peerName == name).toList();
                    final friendId = match.isEmpty ? '' : match.first.peerId;
                    if (friendId.isEmpty) {
                      // Demo name — no server user behind it.
                      if (!AppState.instance.spendCoins(item.priceCoins)) {
                        if (mounted) showAppSnack(context, 'Not enough coins — recharge first.');
                        return;
                      }
                      NotificationService.instance.add(
                        title: 'Shop gift sent',
                        body: 'You sent ${item.name} to $name.',
                        icon: Icons.card_giftcard,
                        color: AppColors.goldText,
                      );
                      if (mounted) showAppSnack(context, '${item.name} sent to $name.');
                      return;
                    }
                    final r = await ApiService.sendShopItem(itemId: item.id, friendId: friendId);
                    if (!mounted) return;
                    if (!r.isSuccess) {
                      showAppSnack(context, r.message);
                      return;
                    }
                    NotificationService.instance.add(
                      title: 'Shop gift sent',
                      body: 'You sent ${item.name} to $name.',
                      icon: Icons.card_giftcard,
                      color: AppColors.goldText,
                    );
                    showAppSnack(context, '${item.name} sent to $name.');
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(name.hashCode.abs()))),
                          alignment: Alignment.center,
                          child: Text(name.isNotEmpty ? name.characters.first.toUpperCase() : 'P', style: ts(15, FontWeight.w900, Colors.white)),
                        ),
                        const SizedBox(width: 11),
                        Expanded(child: Text(name, style: ts(14, FontWeight.w800, AppColors.textPrimary))),
                        if (friends.isEmpty) Text('DEMO', style: ts(9, FontWeight.w900, AppColors.textMuted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Entry preview (Batch 7, F-07): see how the item looks when
  /// you enter a room — frame on the avatar, banner across the
  /// room, bubble in chat, car/card/background as the entry art.
  void _previewItem(ShopItem item) {
    final s = AppState.instance;
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(item.name, style: ts(16.5, FontWeight.w900, AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(gradient: LinearGradient(colors: item.gradientColors, begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  if (item.kind == 'frame')
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                      child: const UserAvatar(size: 56),
                    )
                  else
                    Icon(_iconForKind(item.kind), size: 44, color: Colors.white),
                  const SizedBox(height: 10),
                  Text(
                    item.kind == 'banner'
                        ? '${s.userName} enters the room'
                        : item.kind == 'car'
                            ? '${s.userName} drives in'
                            : item.kind == 'bubble'
                                ? 'Hey, let\'s chat!'
                                : item.name,
                    textAlign: TextAlign.center,
                    style: ts(14, FontWeight.w900, Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text('${item.durationText} • ${item.priceCoins} coins', textAlign: TextAlign.center, style: ts(12.5, FontWeight.w700, AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text(item.description, textAlign: TextAlign.center, style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Close', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(
            onPressed: () {
              Navigator.of(dctx).pop();
              _buy(item);
            },
            child: Text('Buy • ${item.priceCoins}', style: ts(13.5, FontWeight.w800, AppColors.primary)),
          ),
        ],
      ),
    );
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
                child: Pressable(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen())),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(20), boxShadow: AppShadows.card),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(13)),
                          child: const Icon(Icons.workspace_premium_rounded, size: 23, color: AppColors.premiumInk),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Premium Club', style: ts(14.5, FontWeight.w900, AppColors.premiumInk)),
                              Text('Golden frames, badges & priority support', style: ts(11, FontWeight.w500, Color(0xCC5A3800))),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.premiumInk),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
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
            // Batch 8 (P0-2 — Hamza video #6): the card is a Stack
            // now — Preview sits at the top corner, and the bottom
            // row holds only price + Send + Buy, so nothing can run
            // off the right edge any more.
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 86),
                      child: Row(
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
                    Flexible(
                      child: Text('${item.priceCoins}', style: ts(14, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 4),
                    Text('coins', style: ts(12, FontWeight.w600, AppColors.textMuted)),
                    const Spacer(),
                    // Batch 7 (F-07): every item can be sent to a
                    // friend, not just bought. Preview moved to the
                    // card's top corner (Batch 8, P0-2).
                    if (!owned)
                      Pressable(
                        onTap: () => _sendItem(item),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(999)),
                          child: Text('Send', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                        ),
                      ),
                    if (!owned) const SizedBox(width: 8),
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
            // Batch 8 (P0-2): Preview at the item card's top
            // corner, as Hamza asked — never in the bottom row.
            Positioned(
              top: 0,
              right: 0,
              child: Pressable(
                onTap: () => _previewItem(item),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.visibility_outlined, size: 14, color: AppColors.primaryText),
                      const SizedBox(width: 4),
                      Text('Preview', style: ts(11.5, FontWeight.w800, AppColors.primaryText)),
                    ],
                  ),
                ),
              ),
            ),
          ],
          ),
          ),
        );
      },
    );
  }
}
