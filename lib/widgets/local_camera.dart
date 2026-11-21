import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// The REAL local front-camera preview (camera plugin), used by
/// the Go Live video preview and the host's video room.
///
/// This is only the on-device camera feed — streaming it to an
/// audience stays backend-gated (the friend's RTC service). When
/// no camera exists or the plugin cannot start (emulator, test
/// environment, permission missing), [fallback] is shown instead —
/// never a black box and never a crash.
class LocalCameraView extends StatefulWidget {
  final Widget fallback;

  /// Batch 6 (V1-F5): when provided, flipping the value switches
  /// the camera front <-> back (the host's flip button owns it).
  /// Null = front camera, as before.
  final ValueNotifier<bool>? useFront;
  const LocalCameraView({super.key, required this.fallback, this.useFront});

  @override
  State<LocalCameraView> createState() => _LocalCameraViewState();
}

class _LocalCameraViewState extends State<LocalCameraView> {
  CameraController? _controller;
  bool _failed = false;
  bool _front = true;

  /// Owned fallback timer: if the platform never answers, the
  /// graceful fallback replaces the "starting" veil. Owned (and
  /// cancelled in [dispose]) so it can never outlive the widget.
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    _front = widget.useFront?.value ?? true;
    widget.useFront?.addListener(_onFlip);
    _fallbackTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _controller == null && !_failed) {
        setState(() => _failed = true);
      }
    });
    _init();
  }

  /// A flip request: drop the current controller and re-open the
  /// camera on the other lens.
  void _onFlip() {
    final wantFront = widget.useFront?.value ?? true;
    if (wantFront == _front) return;
    _front = wantFront;
    _controller?.dispose();
    _controller = null;
    _failed = false;
    setState(() {});
    _init();
  }

  void _markFailed() {
    _fallbackTimer?.cancel();
    if (mounted && !_failed) setState(() => _failed = true);
  }

  Future<void> _init() async {
    try {
      final cameras = await availableCameras();
      if (!mounted || _failed) return;
      if (cameras.isEmpty) {
        _markFailed();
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
      final controller = CameraController(picked, ResolutionPreset.medium, enableAudio: false);
      await controller.initialize();
      if (!mounted || _failed) {
        await controller.dispose();
        return;
      }
      _fallbackTimer?.cancel();
      setState(() => _controller = controller);
    } catch (_) {
      _markFailed();
    }
  }

  @override
  void dispose() {
    widget.useFront?.removeListener(_onFlip);
    _fallbackTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) return widget.fallback;
    if (controller == null || !controller.value.isInitialized) {
      // While the camera warms up, show the fallback under a soft
      // "starting camera" veil instead of a black flash.
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.fallback,
          Container(
            color: AppColors.bgDeep.withValues(alpha: 0.25),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)),
                const SizedBox(width: 10),
                Text('Starting camera…', style: ts(12.5, FontWeight.w700, Colors.white)),
              ],
            ),
          ),
        ],
      );
    }
    return ClipRect(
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
    );
  }
}
