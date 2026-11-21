import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/post_service.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// A video post's thumbnail (Batch 6, V3-I2).
///
/// The old feed showed a plain black box with a play icon for
/// every video post — the video's own first frame never rendered.
/// This widget initialises a paused VideoPlayerController and
/// shows its first frame (seeked slightly in for a real frame),
/// with the play overlay on top. Tapping plays the full player.
/// Seed posts (no file) still get the gradient cover — the feed
/// decides that before building this widget.
class PostVideoThumb extends StatefulWidget {
  final LocalPost post;
  final VoidCallback onTogglePlay;
  const PostVideoThumb({super.key, required this.post, required this.onTogglePlay});

  @override
  State<PostVideoThumb> createState() => _PostVideoThumbState();
}

class _PostVideoThumbState extends State<PostVideoThumb> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final controller = widget.post.isRemoteMedia
          ? VideoPlayerController.networkUrl(Uri.parse(widget.post.path))
          : VideoPlayerController.file(File(widget.post.path));
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      // A frame a little into the clip (many clips start black).
      try {
        if (controller.value.duration > const Duration(seconds: 1)) {
          await controller.seekTo(const Duration(milliseconds: 700));
        }
      } catch (_) {}
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) {
      return Container(
        height: 220,
        color: AppColors.bgDeep,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, size: 40, color: Colors.white54),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        height: 220,
        color: AppColors.bgDeep,
        child: const Center(child: Icon(Icons.play_circle_fill_rounded, size: 56, color: Colors.white)),
      );
    }
    return Pressable(
      onTap: widget.onTogglePlay,
      child: SizedBox(
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: OverflowBox(
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.size.width,
                    height: controller.value.size.height,
                    child: VideoPlayer(controller),
                  ),
                ),
              ),
            ),
            const Center(child: Icon(Icons.play_circle_fill_rounded, size: 56, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}
