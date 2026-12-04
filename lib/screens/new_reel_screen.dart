import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../services/local_files.dart';
import '../services/post_service.dart';
import '../services/security.dart';
import '../theme/app_theme.dart';
import 'camera_screen.dart';
import '../widgets/common.dart';

/// "New Reel" upload flow (Batch 6 — V3-F6, reference-style):
/// pick a video/photo → "Describe your post" → hashtags (trending
/// + custom) → Public/Private → Post. Plus: Allow Comments toggle,
/// Auto-save to Gallery, Save Draft.
///
/// A draft (media + text + choices) can be saved and resumed from
/// the composer. Private posts show a "Private" badge in the feed
/// — in demo mode the feed lives on this device, so the badge is
/// what marks them; the server enforces the audience once
/// connected (see BACKEND-HANDOVER.md).
class NewReelScreen extends StatefulWidget {
  final String? mediaPath;
  final bool isVideo;

  /// When true the screen loads the saved draft on open (composer
  /// "Resume saved draft") instead of showing the pick step — one
  /// tap straight back to the describe step with caption + tags
  /// restored. (Batch 6 fix: the composer used to open the pick
  /// step and make the user tap "Resume saved draft" a second time.)
  final bool resumeDraft;
  const NewReelScreen({super.key, this.mediaPath, this.isVideo = true, this.resumeDraft = false});

  /// Opens the flow without media (pick step first).
  static Future<void> open(BuildContext context, {bool resumeDraft = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => NewReelScreen(resumeDraft: resumeDraft)),
    );
  }

  /// Opens the flow with media already captured/picked.
  static Future<void> openForMedia(BuildContext context, String path, bool isVideo) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => NewReelScreen(mediaPath: path, isVideo: isVideo)),
    );
  }

  /// True when a saved draft exists (the composer shows
  /// "Resume draft" then).
  static Future<bool> hasDraft() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kDraft);
      return raw != null && raw.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static const _kDraft = 'pl_reel_draft';

  @override
  State<NewReelScreen> createState() => _NewReelScreenState();
}

const _trendingTags = ['#viral', '#fyp', '#live', '#trending', '#reels', '#entertainment', '#pakistan', '#mizolive'];

class _NewReelScreenState extends State<NewReelScreen> {
  String? _mediaPath;
  bool _isVideo = true;
  final _describe = TextEditingController();
  final _customTag = TextEditingController();
  final _selectedTags = <String>{};
  final _customTags = <String>[];
  bool _isPrivate = false;
  bool _allowComments = true;
  bool _autoSave = false;
  bool _posting = false;
  bool _hasDraft = false;

  @override
  void initState() {
    super.initState();
    _mediaPath = widget.mediaPath;
    _isVideo = widget.isVideo;
    if (_mediaPath == null) _checkDraft();
    // Batch 6 fix: composer "Resume saved draft" goes straight to
    // the describe step with the draft restored (one tap, not two).
    if (widget.resumeDraft) _resumeDraft();
  }

