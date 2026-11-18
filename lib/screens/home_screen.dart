import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../services/quick_links.dart';
import '../widgets/app_logo.dart';
import '../widgets/common.dart';
import '../widgets/room_card.dart';
import 'premium_screen.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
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
                  _iconButton(Icons.notifications_none_rounded, widget.onOpenNotifications),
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
                  // ---- Premium strip ----
                  SliverToBoxAdapter(
                    child: FadeSlideIn(
                      index: 2,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                        child: Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen())),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                            decoration: BoxDecoration(gradient: AppColors.premiumGradient, borderRadius: BorderRadius.circular(20), boxShadow: AppShadows.card),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(13)),
                                  child: Icon(Icons.workspace_premium, size: 22, color: AppColors.premiumInk),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(state.isPremium ? 'Premium • ${state.premiumPlanName}' : tr('home.premiumClub'), style: ts(14.5, FontWeight.w900, Colors.white)),
                                      Text(state.isPremium ? 'Your premium perks are active' : 'Golden frames, priority entry & more', style: ts(11.5, FontWeight.w500, AppColors.onMediaMuted)),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: AppColors.goldSoft),
                              ],
                            ),
                          ),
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
                            EmptyStateView(
                              icon: Icons.live_tv_outlined,
                              title: 'No one is live yet',
                              subtitle: _category == 'Following'
                                  ? 'Hosts you follow will appear here the moment they go live.'
                                  : 'When hosts start streaming, their shows will appear here. Why not be the first to go live?',
                              actionLabel: 'Explore categories',
                              onAction: () => widget.onGoDiscoverCategory(QuickLinks.discoverCategoryFor(_category)),
                            ),
                            // Batch 4 (video): the empty Home looked
                            // dead — categories to browse and a
                            // go-live hint fill the space below.
                            // No fake live rooms are shown.
                            const SizedBox(height: 22),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 18),
                              child: SectionHeader(title: 'Browse categories'),
                            ),
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final c in AppData.categories.where((c) => c != _category))
                                    Pressable(
                                      onTap: () => widget.onGoDiscoverCategory(QuickLinks.discoverCategoryFor(c)),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border)),
                                        child: Text(c, style: ts(12.5, FontWeight.w800, AppColors.textSecondary)),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              child: SurfaceCard(
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(13)),
                                      child: const Icon(Icons.videocam_rounded, size: 22, color: Colors.white),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Want to go live?', style: ts(14, FontWeight.w900, AppColors.textPrimary)),
                                          const SizedBox(height: 2),
                                          Text('Tap the green camera button below to start your own show.', style: ts(12, FontWeight.w500, AppColors.textSecondary, height: 1.35)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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

  Widget _iconButton(IconData icon, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
        child: Icon(icon, size: 21, color: AppColors.textPrimary),
      ),
    );
  }

}
