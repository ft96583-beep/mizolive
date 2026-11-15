import 'package:flutter/material.dart';
import 'data/app_config.dart';
import 'services/api_service.dart';
import 'services/localization.dart';
import 'theme/app_theme.dart';
import 'state/app_state.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/main_shell.dart';

/// Pak Live — app entry.
/// Flow: Splash → Login → (Register, via the link on Login) →
/// quick setup for new accounts → Home. Signing out returns to
/// Login. All data flows through services/api_service.dart; the
/// app goes fully live by setting ApiConfig.baseUrl (and payment
/// keys) — no other change is needed.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Device-local preferences (theme mode, avatar, one-time flags)
  // load before the first frame so there is no light-flash for
  // dark-mode users.
  await AppState.instance.loadPrefs();
  // Admin-managed config (reward amounts, seat bands, terms):
  // fetched once at startup when the backend is connected; the
  // app keeps its built-in defaults until then (video issue #24).
  final config = await ApiService.getAppConfig();
  if (config.isSuccess && config.data != null) {
    AppConfig.applyFromJson(config.data!);
  }
  runApp(const PakLiveApp());
}

class PakLiveApp extends StatefulWidget {
  const PakLiveApp({super.key});

  @override
  State<PakLiveApp> createState() => _PakLiveAppState();
}

enum _Stage { splash, auth, onboarding, home }

class _PakLiveAppState extends State<PakLiveApp> {
  _Stage _stage = _Stage.splash;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        final dark = AppState.instance.darkMode;
        return MaterialApp(
          title: 'Pak Live',
          debugShowCheckedModeBanner: false,
          // Batch 2, system 6 — language applies immediately:
          // AppState notifies on setLanguage, this AnimatedBuilder
          // rebuilds MaterialApp with the new locale (no restart).
          // RTL languages (ur/ar/fa) flip direction automatically.
          locale: AppState.instance.appLocale,
          supportedLocales: AppLanguages.supportedLocales,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: switch (_stage) {
            _Stage.splash => SplashScreen(onFinished: () => setState(() => _stage = _Stage.auth)),
            _Stage.auth => LoginScreen(
                onSignedIn: () => setState(() => _stage = _Stage.home),
                onRegistered: () => setState(() => _stage = _Stage.onboarding),
              ),
            _Stage.onboarding => OnboardingScreen(onDone: () => setState(() => _stage = _Stage.home)),
            _Stage.home => MainShell(
                onLogout: () {
                  AppState.instance.resetSession();
                  setState(() => _stage = _Stage.auth);
                },
              ),
          },
        );
      },
    );
  }
}
