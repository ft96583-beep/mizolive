import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/local_files.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Media captured (or picked) in the in-app camera.
class CapturedMedia {
  final String path;
  final bool isVideo;
  const CapturedMedia({required this.path, required this.isVideo});
}

/// In-app camera (Batch 6 — V3-F5, reference-style).
///
/// Opens on the create/camera action: flip camera, flash on/off,
/// effects (preview tints), gallery, zoom, "Tap for Photo · Hold
/// for Video". Tap captures a photo; long-press records a video
/// (max 3 minutes, the posts limit). The result pops back as a
/// [CapturedMedia] — the caller (New Reel) posts it.
///
/// Effects are PREVIEW tints (like the live-room filters): the
/// saved file is the raw camera image — baking a tint into the
/// JPEG needs an image pipeline the app does not have yet.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  static Future<CapturedMedia?> open(BuildContext context) async {
    return Navigator.of(context).push<CapturedMedia>(
      MaterialPageRoute<CapturedMedia>(builder: (_) => const CameraScreen()),
    );
  }

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

const _cameraFilters = [
  (name: 'Normal', tint: Colors.transparent),
  (name: 'Warm', tint: Color(0x26FF9E57)),
  (name: 'Golden', tint: Color(0x33F5B301)),
  (name: 'Fresh', tint: Color(0x2200B34D)),
  (name: 'Cool', tint: Color(0x220EA5C6)),
];

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  bool _failed = false;
  String? _error;
  bool _front = true;
  FlashMode _flash = FlashMode.off;
  int _filterIndex = 0;
  double _zoom = 1.0;
  double _maxZoom = 4.0;
  bool _recording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() {
          _failed = true;
          _error = 'No camera was found on this device.';
        });
        return;
      }
      final want = _front ? CameraLensDirection.front : CameraLensDirection.back;
      final picked = cameras.firstWhere(
        (c) => c.lensDirection == want,
        orElse: () => cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        ),
      );
      final controller = CameraController(picked, ResolutionPreset.medium, enableAudio: true);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _maxZoom = await controller.getMaxZoomLevel().catchError((_) => 4.0);
      _zoom = 1.0;
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _error = 'Could not open the camera. Please allow camera access in your phone settings, then try again.';
        });
      }
    }
  }

  Future<void> _flip() async {
    if (_controller == null || _recording) return;
    _front = !_front;
    await _controller!.dispose();
    if (!mounted) return;
    setState(() => _controller = null);
    await _init();
  }

  Future<void> _cycleFlash() async {
    final c = _controller;
    if (c == null) return;
    final next = _flash == FlashMode.off
        ? FlashMode.auto
        : _flash == FlashMode.auto
            ? FlashMode.always
            : FlashMode.off;
    try {
      await c.setFlashMode(next);
      if (mounted) setState(() => _flash = next);
    } catch (_) {}
  }

  Future<void> _setZoom(double value) async {
    final c = _controller;
    if (c == null) return;
    final z = value.clamp(1.0, _maxZoom);
    try {
      await c.setZoomLevel(z);
      if (mounted) setState(() => _zoom = z);
    } catch (_) {}
  }

  Future<void> _takePhoto() async {
    final c = _controller;
    if (c == null || _busy || _recording) return;
    setState(() => _busy = true);
    try {
      final shot = await c.takePicture();
      final stored = await LocalFiles.copyToAppDir(File(shot.path), LocalFiles.postFileName(isVideo: false));
      if (!mounted) return;
      Navigator.of(context).pop(CapturedMedia(path: stored, isVideo: false));
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(context, 'Could not take the photo. Please try again.');
      }
    }
  }

  Future<void> _startRecording() async {
    final c = _controller;
    if (c == null || _busy || _recording) return;
    try {
      await c.startVideoRecording();
      if (!mounted) return;
      setState(() {
        _recording = true;
        _recordSeconds = 0;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 180) _stopRecording();
      });
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not start recording. Please try again.');
    }
  }

  Future<void> _stopRecording() async {
    final c = _controller;
    if (c == null || !_recording) return;
    _recordTimer?.cancel();
    try {
      final clip = await c.stopVideoRecording();
      final stored = await LocalFiles.copyToAppDir(File(clip.path), LocalFiles.postFileName(isVideo: true));
      if (!mounted) return;
      setState(() => _recording = false);
      Navigator.of(context).pop(CapturedMedia(path: stored, isVideo: true));
    } catch (_) {
      if (mounted) {
        setState(() => _recording = false);
        showAppSnack(context, 'Could not save the video. Please try again.');
      }
    }
  }

  Future<void> _pickFromGallery() async {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              _galleryRow(sctx, Icons.photo_library_outlined, 'Photo from gallery', false),
              _galleryRow(sctx, Icons.video_library_outlined, 'Video from gallery', true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _galleryRow(BuildContext sctx, IconData icon, String label, bool isVideo) {
    return Pressable(
      onTap: () async {
        Navigator.of(sctx).pop();
        try {
          final picker = ImagePicker();
          final picked = isVideo
              ? await picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 3))
              : await picker.pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
          if (picked == null || !mounted) return;
          final stored = await LocalFiles.copyToAppDir(File(picked.path), LocalFiles.postFileName(isVideo: isVideo));
          if (!mounted) return;
          Navigator.of(context).pop(CapturedMedia(path: stored, isVideo: isVideo));
        } catch (_) {
          if (mounted) showAppSnack(context, 'Could not open the gallery. Please allow access and try again.');
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 19, color: AppColors.primaryText),
            ),
            const SizedBox(width: 12),
            Text(label, style: ts(14, FontWeight.w700, AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }

  String get _recordLabel {
    final m = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_recordSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_failed)
                    Container(
                      color: AppColors.bgDeep,
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.no_photography_outlined, size: 44, color: Colors.white54),
                          const SizedBox(height: 12),
                          Text(_error ?? 'Camera unavailable.', style: ts(13.5, FontWeight.w600, Colors.white70), textAlign: TextAlign.center),
                        ],
                      ),
                    )
                  else if (controller == null || !controller.value.isInitialized)
                    Container(
                      color: AppColors.bgDeep,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(color: Colors.white),
                    )
                  else
                    ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: controller.value.previewSize?.height ?? 720,
                            height: controller.value.previewSize?.width ?? 1280,
                            child: CameraPreview(controller),
                          ),
                        ),
                      ),
                    ),
                  // Effects tint (preview only).
                  Positioned.fill(child: IgnorePointer(child: AnimatedContainer(duration: AppMotion.med, color: _cameraFilters[_filterIndex].tint))),
                  Positioned(
                    top: 10,
                    left: 12,
                    child: Pressable(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
                        child: const Icon(Icons.close_rounded, size: 20, color: Colors.white),
                      ),
                    ),
                  ),
                  if (_recording)
                    Positioned(
                      top: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(color: AppColors.rose, borderRadius: BorderRadius.circular(12)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text(_recordLabel, style: ts(12.5, FontWeight.w900, Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  // Right rail: flip / flash / effects.
                  Positioned(
                    right: 12,
                    top: 70,
                    child: Column(
                      children: [
                        _railBtn(Icons.flip_camera_ios_rounded, _flip),
                        const SizedBox(height: 10),
                        _railBtn(_flash == FlashMode.off ? Icons.flash_off_rounded : _flash == FlashMode.auto ? Icons.flash_auto_rounded : Icons.flash_on_rounded, _cycleFlash),
                        const SizedBox(height: 10),
                        _railBtn(Icons.auto_fix_high_outlined, () => _showEffectsSheet()),
                      ],
                    ),
                  ),
                  // Zoom slider (bottom of the preview).
                  if (controller != null && controller.value.isInitialized && !_failed)
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 12,
                      child: Row(
                        children: [
                          _zoomChip('1x', () => _setZoom(1.0)),
                          const SizedBox(width: 8),
                          _zoomChip('2x', () => _setZoom(2.0)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Slider(
                              value: _zoom,
                              min: 1.0,
                              max: _maxZoom,
                              activeColor: Colors.white,
                              inactiveColor: Colors.white38,
                              onChanged: (v) => _setZoom(v),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Container(
              color: Colors.black,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Pressable(
                    onTap: _pickFromGallery,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.photo_library_outlined, size: 21, color: Colors.white),
                        ),
                        const SizedBox(height: 5),
                        Text('Gallery', style: ts(11, FontWeight.w700, Colors.white70)),
                      ],
                    ),
                  ),
                  // Tap for Photo · Hold for Video.
                  GestureDetector(
                    onTap: _takePhoto,
                    onLongPressStart: (_) => _startRecording(),
                    onLongPressEnd: (_) => _stopRecording(),
                    child: Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: _recording ? AppColors.rose : Colors.white, width: 4),
                        color: _recording ? AppColors.rose.withValues(alpha: 0.35) : Colors.white.withValues(alpha: 0.12),
                      ),
                      child: Icon(_recording ? Icons.stop_rounded : Icons.camera_alt_rounded, size: 30, color: Colors.white),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                        child: Text(_cameraFilters[_filterIndex].name, style: ts(10, FontWeight.w800, Colors.white), textAlign: TextAlign.center),
                      ),
                      const SizedBox(height: 5),
                      Text('Effects', style: ts(11, FontWeight.w700, Colors.white70)),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Tap for Photo · Hold for Video', style: ts(11.5, FontWeight.w600, Colors.white54)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _railBtn(IconData icon, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: Colors.white),
      ),
    );
  }

  Widget _zoomChip(String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(9)),
        child: Text(label, style: ts(11.5, FontWeight.w800, Colors.white)),
      ),
    );
  }

  void _showEffectsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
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
              Text('Effects (preview)', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(_cameraFilters.length, (i) {
                  final f = _cameraFilters[i];
                  final sel = i == _filterIndex;
                  return Pressable(
                    onTap: () {
                      setState(() => _filterIndex = i);
                      Navigator.of(sctx).pop();
                    },
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: AppMotion.fast,
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: AppColors.paletteFor(i + 2)),
                            border: Border.all(color: sel ? AppColors.primary : Colors.white, width: sel ? 2.6 : 1.4),
                          ),
                          child: Container(decoration: BoxDecoration(shape: BoxShape.circle, color: f.tint)),
                        ),
                        const SizedBox(height: 5),
                        Text(f.name, style: ts(10.5, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textMuted)),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
