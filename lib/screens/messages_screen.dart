import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import 'chat_screen.dart';
import '../data/chat_request.dart';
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
  int _filter = 0; // 0 All, 1 Unread, 2 Groups, 3 Friends (Batch 4B).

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
    // Server-connected: the message-request queue comes from the
    // backend too (GET /chats/requests) — the DEMO seed is
    // replaced by real pending requests.
    if (ApiConfig.isConfigured) {
      final rq = await ApiService.getChatRequests();
      if (mounted && rq.isSuccess) {
        final d = rq.data;
        AppState.instance.replaceChatRequests([
          ...(d?.incoming ?? const []),
          ...(d?.outgoing ?? const []),
        ]);
      }
    }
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
  /// username. Batch 7 (F-19): the comma-separated members field
  /// is gone — type to search usernames and tap the suggestion
  /// chips to add members. The group lives on this device until
  /// the backend owns groups.
  void _showCreateGroupSheet() {
    final nameCtrl = TextEditingController();
    final searchCtrl = TextEditingController();
    // Suggestion sources: demo seed users + accepted chat peers.
    final candidates = <(String, String)>[
      ('Ayesha Khan', '@ayesha'),
      ('Bilal Ahmed', '@bilal'),
      ('Sara Malik', '@sara'),
      for (final r in AppState.instance.chatRequests)
        if (r.status == ChatRequestStatus.accepted) (r.peerName, r.peerUsername),
    ];
    final selected = <String>{};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (bctx, setSheet) {
          final q = searchCtrl.text.trim().toLowerCase();
          final shown = candidates.where((c) => q.isEmpty || c.$1.toLowerCase().contains(q) || c.$2.toLowerCase().contains(q)).toList();
          return Padding(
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
                  controller: searchCtrl,
                  onChanged: (_) => setSheet(() {}),
                  decoration: const InputDecoration(labelText: 'Add members', hintText: 'Search by name or username', prefixIcon: Icon(Icons.search_rounded, size: 20)),
                ),
                const SizedBox(height: 10),
                if (shown.isEmpty)
                  Text('No matching users.', style: ts(12.5, FontWeight.w600, AppColors.textMuted))
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in shown)
                        Pressable(
                          onTap: () => setSheet(() {
                            if (selected.contains(c.$2)) {
                              selected.remove(c.$2);
                            } else {
                              selected.add(c.$2);
                            }
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected.contains(c.$2) ? AppColors.primary : AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: selected.contains(c.$2) ? AppColors.primary : AppColors.border),
                            ),
                            child: Text('${c.$1} ${c.$2}', style: ts(12.5, FontWeight.w800, selected.contains(c.$2) ? Colors.white : AppColors.textPrimary)),
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 16),
                GradientButton(
                  label: selected.isEmpty ? 'Create group' : 'Create group • ${selected.length} member${selected.length == 1 ? '' : 's'}',
                  icon: Icons.group_add_rounded,
                  onTap: () {
                    final name = nameCtrl.text.trim();
                    if (name.length < 3) {
                      showAppSnack(ctx, 'Please enter a group name (at least 3 characters).');
                      return;
                    }
                    final g = AppState.instance.createGroup(name: name, members: selected.toList());
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GroupChatScreen(group: g)));
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Accepted chat requests are real conversations (Fix 4 — the
  /// Batch-5 runtime test found an accepted DM never appears in
  /// the Chats list: after accepting, the request leaves the
  /// pending section and the chat was unreachable). Friend threads
  /// are built from the accepted requests + the device-local
  /// messages, and listed above the server threads.
  List<ChatThread> _friendThreads() {
    final s = AppState.instance;
    final out = <ChatThread>[];
    for (final req in s.chatRequests) {
      if (req.status != ChatRequestStatus.accepted) continue;
      if (req.peerId == teamHost.id) continue;
      final peer = Host(id: req.peerId, name: req.peerName, username: req.peerUsername, level: 1, followers: 0, seed: 2, country: 'PK', tagline: '');
      final msgs = s.localMessagesFor(req.peerId);
      final last = msgs.isNotEmpty ? msgs.last.text : req.message;
      out.add(ChatThread(peer: peer, lastMessage: last, when: 'Just now'));
    }
    return out;
  }

  List<ChatThread> get _allThreads {
    final friends = _friendThreads();
    final ids = friends.map((t) => t.peer.id).toSet();
    return [...friends, ..._threads.where((t) => !ids.contains(t.peer.id))];
  }

  /// Threads visible under the active filter (Batch 4B). Groups
  /// live in the strip above, never in this list.
  List<ChatThread> get _visibleThreads {
    final all = _allThreads;
    switch (_filter) {
      case 1:
        return all.where((t) => t.unread > 0).toList();
      case 2:
        return const [];
      case 3:
        // Friends: accepted 1:1 chats (not the pinned Team thread).
        return all.where((t) => t.peer.id != teamHost.id).toList();
      default:
        return all;
    }
  }

  Widget _tabChip(String label, bool active, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? AppColors.primary : AppColors.border),
        ),
        alignment: Alignment.center,
        child: Text(label, style: ts(12.5, FontWeight.w800, active ? Colors.white : AppColors.textSecondary)),
      ),
    );
  }

  /// The list area under the active filter (Batch 4B).
  Widget _listBody() {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    if (_failed) {
      return EmptyStateView(icon: Icons.wifi_off_rounded, title: 'Could not load messages', subtitle: 'Something went wrong. Please try again.', actionLabel: 'Retry', onAction: _load);
    }
    if (_filter == 2) {
      final groups = AppState.instance.groups;
      if (groups.isEmpty) {
        // Batch 7 (F-18): the duplicate "Create a group" button
        // is gone — the single create entry sits above the list
        // (the "Create group" pill under the tabs).
        return const EmptyStateView(
          icon: Icons.groups_outlined,
          title: 'No groups yet',
          subtitle: 'Create your first group — name it, add members by username, and start chatting.',
        );
      }
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Your groups are listed above — tap one to open it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
        ),
      );
    }
    final visible = _visibleThreads;
    if (visible.isEmpty) {
      if (_filter == 1) {
        return const EmptyStateView(icon: Icons.mark_email_read_outlined, title: 'All caught up', subtitle: 'No unread conversations right now.');
      }
      return EmptyStateView(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'No messages yet',
        subtitle: 'When you chat with a host or friend, your conversations will live here.',
        actionLabel: 'Find hosts',
        onAction: widget.onOpenSearch,
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 140),
        itemCount: visible.length,
        itemBuilder: (context, i) {
          final t = visible[i];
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Messages', style: ts(24, FontWeight.w900, AppColors.textPrimary)),
                  const SizedBox(height: 4),
                  Text('Your conversations with hosts and friends.', style: ts(13, FontWeight.w500, AppColors.textSecondary)),
                ],
              ),
            ),
          ),
          // Batch 6 (V1-F8 / V2-F6): the "New Group" button is
          // REMOVED from the tabs row, and the 4 tabs are FIXED in
          // place (a Row, not a scrollable list — they must not be
          // movable). Group creation lives inside the Groups view
          // (the Groups empty state + the button below).
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 4),
            child: Row(
              children: [
                Expanded(child: _tabChip('All', _filter == 0, () => setState(() => _filter = 0))),
                const SizedBox(width: 8),
                Expanded(child: _tabChip('Unread', _filter == 1, () => setState(() => _filter = 1))),
                const SizedBox(width: 8),
                Expanded(child: _tabChip('Groups', _filter == 2, () => setState(() => _filter = 2))),
                const SizedBox(width: 8),
                Expanded(child: _tabChip('Friends', _filter == 3, () => setState(() => _filter = 3))),
              ],
            ),
          ),
          // Group creation lives HERE — inside Groups, not on the
          // tabs row (Batch 6).
          if (_filter == 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              child: Pressable(
                onTap: _showCreateGroupSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.group_add_rounded, size: 18, color: AppColors.primaryText),
                      const SizedBox(width: 7),
                      Text('Create group', style: ts(13, FontWeight.w800, AppColors.primaryText)),
                    ],
                  ),
                ),
              ),
            ),
          // Batch 5: incoming message requests — Accept / Reject
          // before any chat starts (Boss: a stranger's message is
          // a request; until accepted they can send only one).
          AnimatedBuilder(
            animation: AppState.instance,
            builder: (context, _) {
              final reqs = AppState.instance.pendingIncomingRequests;
              if (reqs.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                    child: Text('Message requests', style: ts(13, FontWeight.w900, AppColors.textPrimary)),
                  ),
                  for (final r in reqs)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                      child: SurfaceCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(r.peerName.hashCode.abs()), begin: Alignment.topLeft, end: Alignment.bottomRight)),
                                  alignment: Alignment.center,
                                  child: Text(r.peerName.isNotEmpty ? r.peerName.characters.first.toUpperCase() : 'P', style: ts(16, FontWeight.w900, Colors.white)),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(child: Text(r.peerName, style: ts(14, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                          if (r.isDemo) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(7)),
                                              child: Text('DEMO', style: ts(9, FontWeight.w900, AppColors.textMuted, spacing: 0.6)),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(r.peerUsername, style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                                    ],
                                  ),
                                ),
                                Pressable(
                                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                    builder: (_) => ChatScreen(peer: Host(id: r.peerId, name: r.peerName, username: r.peerUsername, level: 1, followers: 0, seed: 2, country: 'PK', tagline: '')),
                                  )),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                    decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                                    child: Text('View', style: ts(12, FontWeight.w800, AppColors.primaryText)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(r.message, style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Pressable(
                                    onTap: () async {
                                      if (ApiConfig.isConfigured &&
                                          AppState.instance.isServerChatRequest(r.id)) {
                                        final res = await ApiService.acceptChatRequest(r.id);
                                        if (!res.isSuccess) {
                                          if (context.mounted) showAppSnack(context, res.message);
                                          return;
                                        }
                                      }
                                      AppState.instance.acceptChatRequest(r.id);
                                      showAppSnack(context, 'You accepted — you can now chat with ${r.peerName}.');
                                    },
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(12)),
                                      alignment: Alignment.center,
                                      child: Text('Accept', style: ts(13, FontWeight.w800, Colors.white)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Pressable(
                                    onTap: () async {
                                      if (ApiConfig.isConfigured &&
                                          AppState.instance.isServerChatRequest(r.id)) {
                                        final res = await ApiService.rejectChatRequest(r.id);
                                        if (!res.isSuccess) {
                                          if (context.mounted) showAppSnack(context, res.message);
                                          return;
                                        }
                                      }
                                      AppState.instance.rejectChatRequest(r.id);
                                      showAppSnack(context, 'Request declined.');
                                    },
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
                                      alignment: Alignment.center,
                                      child: Text('Reject', style: ts(13, FontWeight.w800, AppColors.textSecondary)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          // Batch 4: the user's groups sit above the 1:1 chats.
          AnimatedBuilder(
            animation: AppState.instance,
            builder: (context, _) {
              final groups = AppState.instance.groups;
              if (_filter != 0 && _filter != 2) return const SizedBox.shrink();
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
                                  g.messages.isEmpty ? '${g.members.length} member${g.members.length == 1 ? '' : 's'} • No messages yet' : g.messages.last.text,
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
            child: AnimatedBuilder(
              animation: AppState.instance,
              builder: (context, _) => _listBody(),
            ),
          ),
        ],
      ),
    );
  }
}
