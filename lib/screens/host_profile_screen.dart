import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/share_sheet.dart';
import '../widgets/room_card.dart';

/// Public host profile: cover band, identity, real follower count
/// (from the host record), level tracks, live rooms of this host
/// from the catalogue cache, and honest empty states for fan data
/// and past lives (backend-fed sections).
class HostProfileScreen extends StatelessWidget {
  final Host host;
  final void Function(LiveRoom) onOpenRoom;
  final void Function(Host) onMessage;
  const HostProfileScreen({super.key, required this.host, required this.onOpenRoom, required this.onMessage});

  /// Report / block this user (Play Store UGC requirement).
  void _reportOrBlock(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Report user'),
              onTap: () async {
                Navigator.of(sctx).pop();
                final r = await ApiService.reportUser('${host.id}', 'inappropriate');
                if (!context.mounted) return;
                showAppSnack(context, r.isSuccess ? 'Thanks. We will review this report.' : (r.isUnavailable ? 'Reporting is not available yet.' : r.message));
              },
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text('Block user'),
              onTap: () async {
                Navigator.of(sctx).pop();
                final r = await ApiService.blockUser('${host.id}');
                if (!context.mounted) return;
                showAppSnack(context, r.isSuccess ? 'User blocked.' : (r.isUnavailable ? 'Blocking is not available yet.' : r.message));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final colors = AppColors.paletteFor(host.seed);
    final hostRooms = AppData.rooms.where((r) => r.host.id == host.id).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final following = state.isFollowingHost(host.id);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 168,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              IconButton(icon: Icon(Icons.arrow_back_rounded, color: Colors.white), onPressed: () => Navigator.of(context).pop()),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.flag_outlined, color: Colors.white),
                                onPressed: () => _reportOrBlock(context),
                              ),
                              IconButton(
                                icon: const Icon(Icons.share_outlined, color: Colors.white),
                                onPressed: () => ShareSheet.show(context, title: 'Share ${host.name}\'s profile', link: AppConfig.profileLink(host.id)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: -38,
                      child: Center(child: AvatarCircle(host: host, size: 86, ring: true)),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 50, 20, 0),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(child: Text(host.name, style: ts(20, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          if (host.verified) ...[const SizedBox(width: 6), const VerifiedTick(size: 19)],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text('${host.username} • ${host.country}', style: ts(12.5, FontWeight.w600, AppColors.textMuted)),
                      if (host.tagline.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(host.tagline, textAlign: TextAlign.center, style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          LevelChip(level: host.level, fontSize: 11),
                          const SizedBox(width: 8),
                          WealthChip(level: (host.level / 2).ceil(), fontSize: 11),
                          const SizedBox(width: 8),
                          CharmChip(level: host.level, fontSize: 11),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: _stat(AppData.formatCount(host.followers + (following ? 1 : 0)), 'Followers')),
                          _divider(),
                          Expanded(child: _stat('${host.level}', 'Host level')),
                          _divider(),
                          Expanded(child: _stat(hostRooms.length.toString(), 'Live now')),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: GradientButton(
                              label: following ? 'Following' : 'Follow',
                              icon: following ? Icons.check : Icons.add,
                              gradient: following ? AppColors.greenGradient : AppColors.primaryGradient,
                              onTap: () async {
                                state.toggleFollow(host.id);
                                await ApiService.toggleFollow(host.id, state.isFollowingHost(host.id));
                              },
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Pressable(
                              onTap: () => onMessage(host),
                              child: Container(
                                height: 50,
                                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(25), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.chat_bubble_outline, size: 19, color: AppColors.primary),
                                    const SizedBox(width: 8),
                                    Text('Message', style: ts(15, FontWeight.w800, AppColors.primaryText)),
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
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18, 24, 18, 10),
                  child: const SectionHeader(title: 'Live now'),
                ),
              ),
              if (hostRooms.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: EmptyStateView(icon: Icons.live_tv_outlined, title: 'Not live right now', subtitle: 'Follow this host and you will be alerted the moment they go live.', iconSize: 54),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => CardEntrance(index: i, child: LiveRoomCard(room: hostRooms[i], onTap: () => onOpenRoom(hostRooms[i]))),
                      childCount: hostRooms.length,
                    ),
                  ),
                ),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18, 24, 18, 10),
                  child: SectionHeader(title: 'Top fans'),
                ),
              ),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: EmptyStateView(icon: Icons.emoji_events_outlined, title: 'No fan data yet', subtitle: 'Top supporters will be celebrated here once gifting is live.', iconSize: 54),
                ),
              ),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(18, 16, 18, 10),
                  child: SectionHeader(title: 'Past lives'),
                ),
              ),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 40),
                  child: EmptyStateView(icon: Icons.history_rounded, title: 'No past lives yet', subtitle: 'Completed shows from this host will be listed here.', iconSize: 54),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Column(
      children: [
        Text(value, style: ts(17, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(label, style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }

  Widget _divider() {
    return Container(width: 1, height: 30, margin: const EdgeInsets.symmetric(horizontal: 6), color: AppColors.border);
  }
}
