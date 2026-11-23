import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'common.dart';

/// Shared camera/beauty effects pipeline (Batch 8 — Hamza video #6,
/// H-05 camera + H-07 live).
///
/// What this IS: a real, adjustable colour pipeline applied to the
/// camera preview with [ColorFiltered] — brightness, contrast,
/// saturation and warmth matrices, composed per effect, with a
/// 0–100% intensity slider. "Smooth" (the beauty preset) brightens,
/// softens contrast and warms the image, plus a faint white veil
/// that reads as skin smoothing on the preview.
///
/// What this is NOT: per-face skin tracking. A true face-tracking
/// beauty engine (landmark-based skin smoothing) needs a native
/// ML SDK the app does not bundle, and the saved photo/video is
/// still the raw camera image — baking a matrix into a JPEG needs
/// an image pipeline the app does not have yet. The effects sheet
/// says "Preview" so nobody mistakes the preview for the file.
class CameraEffect {
  final String name;
  final String hint;
  final Color swatch;
  final bool isBeauty;
  final List<double> _base; // 4x5 colour matrix at intensity 1.0

  const CameraEffect({
    required this.name,
    required this.hint,
    required this.swatch,
    required List<double> base,
    this.isBeauty = false,
  }) : _base = base;

  bool get isNatural {
    for (var i = 0; i < 20; i++) {
      if (_base[i] != _identity[i]) return false;
    }
    return true;
  }

  /// Matrix at [intensity] (0..1) — lerped toward identity.
  List<double> matrixAt(double intensity) {
    final t = intensity.clamp(0.0, 1.0);
    if (t >= 1.0) return List<double>.from(_base);
    final id = _identity;
    return List<double>.generate(20, (i) => id[i] + (_base[i] - id[i]) * t);
  }
}

const List<double> _identity = [
  1, 0, 0, 0, 0,
  0, 1, 0, 0, 0,
  0, 0, 1, 0, 0,
  0, 0, 0, 1, 0,
];

List<double> _mul(List<double> a, List<double> b) {
  // 4x5 colour-matrix multiply: apply b first, then a.
  final r = List<double>.filled(20, 0);
  for (var row = 0; row < 4; row++) {
    for (var col = 0; col < 5; col++) {
      var v = 0.0;
      for (var k = 0; k < 4; k++) {
        v += a[row * 5 + k] * b[k * 5 + col];
      }
      if (col == 4) v += a[row * 5 + 4];
      r[row * 5 + col] = v;
    }
  }
  return r;
}

List<double> _brightness(double b) {
  final o = b * 255;
  return [1, 0, 0, 0, o, 0, 1, 0, 0, o, 0, 0, 1, 0, o, 0, 0, 0, 1, 0];
}

List<double> _contrast(double c) {
  final o = 128 * (1 - c);
  return [c, 0, 0, 0, o, 0, c, 0, 0, o, 0, 0, c, 0, o, 0, 0, 0, 1, 0];
}

List<double> _saturation(double s) {
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  final a = lr + (1 - lr) * s, b = lg * (1 - s), c = lb * (1 - s);
  final d = lr * (1 - s), e = lg + (1 - lg) * s, f = lb * (1 - s);
  final g = lr * (1 - s), h = lg * (1 - s), i = lb + (1 - lb) * s;
  return [a, b, c, 0, 0, d, e, f, 0, 0, g, h, i, 0, 0, 0, 0, 0, 1, 0];
}

List<double> _warmth(double w) {
  final r = 1 + 0.15 * w, b = 1 - 0.15 * w;
  return [r, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, 1, 0];
}

List<double> _compose(List<List<double>> stages) {
  var out = _identity;
  for (final stage in stages) {
    out = _mul(stage, out);
  }
  return out;
}

class CameraEffects {
  CameraEffects._();

