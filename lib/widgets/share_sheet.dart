import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:simple_icons/simple_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/catalog.dart';
import '../services/api_service.dart';
import '../services/post_service.dart';
import '../services/security.dart';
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
///
/// Batch 8 (H-11): the same content can also open as a FULL
/// PAGE ([showAsPage]) — "Share this live" from the live room
/// uses the page, so nothing is cramped in a sheet.
///
/// Batch 8 (H-17): the WhatsApp button uses the REAL WhatsApp
/// brand mark (Simple Icons glyph, WhatsApp green) — the old
/// PIL-drawn approximation PNG is gone. SMS and More use
/// Material icons.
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

  /// Same share content as a full page (Batch 8, H-11).
  static Future<void> showAsPage(
    BuildContext context, {
    required String title,
    required String link,
    String? postId,
  }) async {
    final threadsRes = await ApiService.getThreads();
    final friends = threadsRes.isSuccess ? (threadsRes.data ?? const <ChatThread>[]) : const <ChatThread>[];
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _SharePage(title: title, link: link, postId: postId, friends: friends),
      ),
    );
  }
}

class _ShareSheetBody extends StatelessWidget {
  final String title;
  final String link;
  final String? postId;
  final List<ChatThread> friends;
  const _ShareSheetBody({required this.title, required this.link, required this.postId, required this.friends});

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
            Center(child: Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 14),
            _ShareContent(title: title, link: link, postId: postId, friends: friends),
          ],
        ),
      ),
    );
  }
}

class _SharePage extends StatelessWidget {
  final String title;
  final String link;
  final String? postId;
  final List<ChatThread> friends;
  const _SharePage({required this.title, required this.link, required this.postId, required this.friends});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title, style: ts(17, FontWeight.w900, AppColors.textPrimary))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        child: _ShareContent(title: title, link: link, postId: postId, friends: friends),
      ),
    );
  }
}

class _ShareContent extends StatelessWidget {
  final String title;
  final String link;
  final String? postId;
  final List<ChatThread> friends;
  const _ShareContent({required this.title, required this.link, required this.postId, required this.friends});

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
    // Batch 11: only allowlisted external targets open (https on
    // an allowlisted host, or the share sheet's own sms:). The
    // link itself is app-generated, but the gate stays — a
    // tampered link must never reach the OS.
    final allowed = uri.scheme == 'sms' || SafeLinks.isSafeExternalUrl(uri);
    if (!allowed) {
      await Clipboard.setData(ClipboardData(text: link));
      await _countShare(context);
      if (context.mounted) {
        Navigator.of(context).pop();
        showAppSnack(context, 'That link was blocked for safety — it was copied instead.');
      }
      return;
    }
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
            _brandAction(
              context,
              // Batch 8 (H-17): the real WhatsApp brand mark —
              // Simple Icons glyph in WhatsApp green on white.
              Container(
                width: 26,
                height: 26,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(SimpleIcons.whatsapp, size: 17, color: SimpleIconColors.whatsapp),
              ),
              'WhatsApp',
              () => _openExternal(context, Uri.parse('https://wa.me/?text=${Uri.encodeComponent(link)}'), 'WhatsApp is not installed — the link was copied instead.'),
            ),
            const SizedBox(width: 10),
            _brandAction(
              context,
              Icon(Icons.sms_rounded, size: 24, color: AppColors.primaryText),
              'SMS',
              () => _openExternal(context, Uri.parse('sms:?body=${Uri.encodeComponent(link)}'), 'SMS could not be opened — the link was copied instead.'),
            ),
            const SizedBox(width: 10),
            _brandAction(
              context,
              Icon(Icons.more_horiz_rounded, size: 24, color: AppColors.primaryText),
              'More',
              () => _shareMore(context),
            ),
          ],
        ),
      ],
    );
  }

  Widget _brandAction(BuildContext context, Widget icon, String label, VoidCallback onTap) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
          child: Column(
            children: [
              SizedBox(width: 26, height: 26, child: Center(child: icon)),
              const SizedBox(height: 5),
              Text(label, style: ts(12, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}
