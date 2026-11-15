import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';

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
                              padding: const EdgeInsets.only(bottom: 104),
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
