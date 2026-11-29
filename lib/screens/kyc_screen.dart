import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_service.dart';
import '../services/device_integrity.dart';
import '../services/localization.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'crop_photo_screen.dart';

/// KYC verification (Batch 2, system 3).
///
/// Withdrawal needs KYC `approved`. The user submits a CNIC
/// number + CNIC front/back photos + a selfie; an admin verifies
/// manually. Until then the wallet payout stays blocked with a
/// clear message — never a fake success.
///
/// Privacy: the full CNIC number is sent to the server only. On
/// this device only the last 4 digits are kept (AppState), and
/// the screen shows the masked form "•••• •••• 1234".
///
/// In demo mode (no backend) there is no admin yet, so the
/// pending view offers an explicitly labelled DEMO button to
/// simulate the admin's verification for review.
class KycScreen extends StatefulWidget {
  const KycScreen({super.key});

  @override
  State<KycScreen> createState() => _KycScreenState();
}

enum _KycSlot { front, back, selfie }

class _KycScreenState extends State<KycScreen> {
  final _cnic = TextEditingController();
  String? _frontPath;
  String? _backPath;
  String? _selfiePath;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Batch 11: no screenshots / screen recording while CNIC
    // documents are on screen.
    unawaited(ScreenSecurity.setSecure(true));
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _cnic.dispose();
    super.dispose();
  }

  String? _slotPath(_KycSlot slot) {
    return switch (slot) {
      _KycSlot.front => _frontPath,
      _KycSlot.back => _backPath,
      _KycSlot.selfie => _selfiePath,
    };
  }

  void _setSlot(_KycSlot slot, String path) {
    setState(() {
      switch (slot) {
        case _KycSlot.front:
          _frontPath = path;
        case _KycSlot.back:
          _backPath = path;
        case _KycSlot.selfie:
          _selfiePath = path;
      }
      _error = null;
    });
  }

  String _slotLabel(_KycSlot slot) {
    return switch (slot) {
      _KycSlot.front => 'CNIC front',
      _KycSlot.back => 'CNIC back',
      _KycSlot.selfie => 'Selfie',
    };
  }

  Future<void> _pickSlot(_KycSlot slot) async {
    // Batch 8 (H-35, best reading): the SELFIE is camera-only —
    // a live selfie proves the person is really there, so the
    // gallery is not offered for it. Tapping the selfie tile
    // opens the camera straight away. (CNIC front/back still
    // offer camera + gallery.)
    final source = slot == _KycSlot.selfie
        ? ImageSource.camera
        : await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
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
              Text(_slotLabel(slot), style: ts(17, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 12),
              GradientButton(label: 'Take photo', icon: Icons.photo_camera_outlined, onTap: () => Navigator.of(sctx).pop(ImageSource.camera)),
              const SizedBox(height: 9),
              Pressable(
                onTap: () => Navigator.of(sctx).pop(ImageSource.gallery),
                child: Container(
                  height: 50,
                  decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.photo_library_outlined, size: 19, color: AppColors.primaryText),
                      const SizedBox(width: 8),
                      Text('Choose from gallery', style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 88);
      if (picked == null || !mounted) return;
      // Batch 5: crop IN-APP (same DP-crash fix as the profile
      // photo — the old external cropper could kill the app).
      // CNIC cards crop wide (8:5), selfies square.
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final isSelfie = slot == _KycSlot.selfie;
      final stored = await CropPhotoScreen.show(
        context,
        imageBytes: bytes,
        fileName: 'kyc_${slot.name}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        aspectRatio: isSelfie ? 1 : 8 / 5,
        withCircleUi: isSelfie,
      );
      if (stored == null || stored.isEmpty || !mounted) return;
      _setSlot(slot, stored);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not pick the photo. Please allow photo access and try again.');
    }
  }

  /// CNIC is 13 digits (XXXXX-XXXXXXX-X). Only digits are
  /// accepted; dashes are display-only.
  String? _validate() {
    final digits = _cnic.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 13) return 'Please enter your 13-digit CNIC number.';
    if (_frontPath == null) return 'Please add a photo of the CNIC front.';
    if (_backPath == null) return 'Please add a photo of the CNIC back.';
    if (_selfiePath == null) return 'Please add a selfie.';
    return null;
  }

  Future<void> _submit() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): identity documents are never uploaded
    // from a compromised device.
    if (!await SensitiveActionGate.requireSafe(context, action: 'KYC submission')) return;
    if (!mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final r = await ApiService.submitKyc(
      cnicNumber: _cnic.text,
      frontPath: _frontPath!,
      backPath: _backPath!,
      selfiePath: _selfiePath!,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (r.isError) {
      setState(() => _error = r.message);
      return;
    }
    showAppSnack(context, 'KYC submitted — an admin will verify it manually.');
  }

  void _simulateApproval() {
    // DEMO ONLY (no backend connected): lets the flow be
    // reviewed end to end. Labelled as such on the button.
    AppState.instance.applyKyc(status: KycStatus.approved);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('batch.kycTitle'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.kycStatus == KycStatus.approved) ...[
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE7F9EF)),
                            child: const Icon(Icons.verified_user_rounded, size: 36, color: Color(0xFF16A34A)),
                          ),
                          const SizedBox(height: 14),
                          Text('KYC verified', style: ts(18, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            'Your identity is verified. Withdrawals are unlocked.',
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                          if (s.kycCnicLast4 != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                              decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(10)),
                              child: Text('CNIC ${s.kycCnicMasked}', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ] else if (s.kycStatus == KycStatus.pending) ...[
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.goldTint),
                            child: Icon(Icons.hourglass_top_rounded, size: 34, color: AppColors.goldText),
                          ),
                          const SizedBox(height: 14),
                          Text('KYC under review', style: ts(18, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            'Your documents were submitted. An admin verifies them manually — withdrawals stay locked until then.',
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                          if (s.kycCnicLast4 != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                              decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(10)),
                              child: Text('CNIC ${s.kycCnicMasked}', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (!ApiConfig.isConfigured) ...[
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: _simulateApproval,
                      child: Text('DEMO: simulate admin verification (testing only)', style: ts(12.5, FontWeight.w700, AppColors.textMuted)),
                    ),
                  ],
                ] else ...[
                  if (s.kycStatus == KycStatus.rejected && s.kycRejectReason != null) ...[
                    FadeSlideIn(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                        decoration: BoxDecoration(color: AppColors.rose.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.rose.withValues(alpha: 0.35))),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, size: 17, color: AppColors.rose),
                            const SizedBox(width: 9),
                            Expanded(child: Text('KYC was rejected: ${s.kycRejectReason}', style: ts(12.5, FontWeight.w600, AppColors.rose, height: 1.4))),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  FadeSlideIn(
                    child: SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Verify your identity', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
                          const SizedBox(height: 6),
                          Text(
                            'Withdrawals need KYC. Enter your CNIC number and add clear photos — an admin checks them manually.',
                            style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _cnic,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(13)],
                            decoration: const InputDecoration(
                              labelText: 'CNIC number (13 digits)',
                              hintText: '3520212345678',
                              prefixIcon: Icon(Icons.badge_outlined, size: 20),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _photoTile(_KycSlot.front),
                          const SizedBox(height: 10),
                          _photoTile(_KycSlot.back),
                          const SizedBox(height: 10),
                          _photoTile(_KycSlot.selfie),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(Icons.error_outline, size: 15, color: AppColors.rose),
                                const SizedBox(width: 6),
                                Expanded(child: Text(_error!, style: ts(12.5, FontWeight.w600, AppColors.rose))),
                              ],
                            ),
                          ],
                          const SizedBox(height: 18),
                          GradientButton(label: 'Submit KYC', icon: Icons.verified_user_outlined, loading: _submitting, onTap: _submitting ? null : _submit),
                          const SizedBox(height: 10),
                          Text(
                            'Only the last 4 digits of your CNIC are kept on this device. Photos are sent to the server for admin review.',
                            style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _photoTile(_KycSlot slot) {
    final path = _slotPath(slot);
    return Pressable(
      onTap: () => _pickSlot(slot),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: path == null
                  ? Container(
                      width: 52,
                      height: 40,
                      color: AppColors.surface,
                      child: Icon(slot == _KycSlot.selfie ? Icons.face_rounded : Icons.credit_card_rounded, size: 22, color: AppColors.textMuted),
                    )
                  : Image.file(File(path), width: 52, height: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 52, height: 40, color: AppColors.surfaceAlt)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_slotLabel(slot), style: ts(13.5, FontWeight.w800, AppColors.textPrimary)),
                  // Batch 8 (H-35): the selfie is camera-only.
                  Text(
                    slot == _KycSlot.selfie
                        ? (path == null ? 'Take a live selfie with the camera' : 'Selfie added — tap to retake')
                        : (path == null ? 'Tap to add a photo' : 'Photo added — tap to change'),
                    style: ts(11.5, FontWeight.w500, AppColors.textMuted),
                  ),
                ],
              ),
            ),
            Icon(path == null ? Icons.add_a_photo_outlined : Icons.check_circle_rounded, size: 20, color: path == null ? AppColors.textMuted : AppColors.primary),
          ],
        ),
      ),
    );
  }
}
