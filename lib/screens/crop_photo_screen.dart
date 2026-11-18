import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/local_files.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// In-app photo crop (Batch 5 — the DP crash in Boss's video).
///
/// The old flow used image_cropper, which launches an external
/// UCrop activity: Android kills our app while that activity is in
/// front (Boss's video: picker opens → app is gone, home screen).
/// This page crops INSIDE Flutter — no external activity is ever
/// launched, so the OS cannot kill the app mid-crop. The cropped
/// bytes are written into the app documents dir and the stored path
/// is returned; the caller applies it as the avatar.
class CropPhotoScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final String fileName;
  final double aspectRatio;
  final bool withCircleUi;
  const CropPhotoScreen({super.key, required this.imageBytes, required this.fileName, this.aspectRatio = 1, this.withCircleUi = true});

  /// Opens the crop page; returns the stored file path when the
  /// user saves, or null when they cancel.
  static Future<String?> show(BuildContext context, {required Uint8List imageBytes, required String fileName, double aspectRatio = 1, bool withCircleUi = true}) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => CropPhotoScreen(imageBytes: imageBytes, fileName: fileName, aspectRatio: aspectRatio, withCircleUi: withCircleUi)),
    );
  }

  @override
  State<CropPhotoScreen> createState() => _CropPhotoScreenState();
}

class _CropPhotoScreenState extends State<CropPhotoScreen> {
  final _controller = CropController();
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    _controller.crop();
  }

  Future<void> _onCropped(CropResult result) async {
    if (!mounted) return;
    if (result is CropFailure) {
      setState(() => _saving = false);
      showAppSnack(context, 'Could not crop the photo. Please try again.');
      return;
    }
    final bytes = (result as CropSuccess).croppedImage;
    try {
      final stored = await LocalFiles.writeBytesToAppDir(bytes, widget.fileName);
      if (!mounted) return;
      Navigator.of(context).pop(stored);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, 'Could not save the photo. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Crop photo', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Crop(
                  image: widget.imageBytes,
                  controller: _controller,
                  // Square avatar crop, shown as a circle so the
                  // user sees exactly what the avatar will look like.
                  // (KYC uses a wide ratio + no circle for CNIC.)
                  aspectRatio: widget.aspectRatio,
                  withCircleUi: widget.withCircleUi,
                  onCropped: _onCropped,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.withCircleUi ? 'Drag to move, pinch to zoom — the circle is your profile photo.' : 'Drag to move, pinch to zoom — fit the card inside the frame.',
                  textAlign: TextAlign.center,
                  style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                ),
                const SizedBox(height: 14),
                GradientButton(label: 'Save photo', icon: Icons.check_rounded, loading: _saving, onTap: _saving ? null : _save),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
