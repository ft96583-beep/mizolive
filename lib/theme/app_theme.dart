import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Mizo Live design tokens — professional light AND dark themes.
///
/// Foundation: soft surfaces with real depth (layered soft shadows,
/// hairline borders). Colour language: deep emerald-teal is the
/// primary brand colour, gold/amber is reserved for coins and
/// Premium moments, Pak green marks LIVE, rose marks alerts.
/// No purple anywhere in the palette.
///
/// The surface/ink roles live in an [AppPalette] (light + dark).
/// [AppColors] exposes the ACTIVE palette through mutable statics so
/// every existing `AppColors.x` reference follows the theme mode;
/// brand colours and gradients stay const.
class AppPalette {
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primarySoft;

  /// Foreground emerald for text/icons on surfaces (deep in light
  /// mode, bright in dark mode so it stays readable).
  final Color primaryText;
  final Color goldTint;

  /// Foreground gold for text/icons on surfaces.
  final Color goldText;
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primarySoft,
    required this.primaryText,
    required this.goldTint,
    required this.goldText,
  });

  static const AppPalette light = AppPalette(
    bg: Color(0xFFF5F7F6),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEDF3F1),
    border: Color(0xFFE0E8E5),
    textPrimary: Color(0xFF12211D),
    textSecondary: Color(0xFF55645F),
    textMuted: Color(0xFF8A9894),
    primarySoft: Color(0xFFE1F2EB),
    primaryText: Color(0xFF07593F),
    goldTint: Color(0xFFFDF3D3),
    goldText: Color(0xFF9A6200),
  );

  static const AppPalette dark = AppPalette(
    bg: Color(0xFF0C1411),
    surface: Color(0xFF16211C),
    surfaceAlt: Color(0xFF1F2C26),
    border: Color(0xFF2B3B34),
    textPrimary: Color(0xFFF1F7F3),
    textSecondary: Color(0xFFB9C8C1),
    textMuted: Color(0xFF86978F),
    primarySoft: Color(0xFF123128),
    primaryText: Color(0xFF3ED3A3),
    goldTint: Color(0xFF3A3010),
    goldText: Color(0xFFF2C14E),
  );
}

class AppColors {
  // ---- Active palette roles (swapped by [usePalette]) ----
  static Color bg = AppPalette.light.bg;
  static Color surface = AppPalette.light.surface;
  static Color surfaceAlt = AppPalette.light.surfaceAlt;
  static Color surface2 = AppPalette.light.surfaceAlt;
  static Color border = AppPalette.light.border;
  static Color textPrimary = AppPalette.light.textPrimary;
  static Color textSecondary = AppPalette.light.textSecondary;
  static Color textMuted = AppPalette.light.textMuted;
  static Color primarySoft = AppPalette.light.primarySoft;
  static Color primaryText = AppPalette.light.primaryText;
  static Color goldTint = AppPalette.light.goldTint;
  static Color goldText = AppPalette.light.goldText;

  static AppPalette palette = AppPalette.light;
  static bool dark = false;

  /// Points every palette role at [p]. Called by AppState when the
  /// theme mode changes (and once at startup from saved prefs).
  static void usePalette(AppPalette p) {
    palette = p;
    dark = p == AppPalette.dark;
    bg = p.bg;
    surface = p.surface;
    surfaceAlt = p.surfaceAlt;
    surface2 = p.surfaceAlt;
    border = p.border;
    textPrimary = p.textPrimary;
    textSecondary = p.textSecondary;
    textMuted = p.textMuted;
    primarySoft = p.primarySoft;
    primaryText = p.primaryText;
    goldTint = p.goldTint;
    goldText = p.goldText;
  }

  // ---- Brand constants (same in both modes) ----
  static const Color bgDeep = Color(0xFF0A2420); // media/preview scrims only
  static const Color glassBorder = Color(0x2EFFFFFF); // on media covers
  static const Color glass = Color(0x14FFFFFF); // on media covers
  static const Color onMediaMuted = Color(0xFFC6D2CE); // muted text on covers

  // Brand: emerald-teal primary
  static const Color primary = Color(0xFF0B7A5C);
  static const Color primaryDeep = Color(0xFF07593F);
  static const Color primaryBright = Color(0xFF0FA47A);

  // Live / success green
  static const Color pakGreen = Color(0xFF00B34D);
  static const Color pakGreenDeep = Color(0xFF007A3D);

