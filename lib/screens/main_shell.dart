import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/localization.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/permissions_service.dart';
import '../widgets/common.dart';
import 'home_screen.dart';
import 'discover_screen.dart';
import 'go_live_screen.dart';
import 'messages_screen.dart';
import 'profile_screen.dart';
import 'live_room_screen.dart';
import 'audio_room_screen.dart';
import 'host_profile_screen.dart';
import 'chat_screen.dart';
import 'system_chat_screen.dart';
import 'search_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';

/// App shell: five destinations with a floating rounded nav bar
/// (white, soft shadow, active emerald pill) and a raised emerald
/// GO LIVE button in the centre — the app's new identity.
class MainShell extends StatefulWidget {
  final VoidCallback onLogout;
  const MainShell({super.key, required this.onLogout});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;

  /// Discover's active category. Quick links (Home empty state,
  /// Audio/PK destinations) set it before switching to the tab,
  /// so each destination opens its OWN filtered feed.
  String _discoverCategory = 'Popular';

  void _openDiscoverCategory(String category) {
    setState(() {
      _discoverCategory = category;
      _tab = 1;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // One-time welcome conversation for a just-registered account
      // (the register flow normally creates it; this is the net).
      final s = AppState.instance;
      if (s.isNewAccount && !s.hasWelcomeThread) s.createWelcomeThread();
      // First launch on this device: friendly gallery-permission
      // explainer (asked exactly once, never blocks the app).
      PermissionsService.maybeAskGalleryOnFirstLaunch(context);
    });
  }

  void _openRoom(LiveRoom room) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => room.isAudio ? AudioRoomScreen(room: room) : LiveRoomScreen(room: room),
    ));
  }

  void _openHost(Host host) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => HostProfileScreen(
        host: host,
        onOpenRoom: _openRoom,
        onMessage: (h) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(peer: h))),
      ),
    ));
  }

  void _openSearch() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SearchScreen(onOpenRoom: _openRoom, onOpenHost: _openHost),
    ));
  }

  void _openNotifications() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
  }

  void _openChat(Host peer) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => peer.id == teamHost.id ? const SystemChatScreen() : ChatScreen(peer: peer),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final unread = AppData.threads.fold<int>(0, (sum, t) => sum + t.unread);
    final pages = [
      HomeScreen(
        onOpenRoom: _openRoom,
        onOpenHost: _openHost,
        onOpenSearch: _openSearch,
        onOpenNotifications: _openNotifications,
        onGoDiscoverCategory: _openDiscoverCategory,
      ),
      DiscoverScreen(onOpenRoom: _openRoom, onOpenHost: _openHost, onOpenSearch: _openSearch, initialCategory: _discoverCategory),
      const GoLiveScreen(),
      MessagesScreen(onOpenChat: _openChat, onOpenSearch: _openSearch),
      ProfileScreen(
        onLogout: widget.onLogout,
        onOpenSettings: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(onLogout: widget.onLogout))),
        onOpenNotifications: _openNotifications,
        onGoLive: () => setState(() => _tab = 2),
      ),
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          IndexedStack(index: _tab, children: pages),
          // Floating nav bar
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Container(
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.97),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: AppColors.border),
                  boxShadow: AppShadows.raised,
                ),
                child: Row(
                  children: [
                    _navItem(0, Icons.home_rounded, Icons.home_outlined, tr('nav.home')),
                    _navItem(1, Icons.explore_rounded, Icons.explore_outlined, tr('nav.discover')),
                    _goLiveButton(),
                    _navItem(3, Icons.chat_bubble_rounded, Icons.chat_bubble_outline, tr('nav.chats'), badge: unread),
                    _navItem(4, Icons.person_rounded, Icons.person_outline, tr('nav.profile')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem(int index, IconData activeIcon, IconData icon, String label, {int badge = 0}) {
    final active = _tab == index;
    return Expanded(
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _tab = index);
        },
        scaleTo: 0.92,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: AppMotion.fast,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
              decoration: BoxDecoration(color: active ? AppColors.primarySoft : Colors.transparent, borderRadius: BorderRadius.circular(16)),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(active ? activeIcon : icon, size: 23, color: active ? AppColors.primaryText : AppColors.textMuted),
                  if (badge > 0)
                    Positioned(
                      top: -5,
                      right: -9,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(color: AppColors.rose, borderRadius: BorderRadius.circular(9)),
                        child: Text('$badge', style: ts(9.5, FontWeight.w900, Colors.white)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(label, style: ts(10.5, FontWeight.w800, active ? AppColors.primaryText : AppColors.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _goLiveButton() {
    final active = _tab == 2;
    // Batch 4B (Boss): the Go Live button sits a little lower
    // in the nav bar now.
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
      child: Pressable(
        onTap: () {
          HapticFeedback.mediumImpact();
          setState(() => _tab = 2);
        },
        scaleTo: 0.9,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(color: AppColors.primary.withValues(alpha: active ? 0.5 : 0.32), blurRadius: 14, offset: const Offset(0, 5)),
            ],
          ),
          child: const Icon(Icons.videocam_rounded, size: 26, color: Colors.white),
        ),
      ),
    );
  }
}
