import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/localization.dart';
import '../data/app_config.dart';
import '../widgets/app_logo.dart';
import '../widgets/common.dart';
import '../widgets/remote_media.dart';
import '../widgets/room_card.dart';
import 'market_screen.dart';
import 'posts_feed_screen.dart';
import 'premium_screen.dart';
import 'rankings_screen.dart';
import 'shop_screen.dart';

/// Home feed. All content comes from ApiService.getLiveRooms:
///  • loading → shimmer skeleton grid
///  • error   → honest error state with Retry
///  • empty   → professional empty state (no sample content)
///  • data    → staggered live-room grid
class HomeScreen extends StatefulWidget {
  final void Function(LiveRoom) onOpenRoom;
  final void Function(Host) onOpenHost;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenNotifications;
  /// Opens Discover filtered to [category] (Audio, PK, Music,
  /// Chat or Popular). Quick links resolve through [QuickLinks]
  /// so Audio/PK open their own feed, not the generic one.
  final void Function(String category) onGoDiscoverCategory;
  const HomeScreen({super.key, required this.onOpenRoom, required this.onOpenHost, required this.onOpenSearch, required this.onOpenNotifications, required this.onGoDiscoverCategory});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _category = 'Popular';
  List<LiveRoom> _rooms = [];
  bool _loading = true;
  bool _failed = false;
  // Batch 5: the Home popup shows once per session, not on every
  // visit — the bell keeps the full list.
  // Batch 6 fix (V2-I1): the flag was per-State, so every time the
  // Home tab was rebuilt the popup came back AGAIN AND AGAIN.
  // Static = one flag for the whole session, and the notification
  // it shows is marked read, so it can never reappear.
  static bool _popupShownThisSession = false;
  // Batch 8 (H-02): the banner carousel — auto-slides every 5 s.
  final _bannerController = PageController();
  Timer? _bannerTimer;
  int _bannerPage = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _startBannerTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowPopup());
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  void _startBannerTimer() {
    _bannerTimer?.cancel();
    _bannerTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final count = AppConfig.homeBanners.length;
      if (count < 2 || !_bannerController.hasClients || !mounted) return;
      final next = (_bannerPage + 1) % count;
      _bannerController.animateToPage(next, duration: AppMotion.med, curve: AppMotion.enter);
    });
  }

  /// Home popup notifications (Batch 5 — Boss): when Home opens
  /// with unread notifications, the latest one pops up here AND
  /// stays in the in-app list (the bell).
  void _maybeShowPopup() {
    if (_popupShownThisSession || !mounted) return;
    final unread = NotificationService.instance.local.where((n) => n.unread).toList();
    if (unread.isEmpty) return;
    _popupShownThisSession = true;
    final n = unread.first;
    // The user has now seen it — mark it read so the bell badge
    // drops and the popup can never return for this notification.
    NotificationService.instance.markRead(n);
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: n.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
              child: Icon(n.icon, size: 20, color: n.color),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(n.title, style: ts(15.5, FontWeight.w900, AppColors.textPrimary), maxLines: 2, overflow: TextOverflow.ellipsis)),
          ],
        ),
        content: Text(n.body, style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Dismiss', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(
            onPressed: () {
              Navigator.of(dctx).pop();
              widget.onOpenNotifications();
            },
            child: Text('View', style: ts(13.5, FontWeight.w800, AppColors.primaryText)),
          ),
        ],
      ),
    );
  }

  /// Opens a Home banner's target page (Batch 6).
  void _openBannerTarget(String target) {
    switch (target) {
      case 'premium':
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
      case 'notifications':
        widget.onOpenNotifications();
      case 'posts':
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PostsFeedScreen()));
      case 'discover':
        widget.onGoDiscoverCategory('Popular');
      case 'shop':
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ShopScreen()));
      case 'market':
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MarketScreen()));
      default:
        break;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final r = await ApiService.getLiveRooms(_category);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.isSuccess) {
        _rooms = r.data ?? [];
      } else {
        _failed = true;
        _rooms = [];
      }
    });
  }

  void _selectCategory(String c) {
    if (c == _category) return;
    setState(() => _category = c);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ---- Top bar ----
          FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
              child: Row(
                children: [
                  const AppLogo(width: 40, height: 40, borderRadius: 12),
                  const SizedBox(width: 10),
                  AnimatedBuilder(
                    animation: state,
                    builder: (context, _) => const UserAvatar(size: 42),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('home.greeting'), style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                        Text(state.userName, style: ts(16, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  _iconButton(Icons.search_rounded, widget.onOpenSearch),
                  const SizedBox(width: 9),
                  // Batch 8 (H-01): Rankings lives on Home now —
                  // it moved out of the Profile top row (H-33).
                  _iconButton(Icons.emoji_events_outlined, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RankingsScreen()))),
                  const SizedBox(width: 9),
                  // Batch 5: unread-count badge on the bell.
                  AnimatedBuilder(
                    animation: NotificationService.instance,
                    builder: (context, _) {
                      final unread = NotificationService.instance.unreadCount;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          _iconButton(Icons.notifications_none_rounded, widget.onOpenNotifications),
                          if (unread > 0)
                            Positioned(
                              top: -3,
                              right: -3,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.rose, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.bg, width: 1.5)),
                                child: Text('$unread', style: ts(10, FontWeight.w900, Colors.white)),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          // ---- Category pills ----
          FadeSlideIn(
            index: 1,
            child: SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 2),
                itemCount: AppData.categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final c = AppData.categories[i];
                  final active = c == _category;
                  return Pressable(
                    onTap: () => _selectCategory(c),
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: active ? AppColors.primaryGradient : null,
                        color: active ? null : AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: active ? null : Border.all(color: AppColors.border),
                      ),
                      child: Text(c, style: ts(13, FontWeight.w800, active ? Colors.white : AppColors.textSecondary)),
                    ),
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // ---- Admin banners (Batch 6 — V1-F4 / V2-F1 /
                  // V3-F1): the Premium Club card is GONE. The admin
                  // sets banners via /config `home_banners`; tapping
                  // one opens its page. No banners set = no strip.
                  // Batch 8 (H-02): a sliding carousel — it
                  // auto-slides every 5 seconds, with dots.
                  if (AppConfig.homeBanners.isNotEmpty)
                    SliverToBoxAdapter(
                      child: FadeSlideIn(
                        index: 2,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                          child: Column(
                            children: [
                              SizedBox(
                                height: 84,
                                child: PageView.builder(
                                  controller: _bannerController,
                                  itemCount: AppConfig.homeBanners.length,
                                  onPageChanged: (i) => setState(() => _bannerPage = i),
                                  itemBuilder: (context, i) {
                                    final b = AppConfig.homeBanners[i];
                                    return Pressable(
                                      onTap: () => _openBannerTarget(b.target),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                        decoration: BoxDecoration(gradient: AppColors.premiumGradient, borderRadius: BorderRadius.circular(20), boxShadow: AppShadows.card),
                                        clipBehavior: Clip.antiAlias,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            if (b.imageUrl.isNotEmpty) RemoteMedia(url: b.imageUrl, size: 84, borderRadius: 20),
                                            Row(
                                              children: [
                                                Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(13)),
                                                  child: Icon(Icons.campaign_outlined, size: 22, color: AppColors.premiumInk),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Text(b.title, style: ts(14.5, FontWeight.w900, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                                                      if (b.subtitle.isNotEmpty) Text(b.subtitle, style: ts(11.5, FontWeight.w500, AppColors.onMediaMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                                    ],
                                                  ),
                                                ),
                                                if (b.target.isNotEmpty) const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: AppColors.goldSoft),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              // Dots — only when there is more than
                              // one banner to slide between.
                              if (AppConfig.homeBanners.length > 1) ...[
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(
                                    AppConfig.homeBanners.length,
                                    (i) => Container(
                                      width: 7,
                                      height: 7,
                                      margin: const EdgeInsets.symmetric(horizontal: 3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: i == _bannerPage ? AppColors.primary : AppColors.border,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  // (Video issue #6: the Audio / PK Battle / Rewards /
                  // Wallet shortcut row was removed — it must not
                  // show at all. Its destinations are fixed in
                  // services/quick_links.dart: Audio and PK open
                  // Discover filtered to their own category, Rewards
                  // and Wallet open their own screens.)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                      child: SectionHeader(title: _category == 'Popular' ? 'Live now' : '$_category live'),
                    ),
                  ),
                  // ---- Feed states ----
                  if (_loading)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 140),
                      sliver: SliverGrid(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
                        delegate: SliverChildBuilderDelegate((_, i) => const SkeletonCard(), childCount: 4),
                      ),
                    )
                  else if (_failed)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 26, bottom: 110),
                        child: EmptyStateView(
                          icon: Icons.wifi_off_rounded,
                          title: 'Could not load the feed',
                          subtitle: 'Something went wrong while loading live rooms. Please try again.',
                          actionLabel: 'Retry',
                          onAction: _load,
                        ),
                      ),
                    )
                  else if (_rooms.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 26, bottom: 140),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Batch 6 (V2-F2 / V3-F2): the empty
                            // state shows ONLY when nobody is live,
                            // so this IS the "Explore Posts" moment
                            // — it opens the full posts feed. Browse
                            // Categories and "Want to go live" are
                            // removed (Boss asked for both to go).
                            EmptyStateView(
                              icon: Icons.live_tv_outlined,
                              title: 'No one is live yet',
                              subtitle: _category == 'Following'
                                  ? 'Hosts you follow will appear here the moment they go live.'
                                  : 'When hosts start streaming, their shows will appear here.',
                              actionLabel: 'Explore Posts',
                              onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PostsFeedScreen())),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 2, 18, 140),
                      sliver: SliverGrid(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => CardEntrance(index: i, child: LiveRoomCard(room: _rooms[i], onTap: () => widget.onOpenRoom(_rooms[i]))),
                          childCount: _rooms.length,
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
  }

  // Batch 8 (H-01): top icons are smaller now (36, was 42) —
  // the bar was crowded with the Rankings button added.
  Widget _iconButton(IconData icon, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
        child: Icon(icon, size: 18, color: AppColors.textPrimary),
      ),
    );
  }

}
