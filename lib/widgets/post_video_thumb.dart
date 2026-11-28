import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/post_service.dart';
import '../services/security.dart';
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

  /// Batch 7 (P0-2/P0-5): compact mode fills the parent box
  /// (My Posts 52px thumb, Discover strip) instead of the fixed
  /// 220px card, with a smaller play icon.
  final bool compact;
  const PostVideoThumb({super.key, required this.post, required this.onTogglePlay, this.compact = false});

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
    // Batch 7 (P0-1): a post with no file has no frame to load —
    // never initialise a controller on an empty path (it fails
    // and used to render a black box). The placeholder covers it.
    if (widget.post.path.isEmpty) return;
    try {
      // Batch 11: a remote post video loads only over https.
      // Anything else shows the designed placeholder instead of
      // fetching an arbitrary URL.
      final isRemote = widget.post.isRemoteMedia && SafeLinks.isSafeMediaUrl(widget.post.path);
      final controller = isRemote
          ? VideoPlayerController.networkUrl(Uri.parse(widget.post.path))
          : widget.post.isRemoteMedia
              ? null
              : VideoPlayerController.file(File(widget.post.path));
      if (controller == null) {
        if (mounted) setState(() => _failed = true);
        return;
      }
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

  /// Designed gradient cover + play overlay — never a black box
  /// or a broken-image icon (Batch 7, P0-1/P0-2/P0-5).
  Widget _placeholder() {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedCover(seed: widget.post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: '▶'),
        Center(child: Icon(Icons.play_circle_fill_rounded, size: widget.compact ? 22 : 56, color: Colors.white)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    // No file, failed load, or not initialised yet: the designed
    // placeholder. A real first frame replaces it once ready.
    final Widget media;
    if (widget.post.path.isEmpty || _failed || controller == null || !controller.value.isInitialized) {
      media = _placeholder();
    } else {
      media = Stack(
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
          Center(child: Icon(Icons.play_circle_fill_rounded, size: widget.compact ? 22 : 56, color: Colors.white)),
        ],
      );
    }
    final wrapped = Pressable(onTap: widget.onTogglePlay, child: media);
    if (widget.compact) return wrapped;
    return SizedBox(height: 220, child: wrapped);
  }
}
