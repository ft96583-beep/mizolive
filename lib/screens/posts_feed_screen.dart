import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../services/api_service.dart';
import '../services/localization.dart';
import '../services/post_service.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/comments_sheet.dart';
import '../widgets/common.dart';
import '../widgets/post_video_thumb.dart';
import '../widgets/share_sheet.dart';
import 'camera_screen.dart';
import 'new_reel_screen.dart';

/// Posts feed (Batch 2, system 4).
///
/// Users post photos/videos (composer: camera/gallery), and every
/// post shows likes, comments, shares, save and follow-the-author
/// — with REAL counts ("itne likes aaye"). Demo mode: posts live
/// on this device (PostService + SharedPreferences) plus three
/// clearly-labelled DEMO seed posts; the server stores posts in
/// `posts` (+ likes/comments/saves) tables and serves files from
/// /uploads/users/<user_id>/posts/ (see BACKEND-HANDOVER.md).
/// Video posts play inline via video_player.
class PostsFeedScreen extends StatefulWidget {
  const PostsFeedScreen({super.key});

  @override
  State<PostsFeedScreen> createState() => _PostsFeedScreenState();
}

class _PostsFeedScreenState extends State<PostsFeedScreen> {
  final _caption = TextEditingController();
  String? _playingId;

  @override
  void initState() {
    super.initState();
    PostService.instance.loadFeed();
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  String _timeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    return '${d.inDays}d';
  }

  Future<void> _pickPost({required ImageSource source, required bool isVideo}) async {
    try {
      final picker = ImagePicker();
      final picked = isVideo
          ? await picker.pickVideo(source: source, maxDuration: const Duration(minutes: 3))
          : await picker.pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
      if (picked == null || !mounted) return;
      final caption = _caption.text;
      if (ApiConfig.isConfigured) {
        final r = await ApiService.createPost(path: picked.path, isVideo: isVideo, caption: caption);
        if (!mounted) return;
        if (r.isError) {
          showAppSnack(context, r.message);
          return;
        }
        final d = r.data ?? const {};
        if (d['id'] != null) {
          await PostService.instance.insertServerPost(LocalPost.fromJson(d));
        } else {
          await PostService.instance.addPost(path: picked.path, isVideo: isVideo, caption: caption);
        }
      } else {
        await PostService.instance.addPost(path: picked.path, isVideo: isVideo, caption: caption);
      }
      if (!mounted) return;
      _caption.clear();
      Navigator.of(context).pop();
      showAppSnack(context, isVideo ? 'Video posted.' : 'Photo posted.');
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not open the gallery or camera. Please allow access and try again.');
    }
  }

