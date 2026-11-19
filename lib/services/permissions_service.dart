import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Result of a permission ask. [unavailable] means the platform
/// plugin could not answer at all (e.g. a test environment or an
/// unsupported platform) — flows then proceed, because on a real
/// Android device the plugin always answers and a real denial is
/// reported as [denied].
enum PermResult { granted, denied, unavailable }

/// All runtime-permission asks in one place (permission_handler).
///
/// Rules: asks happen exactly where the feature needs them —
/// gallery once on first launch (with a friendly explainer),
/// microphone for audio rooms, camera + microphone for video —
/// and a denial never blocks the rest of the app.
class PermissionsService {
  PermissionsService._();

  static Future<PermResult> _ask(List<Permission> permissions) async {
    try {
      // The timeout guards against a platform that never answers
      // (unsupported platform / hung plugin): the flow must go on.
      final statuses = await permissions.request().timeout(const Duration(seconds: 4));
      final allGranted = statuses.values.every((s) => s.isGranted || s.isLimited);
      return allGranted ? PermResult.granted : PermResult.denied;
    } catch (_) {
      return PermResult.unavailable;
    }
  }

  /// Microphone only (audio rooms).
  static Future<PermResult> microphone() => _ask([Permission.microphone]);

  /// Camera + microphone (video live).
  static Future<PermResult> cameraAndMicrophone() => _ask([Permission.camera, Permission.microphone]);

  /// Photos/gallery access for picking a profile picture.
  static Future<PermResult> photos() => _ask([Permission.photos]);

  /// First-launch gallery ask: a friendly in-app explainer sheet
  /// first, then the system permission dialog. Runs at most once
  /// per device (the asked flag persists), and never blocks use.
  static Future<void> maybeAskGalleryOnFirstLaunch(BuildContext context) async {
    final state = AppState.instance;
    if (state.galleryAsked) return;
    final allow = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 20),
              Container(
                width: 74,
                height: 74,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.primarySoft, border: Border.all(color: AppColors.primary.withValues(alpha: 0.14))),
                child: Icon(Icons.photo_library_rounded, size: 34, color: AppColors.primary),
              ),
              const SizedBox(height: 16),
              Text('Add your photo', textAlign: TextAlign.center, style: ts(17.5, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 7),
              Text(
                'Allow access to your photos so you can set a profile picture from your gallery. You can keep using Mizo Live either way.',
                textAlign: TextAlign.center,
                style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 18),
              GradientButton(label: 'Allow photo access', icon: Icons.check_rounded, onTap: () => Navigator.of(sctx).pop(true)),
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.of(sctx).pop(false), child: Text('Maybe later', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
            ],
          ),
        ),
      ),
    );
    // Asked once — whatever the answer (or a dismiss), do not nag again.
    state.markGalleryAsked();
    if (allow == true) {
      final result = await photos();
      if (result == PermResult.denied && context.mounted) {
        showAppSnack(context, 'Photo access is off. You can allow it later from your phone settings.');
      }
    }
  }
}
