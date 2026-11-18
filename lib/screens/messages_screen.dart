import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'group_chat_screen.dart';

/// Conversation list from ApiService.getThreads:
/// loading → list / error / empty.
class MessagesScreen extends StatefulWidget {
  final void Function(Host) onOpenChat;
  final VoidCallback onOpenSearch;
  const MessagesScreen({super.key, required this.onOpenChat, required this.onOpenSearch});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List<ChatThread> _threads = [];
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
    final r = await ApiService.getThreads();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.isSuccess) {
        _threads = r.data ?? [];
      } else {
        _failed = true;
      }
    });
  }

  /// Batch 4 (video): create a group — name + members by
  /// username. The group lives on this device until the backend
  /// owns groups.
  void _showCreateGroupSheet() {
    final nameCtrl = TextEditingController();
    final membersCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Create a group', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
            const SizedBox(height: 6),
            Text('Groups are stored on this device for now — members join once groups go live on the server.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Group name', hintText: 'e.g. Karachi Live Fans', prefixIcon: Icon(Icons.groups_outlined, size: 20)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: membersCtrl,
              decoration: const InputDecoration(labelText: 'Members (usernames, comma separated)', hintText: 'e.g. ayesha_live, bilal_rocks', prefixIcon: Icon(Icons.person_add_alt_1, size: 20)),
            ),
            const SizedBox(height: 16),
            GradientButton(
              label: 'Create group',
              icon: Icons.group_add_rounded,
              onTap: () {
                final name = nameCtrl.text.trim();
                if (name.length < 3) {
                  showAppSnack(ctx, 'Please enter a group name (at least 3 characters).');
                  return;
                }
                final members = membersCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                final g = AppState.instance.createGroup(name: name, members: members);
                Navigator.of(ctx).pop();
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GroupChatScreen(group: g)));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Messages', style: ts(24, FontWeight.w900, AppColors.textPrimary)),
                        const SizedBox(height: 4),
                        Text('Your conversations with hosts and friends.', style: ts(13, FontWeight.w500, AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Batch 4 (video): "groups wala option rakho" —
                  // create a group chat from here.
                  Pressable(
                    onTap: _showCreateGroupSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                      decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.group_add_rounded, size: 17, color: Colors.white),
                          const SizedBox(width: 6),
                          Text('New group', style: ts(12.5, FontWeight.w800, Colors.white)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Batch 4: the user's groups sit above the 1:1 chats.
          AnimatedBuilder(
            animation: AppState.instance,
            builder: (context, _) {
              final groups = AppState.instance.groups;
              if (groups.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                    child: Text('Groups', style: ts(13, FontWeight.w900, AppColors.textPrimary)),
                  ),
                  SizedBox(
                    height: 74,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      itemCount: groups.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) {
                        final g = groups[i];
                        return Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GroupChatScreen(group: g))),
                          child: Container(
                            width: 200,
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.groups_rounded, size: 17, color: AppColors.primaryText),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(g.name, style: ts(13, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  g.messages.isEmpty ? '${g.members.length} members • No messages yet' : g.messages.last.text,
                                  style: ts(11.5, FontWeight.w600, AppColors.textMuted),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _failed
                    ? EmptyStateView(icon: Icons.wifi_off_rounded, title: 'Could not load messages', subtitle: 'Something went wrong. Please try again.', actionLabel: 'Retry', onAction: _load)
                    : _threads.isEmpty
                        ? EmptyStateView(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'No messages yet',
                            subtitle: 'When you chat with a host or friend, your conversations will live here.',
                            actionLabel: 'Find hosts',
                            onAction: widget.onOpenSearch,
                          )
                        : RefreshIndicator(
                            color: AppColors.primary,
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.only(bottom: 140),
                              itemCount: _threads.length,
                              itemBuilder: (context, i) {
                                final t = _threads[i];
                                return FadeSlideIn(
                                  index: i,
                                  child: Pressable(
                                    onTap: () => widget.onOpenChat(t.peer),
                                    scaleTo: 0.98,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                                      child: Row(
                                        children: [
                                          Stack(
                                            children: [
                                              AvatarCircle(host: t.peer, size: 52),
                                              if (t.online)
                                                Positioned(
                                                  bottom: 1,
                                                  right: 1,
                                                  child: Container(width: 13, height: 13, decoration: BoxDecoration(color: AppColors.pakGreen, shape: BoxShape.circle, border: Border.all(color: AppColors.bg, width: 2))),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(child: Text(t.peer.name, style: ts(14.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                                    if (t.peer.verified) ...[const SizedBox(width: 5), const VerifiedTick(size: 15)],
                                                    const Spacer(),
                                                    if (t.peer.id == teamHost.id) ...[
                                                      const Icon(Icons.push_pin, size: 11, color: AppColors.primary),
                                                      const SizedBox(width: 3),
                                                      Text('PINNED', style: ts(9, FontWeight.w900, AppColors.primaryText, spacing: 0.6)),
                                                      const SizedBox(width: 7),
                                                    ],
                                                    Text(t.when, style: ts(11, FontWeight.w600, AppColors.textMuted)),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Row(
                                                  children: [
                                                    Expanded(child: Text(t.lastMessage, style: ts(12.5, FontWeight.w500, AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                                    if (t.unread > 0)
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                        decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
                                                        child: Text('${t.unread}', style: ts(10.5, FontWeight.w900, Colors.white)),
                                                      ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