  void _showComposer() {
    _caption.clear();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sctx).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
                const SizedBox(height: 14),
                Text('Share a post', style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text('Post a photo or video — like a story — for everyone to see.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                const SizedBox(height: 14),
                TextField(
                  controller: _caption,
                  maxLength: 140,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Caption (optional)', hintText: 'Say something about your post…', prefixIcon: Icon(Icons.notes_rounded, size: 20)),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _composerOption(sctx, Icons.photo_library_outlined, 'Photo', () => _pickPost(source: ImageSource.gallery, isVideo: false))),
                    const SizedBox(width: 9),
                    Expanded(child: _composerOption(sctx, Icons.video_library_outlined, 'Video', () => _pickPost(source: ImageSource.gallery, isVideo: true))),
                  ],
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(child: _composerOption(sctx, Icons.photo_camera_outlined, 'Take photo', () => _pickPost(source: ImageSource.camera, isVideo: false))),
                    const SizedBox(width: 9),
                    Expanded(child: _composerOption(sctx, Icons.videocam_outlined, 'Record video', () => _pickPost(source: ImageSource.camera, isVideo: true))),
                  ],
                ),
                // Batch 6 (V3-F5/F6): the in-app camera + the New
                // Reel flow (describe → hashtags → audience → Post).
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: _composerOption(sctx, Icons.movie_creation_outlined, 'New Reel', () {
                        Navigator.of(sctx).pop();
                        NewReelScreen.open(context);
                      }),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _composerOption(sctx, Icons.camera_alt_outlined, 'Camera', () async {
                        Navigator.of(sctx).pop();
                        final m = await CameraScreen.open(context);
                        if (m == null || !mounted) return;
                        await NewReelScreen.openForMedia(context, m.path, m.isVideo);
                      }),
                    ),
                  ],
                ),
                FutureBuilder<bool>(
                  future: NewReelScreen.hasDraft(),
                  builder: (context, snap) {
                    if (snap.data != true) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Pressable(
                        onTap: () {
                          Navigator.of(sctx).pop();
                          NewReelScreen.open(context, resumeDraft: true);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              Icon(Icons.drafts_outlined, size: 18, color: AppColors.primaryText),
                              const SizedBox(width: 9),
                              Expanded(child: Text('Resume saved draft', style: ts(12.5, FontWeight.w800, AppColors.primaryText))),
                              Icon(Icons.arrow_forward_ios_rounded, size: 13, color: AppColors.primaryText),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _composerOption(BuildContext sctx, IconData icon, String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(
          children: [
            Icon(icon, size: 21, color: AppColors.primaryText),
            const SizedBox(height: 5),
            Text(label, style: ts(12, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  void _openComments(LocalPost post) {
    CommentsSheet.show(context, post.id);
  }

  /// Batch 6 (V2-I2 / V3-I1): the share button opens the share
  /// sheet — it no longer auto-copies the link or grows the count
  /// per tap. The count moves only when a real share goes out.
  Future<void> _sharePost(LocalPost post) async {
    final link = PostService.instance.linkFor(post.id);
    if (link == null || !mounted) return;
    await ShareSheet.show(context, title: 'Share this post', link: link, postId: post.id);
  }

  void _confirmDelete(LocalPost post) {
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text('Delete this post?', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
        content: Text('The post will be removed.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text(tr('common.keep'), style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(
            onPressed: () {
              Navigator.of(dctx).pop();
              PostService.instance.removePost(post.id);
            },
            child: Text(tr('common.delete'), style: ts(13.5, FontWeight.w800, AppColors.rose)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('batch.postsTitle'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        actions: [
          IconButton(icon: const Icon(Icons.add_a_photo_outlined, size: 22), tooltip: 'New post', onPressed: _showComposer),
        ],
      ),
      body: AnimatedBuilder(
        animation: PostService.instance,
        builder: (context, _) {
          final posts = PostService.instance.posts;
          if (posts.isEmpty) {
            return EmptyStateView(
              icon: Icons.photo_library_outlined,
              title: 'No posts yet',
              subtitle: 'Be the first to post a photo or video.',
              iconSize: 52,
              actionLabel: 'Share a post',
              onAction: _showComposer,
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => PostService.instance.loadFeed(),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
              itemCount: posts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _PostCard(
                post: posts[i],
                timeAgo: _timeAgo(posts[i].createdAt),
                playing: _playingId == posts[i].id,
                onTogglePlay: () => setState(() => _playingId = _playingId == posts[i].id ? null : posts[i].id),
                onOpenComments: () => _openComments(posts[i]),
                onShare: () => _sharePost(posts[i]),
                onDelete: () => _confirmDelete(posts[i]),
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showComposer,
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.add_a_photo_outlined, color: Colors.white),
      ),
    );
  }
}

/// Round gradient avatar from an author name (posts carry author
/// strings, not Host objects, so AvatarCircle does not fit).
class _AuthorAvatar extends StatelessWidget {
  final String name;
  final double size;
  const _AuthorAvatar({required this.name, this.size = 40});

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

class _PostCard extends StatelessWidget {
  final LocalPost post;
  final String timeAgo;
  final bool playing;
  final VoidCallback onTogglePlay;
  final VoidCallback onOpenComments;
  final VoidCallback onShare;
  final VoidCallback onDelete;

  const _PostCard({
    required this.post,
    required this.timeAgo,
    required this.playing,
    required this.onTogglePlay,
    required this.onOpenComments,
    required this.onShare,
    required this.onDelete,
  });

  bool get _isMine => post.authorId == AppState.instance.userId;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: _isMine ? onDelete : null,
      child: Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---- Author row ----
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
              child: Row(
                children: [
                  _AuthorAvatar(name: post.authorName, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: Text(post.authorName, style: ts(14, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            if (post.isSeed) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(6)),
                                child: Text('DEMO', style: ts(9, FontWeight.w900, AppColors.goldText, spacing: 0.6)),
                              ),
                            ],
                            if (post.isPrivate) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(6)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.lock_outline_rounded, size: 9, color: AppColors.textMuted),
                                    const SizedBox(width: 2),
                                    Text('Private', style: ts(9, FontWeight.w900, AppColors.textMuted, spacing: 0.6)),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text('${post.authorHandle} • $timeAgo', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                      ],
                    ),
                  ),
                  if (!_isMine)
                    Pressable(
                      onTap: () => PostService.instance.toggleFollowAuthor(post.id),
                      child: AnimatedContainer(
                        duration: AppMotion.fast,
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: post.followingAuthor ? AppColors.surfaceAlt : AppColors.primary,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: post.followingAuthor ? AppColors.border : Colors.transparent),
                        ),
                        child: Text(
                          post.followingAuthor ? tr('common.following') : tr('common.follow'),
                          style: ts(12, FontWeight.w800, post.followingAuthor ? AppColors.textSecondary : Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // ---- Media ----
            _PostMedia(post: post, playing: playing, onTogglePlay: onTogglePlay),
            // ---- Caption ----
            if (post.caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 2),
                child: Text(post.caption, style: ts(13.5, FontWeight.w500, AppColors.textPrimary, height: 1.45)),
              ),
            // ---- Actions: like / comment / share / save (real counts) ----
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
              child: Row(
                children: [
                  _PostAction(
                    icon: post.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: post.liked ? AppColors.rose : AppColors.textSecondary,
                    label: '${post.likesCount}',
                    onTap: () => PostService.instance.toggleLike(post.id),
                  ),
                  _PostAction(
                    icon: Icons.mode_comment_outlined,
                    color: AppColors.textSecondary,
                    label: '${post.commentsCount}',
                    onTap: onOpenComments,
                  ),
                  _PostAction(
                    icon: Icons.share_outlined,
                    color: AppColors.textSecondary,
                    label: '${post.sharesCount}',
                    onTap: onShare,
                  ),
                  const Spacer(),
                  _PostAction(
                    icon: post.saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    color: post.saved ? AppColors.primary : AppColors.textSecondary,
                    label: '',
                    onTap: () => PostService.instance.toggleSave(post.id),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  const _PostAction({required this.icon, required this.color, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(label, style: ts(12.5, FontWeight.w800, AppColors.textPrimary)),
            ],
          ],
        ),
      ),
    );
  }
}

class _PostMedia extends StatelessWidget {
  final LocalPost post;
  final bool playing;
  final VoidCallback onTogglePlay;
  const _PostMedia({required this.post, required this.playing, required this.onTogglePlay});

  @override
  Widget build(BuildContext context) {
    // Seed posts and posts without a file show a gradient cover.
    if (post.path.isEmpty) {
      return SizedBox(
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedCover(seed: post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: post.authorName.isNotEmpty ? post.authorName.characters.first.toUpperCase() : 'P'),
            if (post.isVideo)
              const Center(child: Icon(Icons.play_circle_fill_rounded, size: 52, color: Colors.white)),
          ],
        ),
      );
    }
    if (post.isVideo) {
      if (playing) return _PostVideoPlayer(post: post);
      // Batch 6 (V3-I2): the thumbnail shows the video's own
      // first frame — not a black box with a play icon.
      return PostVideoThumb(post: post, onTogglePlay: onTogglePlay);
    }
    final Widget image = post.isRemoteMedia
        ? Image.network(post.path, height: 260, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 260, color: AppColors.surfaceAlt, child: Icon(Icons.broken_image_outlined, color: AppColors.textMuted)))
        : Image.file(File(post.path), height: 260, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => AnimatedCover(seed: post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: 'P'));
    return image;
  }
}

/// Inline video player for a video post. Plays the device file
/// (demo) or the server URL (connected). Tapping toggles
/// play/pause; the controller is disposed with the card.
class _PostVideoPlayer extends StatefulWidget {
  final LocalPost post;
  const _PostVideoPlayer({required this.post});

  @override
  State<_PostVideoPlayer> createState() => _PostVideoPlayerState();
}

class _PostVideoPlayerState extends State<_PostVideoPlayer> {
  VideoPlayerController? _videoController;
  bool _videoFailed = false;

  @override
  void initState() {
    super.initState();
    _initVideoPlayer();
  }

  Future<void> _initVideoPlayer() async {
    try {
      // Batch 11: a remote post video loads only over https.
      final isRemote = widget.post.isRemoteMedia && SafeLinks.isSafeMediaUrl(widget.post.path);
      if (widget.post.isRemoteMedia && !isRemote) return;
      final controller = isRemote
          ? VideoPlayerController.networkUrl(Uri.parse(widget.post.path))
          : VideoPlayerController.file(File(widget.post.path));
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _videoController = controller);
      await controller.play();
    } catch (_) {
      if (mounted) setState(() => _videoFailed = true);
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_videoFailed) {
      return Container(
        height: 220,
        color: AppColors.bgDeep,
        alignment: Alignment.center,
        child: Text('Video could not be played on this device.', style: ts(12.5, FontWeight.w600, Colors.white70), textAlign: TextAlign.center),
      );
    }
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        height: 220,
        color: AppColors.bgDeep,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(color: Colors.white),
      );
    }
    return Pressable(
      onTap: () async {
        if (controller.value.isPlaying) {
          await controller.pause();
        } else {
          await controller.play();
        }
        if (mounted) setState(() {});
      },
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            VideoPlayer(controller),
            if (!controller.value.isPlaying) const Center(child: Icon(Icons.play_circle_fill_rounded, size: 56, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}
