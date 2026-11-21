import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/local_files.dart';
import '../services/localization.dart';
import '../services/post_service.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Comments sheet (Batch 6 — V2-F4 / V3-F3), shared by the posts
/// feed and Discover.
///
/// The old sheet was text-only. Now it has an emoji button (a row
/// of emojis that insert into the comment) and an image button
/// (attach a photo to the comment — the image shows in the list).
/// Stickers were asked for "if available" — none are bundled yet,
/// so the sheet ships emoji + image. When the author turned
/// comments off for a post (New Reel), the input hides and the
/// existing comments stay read-only.
class CommentsSheet {
  static Future<void> show(BuildContext context, String postId) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => _CommentsSheetBody(postId: postId),
    );
  }
}

const _commentEmojis = ['😀', '😂', '😍', '🔥', '👍', '👏', '❤️', '🎉', '😮', '😢', '🙏', '💯'];

class _CommentsSheetBody extends StatefulWidget {
  final String postId;
  const _CommentsSheetBody({required this.postId});

  @override
  State<_CommentsSheetBody> createState() => _CommentsSheetBodyState();
}

class _CommentsSheetBodyState extends State<_CommentsSheetBody> {
  final _commentInput = TextEditingController();
  bool _sending = false;
  bool _showEmojis = false;
  String? _attachedImage;

  @override
  void dispose() {
    _commentInput.dispose();
    super.dispose();
  }

  Future<void> _attachImage() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
      if (picked == null || !mounted) return;
      final stored = await LocalFiles.copyToAppDir(File(picked.path), LocalFiles.postFileName(isVideo: false));
      if (!mounted) return;
      setState(() => _attachedImage = stored);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not attach the photo. Please allow photo access and try again.');
    }
  }

  Future<void> _send() async {
    final text = _commentInput.text.trim();
    if ((text.isEmpty && _attachedImage == null) || _sending) return;
    setState(() => _sending = true);
    final ok = await PostService.instance.addComment(widget.postId, text, imagePath: _attachedImage);
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _commentInput.clear();
      setState(() => _attachedImage = null);
    } else {
      showAppSnack(context, 'Could not post the comment. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: SafeArea(
          top: false,
          child: AnimatedBuilder(
            animation: PostService.instance,
            builder: (context, _) {
              final post = PostService.instance.postById(widget.postId);
              final comments = post?.comments ?? const <PostComment>[];
              final allowComments = post?.allowComments ?? true;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
                  const SizedBox(height: 12),
                  Text(tr('common.comments'), style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                  const SizedBox(height: 10),
                  Flexible(
                    child: comments.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 22),
                            child: Text('No comments yet — be the first to say something.', style: ts(13, FontWeight.w500, AppColors.textMuted), textAlign: TextAlign.center),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: comments.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, i) {
                              final c = comments[i];
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _CommentAvatar(name: c.author, size: 34),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(c.author, style: ts(12.5, FontWeight.w800, AppColors.textPrimary)),
                                        if (c.text.isNotEmpty) Text(c.text, style: ts(13, FontWeight.w500, AppColors.textPrimary, height: 1.4)),
                                        if (c.imagePath != null) ...[
                                          const SizedBox(height: 6),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(10),
                                            child: c.imagePath!.startsWith('http')
                                                ? Image.network(c.imagePath!, height: 130, width: 170, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())
                                                : Image.file(File(c.imagePath!), height: 130, width: 170, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  if (!allowComments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('Comments are turned off for this post.', style: ts(12.5, FontWeight.w600, AppColors.textMuted), textAlign: TextAlign.center),
                    )
                  else ...[
                    if (_attachedImage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(File(_attachedImage!), height: 110, width: double.infinity, fit: BoxFit.cover),
                            ),
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Pressable(
                                onTap: () => setState(() => _attachedImage = null),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), shape: BoxShape.circle),
                                  child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_showEmojis)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SizedBox(
                          height: 40,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _commentEmojis.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 6),
                            itemBuilder: (context, i) => Pressable(
                              onTap: () {
                                final cur = _commentInput.text;
                                _commentInput.text = '$cur${_commentEmojis[i]}';
                                _commentInput.selection = TextSelection.fromPosition(TextPosition(offset: _commentInput.text.length));
                              },
                              child: Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
                                child: Text(_commentEmojis[i], style: const TextStyle(fontSize: 20)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        Pressable(
                          onTap: () => setState(() => _showEmojis = !_showEmojis),
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: _showEmojis ? AppColors.primarySoft : AppColors.surfaceAlt, shape: BoxShape.circle, border: Border.all(color: AppColors.border)),
                            child: Icon(Icons.emoji_emotions_outlined, size: 21, color: AppColors.primaryText),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Pressable(
                          onTap: _attachImage,
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: AppColors.surfaceAlt, shape: BoxShape.circle, border: Border.all(color: AppColors.border)),
                            child: Icon(Icons.image_outlined, size: 21, color: AppColors.primaryText),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _commentInput,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(hintText: tr('common.comment'), prefixIcon: const Icon(Icons.mode_comment_outlined, size: 19)),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Pressable(
                          onTap: _sending ? null : _send,
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
                            child: _sending
                                ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                                : const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CommentAvatar extends StatelessWidget {
  final String name;
  final double size;
  const _CommentAvatar({required this.name, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final seed = name.codeUnits.fold<int>(0, (a, b) => a + b) % 12;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: AppColors.paletteFor(seed), begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      alignment: Alignment.center,
      child: Text(name.isNotEmpty ? name.characters.first.toUpperCase() : 'P', style: ts(size * 0.36, FontWeight.w800, Colors.white)),
    );
  }
}
