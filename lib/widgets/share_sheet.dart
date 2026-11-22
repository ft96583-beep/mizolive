import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/catalog.dart';
import '../services/api_service.dart';
import '../services/post_service.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// The share sheet (Batch 6 — V2-F3 / V3-F4).
///
/// The old behaviour auto-COPIED the link on every tap and grew
/// the share count per tap. Now the tap opens this sheet and
/// NOTHING is counted until the user actually shares: picking a
/// friend, WhatsApp, SMS, Copy link or More records exactly one
/// real share (PostService.recordShare) — for posts only. Profile
/// / live shares carry no count.
///
/// In-app friends come from the user's chats (GET /chats — in
/// demo mode the pinned welcome conversation). Sharing to a
/// friend is recorded locally until the backend delivers real
/// in-app shares; the count is real (the user did share), the
/// delivery is the backend's job (see BACKEND-HANDOVER.md).
class ShareSheet {
  static Future<void> show(
    BuildContext context, {
    required String title,
    required String link,
    String? postId,
  }) async {
    final threadsRes = await ApiService.getThreads();
    final friends = threadsRes.isSuccess ? (threadsRes.data ?? const <ChatThread>[]) : const <ChatThread>[];
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => _ShareSheetBody(title: title, link: link, postId: postId, friends: friends),
    );
  }
}

class _ShareSheetBody extends StatelessWidget {
  final String title;
  final String link;
  final String? postId;
  final List<ChatThread> friends;
  const _ShareSheetBody({required this.title, required this.link, required this.postId, required this.friends});

  Future<void> _countShare(BuildContext context) async {
    final id = postId;
    if (id != null) await PostService.instance.recordShare(id);
  }

  Future<void> _shareToFriend(BuildContext context, ChatThread t) async {
    await _countShare(context);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    showAppSnack(context, 'Shared with ${t.peer.name}.');
  }

  Future<void> _openExternal(BuildContext context, Uri uri, String fallback) async {
    if (await canLaunchUrl(uri)) {
      await _countShare(context);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (context.mounted) Navigator.of(context).pop();
    } else if (context.mounted) {
      await Clipboard.setData(ClipboardData(text: link));
      await _countShare(context);
      if (context.mounted) {
        Navigator.of(context).pop();
        showAppSnack(context, fallback);
      }
    }
  }

  Future<void> _copyLink(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: link));
    await _countShare(context);
    if (context.mounted) {
      Navigator.of(context).pop();
      showAppSnack(context, 'Link copied.');
    }
  }

  Future<void> _shareMore(BuildContext context) async {
    await Share.share(link, subject: title);
    await _countShare(context);
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
            Text(title, style: ts(17, FontWeight.w900, AppColors.textPrimary)),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: Text(link, style: ts(12, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Pressable(
                  onTap: () => _copyLink(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(9)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, size: 14, color: AppColors.primaryText),
                        const SizedBox(width: 4),
                        Text('Copy link', style: ts(11.5, FontWeight.w800, AppColors.primaryText)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Friends on Mizo Live', style: ts(13, FontWeight.w900, AppColors.textPrimary)),
            const SizedBox(height: 10),
            if (friends.isEmpty)
              Text('No friends to share with yet — share it via WhatsApp or copy the link.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45))
            else
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: friends.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (context, i) {
                    final t = friends[i];
                    return Pressable(
                      onTap: () => _shareToFriend(context, t),
                      child: SizedBox(
                        width: 64,
                        child: Column(
                          children: [
                            AvatarCircle(host: t.peer, size: 52),
                            const SizedBox(height: 5),
                            Text(t.peer.name.split(' ').first, style: ts(11, FontWeight.w700, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                _brandAction(context, 'assets/brand/whatsapp.png', Icons.chat_bubble_rounded, 'WhatsApp', () => _openExternal(context, Uri.parse('https://wa.me/?text=${Uri.encodeComponent(link)}'), 'WhatsApp is not installed — the link was copied instead.')),
                const SizedBox(width: 10),
                _brandAction(context, 'assets/brand/sms.png', Icons.sms_rounded, 'SMS', () => _openExternal(context, Uri.parse('sms:?body=${Uri.encodeComponent(link)}'), 'SMS could not be opened — the link was copied instead.')),
                const SizedBox(width: 10),
                _brandAction(context, 'assets/brand/more.png', Icons.more_horiz_rounded, 'More', () => _shareMore(context)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _brandAction(BuildContext context, String asset, IconData fallbackIcon, String label, VoidCallback onTap) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            children: [
              Image.asset(asset, width: 26, height: 26, errorBuilder: (_, __, ___) => Icon(fallbackIcon, size: 21, color: AppColors.primaryText)),
              const SizedBox(height: 5),
              Text(label, style: ts(12, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }

}