  Future<void> _checkDraft() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(NewReelScreen._kDraft);
      if (raw != null && raw.isNotEmpty && mounted) setState(() => _hasDraft = true);
    } catch (_) {}
  }

  @override
  void dispose() {
    _describe.dispose();
    _customTag.dispose();
    super.dispose();
  }

  Future<void> _pickGallery(bool isVideo) async {
    try {
      final picker = ImagePicker();
      final picked = isVideo
          ? await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 3))
          : await picker.pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
      if (picked == null || !mounted) return;
      final stored = await LocalFiles.copyToAppDir(File(picked.path), LocalFiles.postFileName(isVideo: isVideo));
      if (!mounted) return;
      setState(() {
        _mediaPath = stored;
        _isVideo = isVideo;
      });
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not open the gallery. Please allow access and try again.');
    }
  }

  Future<void> _openCamera() async {
    final m = await CameraScreen.open(context);
    if (m == null || !mounted) return;
    setState(() {
      _mediaPath = m.path;
      _isVideo = m.isVideo;
    });
  }

  Future<void> _resumeDraft() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(NewReelScreen._kDraft);
      if (raw == null || raw.isEmpty) return;
      final d = jsonDecode(raw) as Map<String, dynamic>;
      final path = '${d['path'] ?? ''}';
      if (path.isEmpty || !File(path).existsSync()) {
        if (mounted) showAppSnack(context, 'The draft media is no longer on this device.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _mediaPath = path;
        _isVideo = d['isVideo'] == true;
        _describe.text = '${d['caption'] ?? ''}';
        _selectedTags
          ..clear()
          ..addAll(((d['tags'] as List?) ?? const []).map((e) => '$e'));
        _isPrivate = d['isPrivate'] == true;
        _allowComments = d['allowComments'] != false;
        _autoSave = d['autoSave'] == true;
      });
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not load the draft.');
    }
  }

  Future<void> _saveDraft() async {
    final path = _mediaPath;
    if (path == null) {
      showAppSnack(context, 'Pick a photo or video first.');
      return;
    }
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        NewReelScreen._kDraft,
        jsonEncode({
          'path': path,
          'isVideo': _isVideo,
          'caption': _describe.text.trim(),
          'tags': _selectedTags.toList(),
          'isPrivate': _isPrivate,
          'allowComments': _allowComments,
          'autoSave': _autoSave,
        }),
      );
      if (mounted) showAppSnack(context, 'Draft saved — resume it from the composer.');
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not save the draft.');
    }
  }

  Future<void> _clearDraft() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(NewReelScreen._kDraft);
    } catch (_) {}
  }

  String get _finalCaption {
    final text = _describe.text.trim();
    final tags = _selectedTags.join(' ');
    if (text.isEmpty) return tags;
    if (tags.isEmpty) return text;
    return '$text $tags';
  }

  Future<void> _post() async {
    final path = _mediaPath;
    if (path == null || _posting) return;
    setState(() => _posting = true);
    try {
      // Gallery picks live in a temp cache dir — copy into the app
      // dir first so the post survives (same as the composer).
      final stored = path.startsWith('/tmp') || path.contains('cache')
          ? await LocalFiles.copyToAppDir(File(path), LocalFiles.postFileName(isVideo: _isVideo))
          : path;
      // Server-connected: PostService uploads to POST /posts
      // (with allow_comments / is_private) and reports false when
      // the server refuses — nothing is saved locally then.
      final ok = await PostService.instance.addPost(
        path: stored,
        isVideo: _isVideo,
        caption: _finalCaption,
        allowComments: _allowComments,
        isPrivate: _isPrivate,
      );
      if (!ok) {
        if (mounted) {
          setState(() => _posting = false);
          showAppSnack(context, 'Could not post. Please try again.');
        }
        return;
      }
      if (_autoSave) {
        // Keep a copy in the app's gallery folder (the app has no
        // MediaStore plugin — the copy is the saved version).
        try {
          await LocalFiles.copyToAppDir(File(stored), 'gallery_${LocalFiles.postFileName(isVideo: _isVideo)}');
        } catch (_) {}
      }
      await _clearDraft();
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnack(context, _isVideo ? 'Video posted.' : 'Photo posted.');
    } catch (_) {
      if (mounted) {
        setState(() => _posting = false);
        showAppSnack(context, 'Could not post. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('New Reel', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mediaPath == null) ...[
              FadeSlideIn(
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pick your media', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text('Record with the in-app camera or pick a photo or video from your gallery.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(child: _pickOption(Icons.camera_alt_outlined, 'Camera', _openCamera)),
                          const SizedBox(width: 9),
                          Expanded(child: _pickOption(Icons.video_library_outlined, 'Gallery video', () => _pickGallery(true))),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Expanded(child: _pickOption(Icons.photo_library_outlined, 'Gallery photo', () => _pickGallery(false))),
                        ],
                      ),
                      if (_hasDraft) ...[
                        const SizedBox(height: 14),
                        Pressable(
                          onTap: _resumeDraft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                Icon(Icons.drafts_outlined, size: 19, color: AppColors.primaryText),
                                const SizedBox(width: 10),
                                Expanded(child: Text('Resume saved draft', style: ts(13, FontWeight.w800, AppColors.primaryText))),
                                Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.primaryText),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ] else ...[
              FadeSlideIn(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 280,
                    child: _isVideo ? _ReelVideoPreview(path: _mediaPath!) : Image.file(File(_mediaPath!), fit: BoxFit.cover, width: double.infinity),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _mediaPath = null),
                  child: Text('Change media', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                ),
              ),
              FadeSlideIn(
                index: 1,
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Describe your post', style: ts(14, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _describe,
                        maxLength: 140,
                        maxLines: 3,
                        minLines: 2,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(hintText: 'Say something about your post…', prefixIcon: Icon(Icons.notes_rounded, size: 20), alignLabelWithHint: true),
                      ),
                      const SizedBox(height: 14),
                      Text('Hashtags', style: ts(13, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in _trendingTags)
                            Pressable(
                              onTap: () => setState(() => _selectedTags.contains(t) ? _selectedTags.remove(t) : _selectedTags.add(t)),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: _selectedTags.contains(t) ? AppColors.primary : AppColors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: _selectedTags.contains(t) ? AppColors.primary : AppColors.border),
                                ),
                                child: Text(t, style: ts(12, FontWeight.w800, _selectedTags.contains(t) ? Colors.white : AppColors.textSecondary)),
                              ),
                            ),
                          for (final t in _customTags)
                            Pressable(
                              onTap: () => setState(() => _selectedTags.contains(t) ? _selectedTags.remove(t) : _selectedTags.add(t)),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: _selectedTags.contains(t) ? AppColors.primary : AppColors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: _selectedTags.contains(t) ? AppColors.primary : AppColors.border),
                                ),
                                child: Text(t, style: ts(12, FontWeight.w800, _selectedTags.contains(t) ? Colors.white : AppColors.textSecondary)),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _customTag,
                              textCapitalization: TextCapitalization.none,
                              decoration: const InputDecoration(hintText: 'Add your own hashtag', prefixText: '# ', prefixIcon: Icon(Icons.tag_rounded, size: 19)),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Pressable(
                            onTap: () {
                              final raw = _customTag.text.trim().replaceAll('#', '').replaceAll(' ', '');
                              if (raw.isEmpty) return;
                              final tag = '#$raw';
                              setState(() {
                                if (!_customTags.contains(tag)) _customTags.add(tag);
                                _selectedTags.add(tag);
                                _customTag.clear();
                              });
                            },
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: const BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.all(Radius.circular(24))),
                              child: Center(child: Text('Add', style: ts(13.5, FontWeight.w800, Colors.white))),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text('Who can watch', style: ts(13, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _audienceOption(false, 'Public', Icons.public_rounded)),
                          const SizedBox(width: 9),
                          Expanded(child: _audienceOption(true, 'Private', Icons.lock_outline_rounded)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _toggleRow('Allow comments', 'People can comment on this post.', _allowComments, (v) => setState(() => _allowComments = v)),
                      _toggleRow('Auto-save to gallery', 'Keep a copy in the app gallery folder.', _autoSave, (v) => setState(() => _autoSave = v)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Pressable(
                      onTap: _saveDraft,
                      child: Container(
                        height: 50,
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.save_outlined, size: 19, color: AppColors.textPrimary),
                            const SizedBox(width: 7),
                            Text('Save draft', style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: GradientButton(label: 'Post', icon: Icons.send_rounded, loading: _posting, onTap: _posting ? null : _post),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pickOption(IconData icon, String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(
          children: [
            Icon(icon, size: 22, color: AppColors.primaryText),
            const SizedBox(height: 6),
            Text(label, style: ts(12, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _audienceOption(bool isPrivate, String label, IconData icon) {
    final sel = _isPrivate == isPrivate;
    return Pressable(
      onTap: () => setState(() => _isPrivate = isPrivate),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sel ? AppColors.primary : AppColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: sel ? Colors.white : AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(label, style: ts(13, FontWeight.w800, sel ? Colors.white : AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _toggleRow(String label, String sub, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: ts(13.5, FontWeight.w800, AppColors.textPrimary)),
                Text(sub, style: ts(11.5, FontWeight.w500, AppColors.textSecondary)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeColor: AppColors.primary),
        ],
      ),
    );
  }
}

/// Paused first-frame preview for a picked video (tap to play/pause).
class _ReelVideoPreview extends StatefulWidget {
  final String path;
  const _ReelVideoPreview({required this.path});

  @override
  State<_ReelVideoPreview> createState() => _ReelVideoPreviewState();
}

class _ReelVideoPreviewState extends State<_ReelVideoPreview> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      // Batch 11: a remote preview loads only over https; anything
      // else is treated as a local file (the old behaviour for
      // gallery picks) — never an arbitrary URL fetch.
      final c = SafeLinks.isSafeMediaUrl(widget.path)
          ? VideoPlayerController.networkUrl(Uri.parse(widget.path))
          : widget.path.startsWith('http')
              ? null
              : VideoPlayerController.file(File(widget.path));
      if (c == null) return;
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      try {
        if (c.value.duration > const Duration(seconds: 1)) await c.seekTo(const Duration(milliseconds: 700));
      } catch (_) {}
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _controller = c);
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
    final c = _controller;
    if (_failed) {
      return Container(
        color: AppColors.bgDeep,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, size: 40, color: Colors.white54),
      );
    }
    if (c == null || !c.value.isInitialized) {
      return Container(color: AppColors.bgDeep, alignment: Alignment.center, child: const CircularProgressIndicator(color: Colors.white));
    }
    return Pressable(
      onTap: () async {
        if (c.value.isPlaying) {
          await c.pause();
        } else {
          await c.play();
        }
        if (mounted) setState(() {});
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
          ),
          if (!c.value.isPlaying) const Center(child: Icon(Icons.play_circle_fill_rounded, size: 56, color: Colors.white)),
        ],
      ),
    );
  }
}
