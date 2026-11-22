import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../data/groups.dart';
import '../widgets/common.dart';

/// Group chat (Batch 4, video: "groups wala option rakho").
///
/// The group and its messages live on this device until the
/// backend owns groups — the screen says so honestly. Sending
/// works locally; other members' messages arrive once the
/// server delivers them.
class GroupChatScreen extends StatefulWidget {
  final GroupChat group;
  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    AppState.instance.addGroupMessage(widget.group.id, t);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.group.name, style: ts(17, FontWeight.w900, AppColors.textPrimary)),
            Text('${widget.group.members.length} member${widget.group.members.length == 1 ? '' : 's'} • stored on this device', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
          ],
        ),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          final g = s.groups.firstWhere((e) => e.id == widget.group.id, orElse: () => widget.group);
          return Column(
            children: [
              // Member chips.
              if (g.members.isNotEmpty)
                SizedBox(
                  height: 46,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                    itemCount: g.members.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.border)),
                      child: Text(g.members[i], style: ts(12, FontWeight.w800, AppColors.textSecondary)),
                    ),
                  ),
                ),
              Expanded(
                child: g.messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('No messages yet — say hello to the group.', textAlign: TextAlign.center, style: ts(13, FontWeight.w600, AppColors.textMuted)),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                        itemCount: g.messages.length,
                        itemBuilder: (context, i) {
                          final m = g.messages[i];
                          return Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(16),
                                  topRight: Radius.circular(16),
                                  bottomLeft: Radius.circular(16),
                                  bottomRight: Radius.circular(4),
                                ),
                              ),
                              child: Text(m.text, style: ts(13.5, FontWeight.w600, Colors.white)),
                            ),
                          );
                        },
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(hintText: 'Message the group…'),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Pressable(
                        onTap: _send,
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
                          child: const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
