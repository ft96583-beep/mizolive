import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'posts_feed_screen.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../services/local_files.dart';
import '../services/localization.dart';
import '../services/post_service.dart';
import '../widgets/common.dart';
import '../widgets/room_card.dart';

/// Discover: search entry, post upload (stories / photos /
/// videos), and the live grid fed by ApiService — with honest
/// loading / error / empty states and pull-to-refresh.
/// (Video issues #9, #10, #34: the "Browse categories" grid was
/// removed; users upload their own posts here instead.)
class DiscoverScreen extends StatefulWidget {
  final void Function(LiveRoom) onOpenRoom;
  final void Function(Host) onOpenHost;
  final VoidCallback onOpenSearch;

  /// Category the feed opens with (set by quick links — Audio
  /// opens the Audio feed, PK opens the PK feed).
  final String initialCategory;
  const DiscoverScreen({super.key, required this.onOpenRoom, required this.onOpenHost, required this.onOpenSearch, this.initialCategory = 'Popular'});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  List<LiveRoom> _rooms = [];
  bool _loading = true;
  bool _failed = false;
  String? _filter;
  final _caption = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filter = widget.initialCategory == 'Popular' ? null : widget.initialCategory;
    _load(widget.initialCategory);
    PostService.instance.loadFeed();
  }

  @override
  void didUpdateWidget(covariant DiscoverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCategory != widget.initialCategory) {
      _filter = widget.initialCategory == 'Popular' ? null : widget.initialCategory;
      _load(widget.initialCategory);
    }
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _load(String category) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final r = await ApiService.getLiveRooms(category);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.isSuccess) {
        _rooms = r.data ?? [];
      } else {
        _failed = true;
      }
    });
  }

  Future<void> _refresh() async {
    await _load(_filter ?? 'Popular');
  }

  // --- Post upload (video issue #10) -----------------------------

  Future<void> _pickPost({required ImageSource source, required bool isVideo}) async {
    try {
      final picker = ImagePicker();
      final picked = isVideo
          ? await picker.pickVideo(source: source, maxDuration: const Duration(minutes: 3))
          : await picker.pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
      if (picked == null || !mounted) return;
      // Batch 3: same as the profile photo — copy out of the temp
      // cache dir into the app documents dir so the post survives.
      final storedPath = await LocalFiles.copyToAppDir(File(picked.path), LocalFiles.postFileName(isVideo: isVideo));
      if (!mounted) return;
      await PostService.instance.addPost(path: storedPath, isVideo: isVideo, caption: _caption.text);
      if (!mounted) return;
      _caption.clear();
      Navigator.of(context).pop();
      showAppSnack(context, isVideo ? 'Video posted.' : 'Photo posted.');
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not open the gallery or camera. Please allow access and try again.');
    }
  }

  void _showPostSheet() {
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
                Text('Post a photo or video — like a story — for everyone to see. Your posts stay on this device until the service is connected.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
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
                    Expanded(child: _postOption(sctx, Icons.photo_library_outlined, 'Photo', () => _pickPost(source: ImageSource.gallery, isVideo: false))),
                    const SizedBox(width: 9),
                    Expanded(child: _postOption(sctx, Icons.video_library_outlined, 'Video', () => _pickPost(source: ImageSource.gallery, isVideo: true))),
                  ],
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(child: _postOption(sctx, Icons.photo_camera_outlined, 'Take photo', () => _pickPost(source: ImageSource.camera, isVideo: false))),
                    const SizedBox(width: 9),
                    Expanded(child: _postOption(sctx, Icons.videocam_outlined, 'Record video', () => _pickPost(source: ImageSource.camera, isVideo: true))),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _postOption(BuildContext sctx, IconData icon, String label, VoidCallback onTap) {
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

  /// Audit fix (Batch 4B): tapping a post did nothing (the tap
  /// handler was empty). It now opens a viewer with the media,
  /// caption, author, counts, a working like button and a link to
  /// the full feed. Long-press still deletes (own posts).
  void _openPost(LocalPost post) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          height: MediaQuery.of(ctx).size.height * 0.82,
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)))),
              const SizedBox(height: 13),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(post.authorHandle.hashCode.abs()), begin: Alignment.topLeft, end: Alignment.bottomRight)),
                    alignment: Alignment.center,
                    child: Text(post.authorName.isNotEmpty ? post.authorName.characters.first.toUpperCase() : 'P', style: ts(16, FontWeight.w900, Colors.white)),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(post.authorName, style: ts(14.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(post.authorHandle, style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  if (post.isSeed)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(7)),
                      child: Text('DEMO', style: ts(9, FontWeight.w900, AppColors.textMuted, spacing: 0.6)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: post.isVideo
                      ? Container(
                          color: AppColors.bgDeep,
                          alignment: Alignment.center,
                          child: const Icon(Icons.play_circle_fill_rounded, size: 64, color: Colors.white),
                        )
                      : Image.file(File(post.path), fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => Container(color: AppColors.surfaceAlt, child: Icon(Icons.broken_image_outlined, color: AppColors.textMuted))),
                ),
              ),
              const SizedBox(height: 12),
              Text(post.caption.isEmpty ? (post.isVideo ? 'My video' : 'My photo') : post.caption, style: ts(14, FontWeight.w700, AppColors.textPrimary), maxLines: 3, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 12),
              Row(
                children: [
                  Pressable(
                    onTap: () async {
                      await PostService.instance.toggleLike(post.id);
                      setSheetState(() {});
                    },
                    child: Row(
                      children: [
                        Icon(post.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 22, color: post.liked ? AppColors.rose : AppColors.textSecondary),
                        const SizedBox(width: 5),
                        Text('${post.likesCount}', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Icon(Icons.mode_comment_outlined, size: 21, color: AppColors.textSecondary),
                  const SizedBox(width: 5),
                  Text('${post.commentsCount}', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                  const SizedBox(width: 20),
                  Icon(Icons.share_outlined, size: 21, color: AppColors.textSecondary),
                  const SizedBox(width: 5),
                  Text('${post.sharesCount}', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                  const Spacer(),
                  Pressable(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PostsFeedScreen()));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(11)),
                      child: Text('Open in feed', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDeletePost(LocalPost post) {
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text('Delete this post?', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
        content: Text('The post will be removed from this device.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Keep it', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(
            onPressed: () {
              Navigator.of(dctx).pop();
              PostService.instance.removePost(post.id);
            },
            child: Text('Delete', style: ts(13.5, FontWeight.w800, AppColors.rose)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: FadeSlideIn(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('nav.discover'), style: ts(24, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text('Find shows, hosts and rooms you will love.', style: ts(13, FontWeight.w500, AppColors.textSecondary)),
                      const SizedBox(height: 16),
                      Pressable(
                        onTap: widget.onOpenSearch,
                        scaleTo: 0.98,
                        child: Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                          child: Row(
                            children: [
                              Icon(Icons.search_rounded, size: 21, color: AppColors.textMuted),
                              const SizedBox(width: 10),
                              Expanded(child: Text(tr('home.searchHint'), style: ts(13.5, FontWeight.w500, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
                child: SectionHeader(title: _filter == null ? tr('home.liveForYou') : '$_filter • live'),
              ),
            ),
            if (_loading)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
                  delegate: SliverChildBuilderDelegate((_, i) => const SkeletonCard(), childCount: 4),
                ),
              )
            else if (_failed)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 8),
                  child: EmptyStateView(icon: Icons.wifi_off_rounded, title: 'Could not load live rooms', subtitle: 'Something went wrong. Please try again.', actionLabel: 'Retry', onAction: () => _load('Popular')),
                ),
              )
            else if (_rooms.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 8),
                  child: EmptyStateView(
                    icon: Icons.explore_outlined,
                    title: tr('home.nothingLive'),
                    subtitle: 'When hosts go live in this category, their shows will appear here instantly.',
                    actionLabel: 'Search hosts',
                    onAction: widget.onOpenSearch,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => CardEntrance(index: i, child: LiveRoomCard(room: _rooms[i], onTap: () => widget.onOpenRoom(_rooms[i]))),
                    childCount: _rooms.length,
                  ),
                ),
              ),
            // ---- Posts at the bottom (Batch 3): the feed card,
            // the upload button and My posts sit BELOW the live
            // grid now — Boss: neeche button ho to zyada attractive.
            SliverToBoxAdapter(
              child: Padding(
                // Batch 4: 110 was not enough for the floating nav
                // + system bar on Boss's phone.
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                      // ---- Posts feed (Batch 2, system 4) ----
                      Pressable(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PostsFeedScreen())),
                        scaleTo: 0.98,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(12)),
                                child: const Icon(Icons.photo_library_outlined, size: 19, color: Colors.white),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(tr('batch.postsFeed'), style: ts(13.5, FontWeight.w800, AppColors.textPrimary)),
                                    Text('Photos & videos, likes, comments & follows', style: ts(11.5, FontWeight.w500, AppColors.textMuted)),
                                  ],
                                ),
                              ),
                              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                      // ---- Share a post ----
                      Pressable(
                        onTap: _showPostSheet,
                        scaleTo: 0.98,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                          child: Row(
                            children: [
                              const UserAvatar(size: 38),
                              const SizedBox(width: 11),
                              Expanded(child: Text('Share a photo or video…', style: ts(13.5, FontWeight.w500, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              Container(
                                width: 38,
                                height: 38,
                                decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
                                child: const Icon(Icons.add_a_photo_outlined, size: 19, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 18),
                    AnimatedBuilder(
                animation: PostService.instance,
                builder: (context, _) {
                  final posts = PostService.instance.posts;
                  if (posts.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(18, 20, 18, 10),
                        child: SectionHeader(title: tr('batch.postsTitle')),
                      ),
                      SizedBox(
                        height: 172,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          itemCount: posts.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (context, i) {
                            final post = posts[i];
                            return Pressable(
                              onTap: () => _openPost(post),
                              child: GestureDetector(
                                onLongPress: () => _confirmDeletePost(post),
                                child: Container(
                                  width: 128,
                                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            if (!post.isVideo)
                                              Image.file(File(post.path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: AppColors.surfaceAlt, child: Icon(Icons.broken_image_outlined, color: AppColors.textMuted)))
                                            else
                                              Container(
                                                color: AppColors.bgDeep,
                                                child: const Icon(Icons.play_circle_fill_rounded, size: 44, color: Colors.white),
                                              ),
                                            if (post.isVideo)
                                              const Positioned(
                                                top: 8,
                                                right: 8,
                                                child: GlassPill(
                                                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                  child: Text('VIDEO', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                                        child: Text(
                                          post.caption.isEmpty ? (post.isVideo ? 'My video' : 'My photo') : post.caption,
                                          style: ts(11.5, FontWeight.w700, AppColors.textPrimary),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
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
                    ],
                  );
                },
              ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