  /// The effect set, shared by the camera, Go Live preview and the
  /// live room. Replaces the old 5 tint overlays everywhere.
  static final List<CameraEffect> all = [
    CameraEffect(
      name: 'Natural',
      hint: 'No effect',
      swatch: Colors.transparent,
      base: _identity,
    ),
    CameraEffect(
      name: 'Smooth',
      hint: 'Beauty — soft, bright skin',
      swatch: const Color(0xFFFFD9C0),
      isBeauty: true,
      base: _compose([
        _saturation(0.95),
        _contrast(0.92),
        _brightness(0.10),
        _warmth(0.06),
      ]),
    ),
    CameraEffect(
      name: 'Bright',
      hint: 'Lifts the light',
      swatch: const Color(0xFFFFF3B0),
      base: _compose([_brightness(0.18), _contrast(1.05)]),
    ),
    CameraEffect(
      name: 'Warm',
      hint: 'Golden-hour warmth',
      swatch: const Color(0xFFFF9E57),
      base: _compose([_saturation(1.05), _warmth(0.25)]),
    ),
    CameraEffect(
      name: 'Golden',
      hint: 'Rich golden glow',
      swatch: const Color(0xFFF5B301),
      base: _compose([
        _saturation(1.10),
        _brightness(0.08),
        _warmth(0.35),
      ]),
    ),
    CameraEffect(
      name: 'Fresh',
      hint: 'Clean, vivid greens',
      swatch: const Color(0xFF00B34D),
      base: _compose([_saturation(1.15), _brightness(0.05), _warmth(-0.08)]),
    ),
    CameraEffect(
      name: 'Cool',
      hint: 'Crisp blue light',
      swatch: const Color(0xFF0EA5C6),
      base: _compose([_brightness(0.03), _warmth(-0.25)]),
    ),
    CameraEffect(
      name: 'Vivid',
      hint: 'Punchy colour',
      swatch: const Color(0xFFEC4899),
      base: _compose([_saturation(1.35), _contrast(1.08)]),
    ),
  ];

  /// Wraps [child] (a camera preview or cover) in the effect.
  /// Natural at any intensity is a pass-through.
  static Widget apply({
    required Widget child,
    required CameraEffect effect,
    double intensity = 1.0,
  }) {
    if (effect.isNatural) return child;
    final filtered = ColorFiltered(
      colorFilter: ColorFilter.matrix(effect.matrixAt(intensity)),
      child: child,
    );
    if (!effect.isBeauty) return filtered;
    // Beauty veil — a faint white soft-light layer that reads as
    // skin smoothing on the preview.
    return Stack(
      fit: StackFit.expand,
      children: [
        filtered,
        Positioned.fill(
          child: IgnorePointer(
            child: Container(
              color: Colors.white.withValues(alpha: 0.05 * intensity.clamp(0.0, 1.0)),
            ),
          ),
        ),
      ],
    );
  }

  /// Effects bottom sheet: effect circles + intensity slider.
  /// [onChanged] fires with the new (index, intensity) on every
  /// tap/drag — the caller owns the state and rebuilds the preview.
  static Future<void> showSheet(
    BuildContext context, {
    required int selected,
    required double intensity,
    required void Function(int index, double intensity) onChanged,
  }) {
    var index = selected;
    var level = intensity;
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => StatefulBuilder(
        builder: (sctx, setSheetState) => Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Effects (preview)', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  'Working effects — they change the preview live. The saved photo/video is the raw camera image.',
                  style: ts(12, FontWeight.w500, AppColors.textMuted, height: 1.4),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: all.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final e = all[i];
                      final sel = i == index;
                      return Pressable(
                        onTap: () {
                          setSheetState(() => index = i);
                          onChanged(i, level);
                        },
                        child: Column(
                          children: [
                            AnimatedContainer(
                              duration: AppMotion.fast,
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [e.swatch == Colors.transparent ? AppColors.surfaceAlt : e.swatch, e.swatch == Colors.transparent ? AppColors.surface : e.swatch.withValues(alpha: 0.55)],
                                ),
                                border: Border.all(
                                  color: sel ? AppColors.primary : Colors.white,
                                  width: sel ? 2.6 : 1.4,
                                ),
                                boxShadow: AppShadows.card,
                              ),
                              child: e.name == 'Natural'
                                  ? Icon(Icons.block_rounded, size: 18, color: AppColors.textMuted)
                                  : e.isBeauty
                                      ? const Icon(Icons.face_retouching_natural_rounded, size: 20, color: Colors.white)
                                      : null,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              e.name,
                              style: ts(10.5, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textMuted),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('Intensity', style: ts(12.5, FontWeight.w800, AppColors.textSecondary)),
                    Expanded(
                      child: Slider(
                        value: level,
                        min: 0,
                        max: 1,
                        divisions: 20,
                        activeColor: AppColors.primary,
                        onChanged: (v) {
                          setSheetState(() => level = v);
                          onChanged(index, v);
                        },
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${(level * 100).round()}%',
                        style: ts(12, FontWeight.w800, AppColors.primaryText),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
                Text(
                  all[index].hint,
                  style: ts(11.5, FontWeight.w600, AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
