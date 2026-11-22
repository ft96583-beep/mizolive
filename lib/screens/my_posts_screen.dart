import 'dart:io';

import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../services/post_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/post_video_thumb.dart';
import '../widgets/share_sheet.dart';

/// My Posts — the full grid (Batch 7, F-22 — Hamza video).
///
/// "See all" on the Profile page used to jump to the public
/// Posts feed; now it opens this screen: ONLY the user's own
/// posts, as a video grid. Tapping a post opens its detail with
/// a Share action.
class MyPostsScreen extends StatefulWidget {
  const MyPostsScreen({super.key});

  @override
  State<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends State<MyPostsScreen> {
  @override
  void initState() {
    super.initState();
    PostService.instance.load();
  }

  void _openPost(LocalPost post) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bctx) => Container(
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
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 320,
                  child: post.isVideo
                      ? PostVideoThumb(post: post, onTogglePlay: () {})
                      : _photo(post),
                ),
              ),
              const SizedBox(height: 12),
              if (post.caption.isNotEmpty) Text(post.caption, style: ts(14, FontWeight.w700, AppColors.textPrimary, height: 1.4)),
              const SizedBox(height: 6),
              Text('${post.likesCount} likes • ${post.commentsCount} comments • ${post.sharesCount} shares', style: ts(12, FontWeight.w600, AppColors.textMuted)),
              const SizedBox(height: 14),
              GradientButton(
                label: 'Share this post',
                icon: Icons.share_outlined,
                onTap: () {
                  Navigator.of(bctx).pop();
                  ShareSheet.show(context, title: 'Share this post', link: AppConfig.postLink(post.id));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photo(LocalPost post) {
    if (post.path.isEmpty) return AnimatedCover(seed: post.authorName.hashCode.abs() % 12, watermark: post.authorName.isNotEmpty ? post.authorName.characters.first.toUpperCase() : 'M');
    if (post.path.startsWith('http')) {
      return Image.network(post.path, fit: BoxFit.cover, errorBuilder: (_, __, ___) => AnimatedCover(seed: post.authorName.hashCode.abs() % 12, watermark: post.authorName.isNotEmpty ? post.authorName.characters.first.toUpperCase() : 'M'));
    }
    return Image.file(File(post.path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => AnimatedCover(seed: post.authorName.hashCode.abs() % 12, watermark: post.authorName.isNotEmpty ? post.authorName.characters.first.toUpperCase() : 'M'));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('My posts', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: PostService.instance,
        builder: (context, _) {
          final mine = PostService.instance.posts.where((p) => p.authorId == s.userId).toList();
          if (mine.isEmpty) {
            return EmptyStateView(
              icon: Icons.photo_library_outlined,
              title: 'No posts yet',
              subtitle: 'Your posts will show here — create one from the New Reel button.',
              iconSize: 54,
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
            itemCount: mine.length,
            itemBuilder: (context, i) {
              final post = mine[i];
              return Pressable(
                onTap: () => _openPost(post),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (post.isVideo)
                        PostVideoThumb(post: post, compact: true, onTogglePlay: () => _openPost(post))
                      else
                        _photo(post),
                      if (post.isVideo)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
                            child: const Icon(Icons.play_arrow_rounded, size: 14, color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