  // Gold — coins, Premium
  static const Color gold = Color(0xFFF5B301);
  static const Color goldDeep = Color(0xFF9A6200);
  static const Color goldSoft = Color(0xFFFFD34D);

  /// Dark ink used ON gold gradients (both modes).
  static const Color premiumInk = Color(0xFF4A2E00);

  // Accents
  static const Color sky = Color(0xFF0284C7);
  static const Color teal = Color(0xFF0D9488);
  static const Color coral = Color(0xFFFF8A5B);
  static const Color rose = Color(0xFFE5484D);
  static const Color pink = Color(0xFFEC4899);
  static const Color blue = Color(0xFF2563EB);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryBright, primaryDeep],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient liveGradient = LinearGradient(
    colors: [pakGreen, pakGreenDeep],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient giftGradient = LinearGradient(
    colors: [coral, rose],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient goldGradient = LinearGradient(
    colors: [goldSoft, gold, Color(0xFFC07F00)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient greenGradient = LinearGradient(
    colors: [pakGreen, pakGreenDeep],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Deep emerald premium gradient — Premium / balance hero cards.
  static const LinearGradient premiumGradient = LinearGradient(
    colors: [Color(0xFF0E4A3A), Color(0xFF07231C)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Palettes used to generate per-room animated covers.
  /// Emerald, ocean, amber, rose, gold — deliberately purple-free.
  static const List<List<Color>> coverPalettes = [
    [Color(0xFF0FA47A), Color(0xFF0B5563)],
    [Color(0xFFF59E0B), Color(0xFFEA580C)],
    [Color(0xFF0EA5C6), Color(0xFF075985)],
    [Color(0xFF00B34D), Color(0xFF065F46)],
    [Color(0xFFFB7185), Color(0xFFBE123C)],
    [Color(0xFF2DD4BF), Color(0xFF0F766E)],
    [Color(0xFF3B82F6), Color(0xFF1E40AF)],
    [Color(0xFFF5B301), Color(0xFFB45309)],
  ];

  static List<Color> paletteFor(int seed) =>
      coverPalettes[seed.abs() % coverPalettes.length];
}

/// Shared soft elevation for cards.
class AppShadows {
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0D12211D), blurRadius: 10, offset: Offset(0, 3)),
    BoxShadow(color: Color(0x0A12211D), blurRadius: 24, offset: Offset(0, 10)),
  ];
  static const List<BoxShadow> raised = [
    BoxShadow(color: Color(0x1412211D), blurRadius: 16, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x0D12211D), blurRadius: 32, offset: Offset(0, 14)),
  ];
}

/// One motion language for the whole app (skill rule: shared tokens,
/// exit faster than enter, transform/opacity only).
class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration med = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
}

/// Page transition: content slides in from the right with a fade;
/// reverse is shorter than forward (exit faster than enter).
class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: AppMotion.enter, reverseCurve: AppMotion.exit);
    return FadeTransition(
      // Batch 4 (video): the route faded in from 0.4, so the old
      // screen showed through the new one (ghost text over text).
      // The route is opaque now — only the small slide remains.
      opacity: Tween<double>(begin: 1.0, end: 1).animate(curved),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.06, 0), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}

class AppTheme {
  static ThemeData get light => _build(AppPalette.light, Brightness.light);
  static ThemeData get dark => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final base = brightness == Brightness.dark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
    final inputBorder = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(16)),
      borderSide: BorderSide(color: p.border),
    );
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: brightness,
        primary: AppColors.primary,
        secondary: AppColors.gold,
        surface: p.surface,
        onSurface: p.textPrimary,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: p.textPrimary,
        displayColor: p.textPrimary,
        fontFamily: 'Roboto',
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.textPrimary,
        iconTheme: IconThemeData(color: p.textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          borderSide: BorderSide(color: AppColors.primary, width: 1.6),
        ),
        hintStyle: TextStyle(color: p.textMuted, fontWeight: FontWeight.w500),
        labelStyle: TextStyle(color: p.textSecondary, fontWeight: FontWeight.w600),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.primary : Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? p.primarySoft : p.border,
        ),
        trackOutlineColor: WidgetStatePropertyAll(p.border),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF123C33),
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerColor: p.border,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeSlidePageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}

TextStyle ts(double size, FontWeight weight, Color color, {double? height, double spacing = 0}) {
  return TextStyle(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: spacing);
}
