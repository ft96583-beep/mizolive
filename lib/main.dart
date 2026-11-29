import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'services/local_files.dart';
import 'data/app_config.dart';
import 'services/api_service.dart';
import 'services/connectivity_service.dart';
import 'services/localization.dart';
import 'services/security.dart';
import 'theme/app_theme.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/main_shell.dart';

/// Mizo Live — app entry.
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
  await NotificationService.instance.load();
  // Batch 11 (APK hardening): restore the saved session token
  // from secure storage (never SharedPreferences) before the
  // first frame, so a signed-in user stays signed in.
  await ApiService.init();
  // Batch 4B (Boss: the app closed when adding a profile photo):
  // Android can kill the app while the gallery/cropper is in
  // front. Recover here, before the first frame.
  await _recoverAvatar();
  // Admin-managed config (reward amounts, seat bands, terms):
  // fetched once at startup when the backend is connected; the
  // app keeps its built-in defaults until then (video issue #24).
  final config = await ApiService.getAppConfig();
  if (config.isSuccess && config.data != null) {
    AppConfig.applyFromJson(config.data!);
  }
  runApp(const MizoLiveApp());
}

/// Recovers a profile photo that was picked when Android
/// killed the app (Batch 4B). Two sources, in order: the picker's
/// lost-data API (a pick that never returned) and the pending file
/// the photo flow copied into the app dir before cropping. Either
/// way the photo becomes the avatar instead of vanishing; a
/// cancelled crop clears the pending path, so it is never applied.
Future<void> _recoverAvatar() async {
  final s = AppState.instance;
  try {
    final lost = await ImagePicker().retrieveLostData();
    final file = lost.file;
    if (file != null) {
      final stored = await LocalFiles.copyToAppDir(File(file.path), LocalFiles.avatarFileName());
      await s.setAvatar(stored);
      return;
    }
  } catch (_) {
    // No lost pick — fall through to the pending-file check.
  }
  final pending = s.pendingAvatarPath;
  if (pending != null && pending.isNotEmpty) {
    if (await File(pending).exists()) {
      await s.setAvatar(pending);
    }
    s.clearPendingAvatar();
  }
}

class MizoLiveApp extends StatefulWidget {
  const MizoLiveApp({super.key});

  /// Batch 12 — global navigator key. Dialogs that must fire
  /// from outside any screen (e.g. the admin-block popup from
  /// ApiService.onAccountBlocked) use this context — the State's
  /// own context sits ABOVE MaterialApp, so it has no Navigator
  /// and showDialog would throw there.
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  State<MizoLiveApp> createState() => _MizoLiveAppState();
}

enum _Stage { splash, auth, profileSetup, onboarding, home }

class _MizoLiveAppState extends State<MizoLiveApp> with WidgetsBindingObserver {
  _Stage _stage = _Stage.splash;

  /// Batch 12 — admin block: once per app run (a second block
  /// signal while the popup is already up is ignored).
  bool _blockDialogShowing = false;
  bool _accountBlockHandled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Batch 11 (APK hardening): rooted-device check, once per
    // cold start. Advisory only — the app warns, it never locks
    // the user out. Normal phones see nothing at all.
    WidgetsBinding.instance.addPostFrameCallback((_) => _warnIfRooted());
    // Batch 12 — admin block: any server response that marks this
    // account blocked signs the user out at once + popup.
    ApiService.onAccountBlocked = _handleAccountBlocked;
    // Batch 12 — config auto-sync: internet wapas aate hi /config
    // dobara fetch ho (logo, banners, prices, gifts, payment
    // methods foran update hon — restart/update nahi chahiye).
    ConnectivityService.instance.onReconnected = () {
      unawaited(_resyncConfig());
    };
    ConnectivityService.instance.startListening();
    // Batch 12 — startup block check: signed-in session ke saath
    // app khule to foran server se status lo (demo mein /config
    // ka demo_account_blocked flag). Sign-in ke baad bhi yehi
    // check onSignedIn/onRegistered se chalta hai — warna block
    // kabhi pakra hi na jata (getMe app mein kahin aur call nahi
    // hota).
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAccountStatus());
  }

  /// Batch 12 — account status check (GET /users/me). Blocked
  /// ho to ApiService.onAccountBlocked chalta hai (sign-out +
  /// popup). Demo mein /config ka demo_account_blocked flag.
  void _checkAccountStatus() {
    if (AppState.instance.isSignedIn) unawaited(ApiService.getMe());
  }

  /// Batch 12 — /config dobara fetch + apply (reconnect par).
  /// Sirf tab jab backend connected hai; demo mein getAppConfig
  /// khaali {} deta hai aur kuch nahi badalta.
  Future<void> _resyncConfig() async {
    final config = await ApiService.getAppConfig();
    if (config.isSuccess && config.data != null) {
      AppConfig.applyFromJson(config.data!);
      AppState.instance.refreshRemoteConfig();
    }
    // Config ke saath aaya demo block flag bhi foran laagu ho.
    if (AppConfig.accountBlockedDemo) ApiService.onAccountBlocked?.call();
  }

  /// Batch 12 — admin ne account block kar diya: foran sign-out
  /// (token memory + secure storage dono se khatam), login screen
  /// par wapas, aur popup "Aap ka account block kar diya gaya
  /// hai". Popup navigator key se dikhta hai (State ka context
  /// MaterialApp se upar hai — wahan Navigator nahi hota).
  Future<void> _handleAccountBlocked() async {
    if (_blockDialogShowing || _accountBlockHandled) return;
    _blockDialogShowing = true;
    _accountBlockHandled = true;
    unawaited(ApiService.signOut());
    AppState.instance.clearSignedIn();
    AppState.instance.resetSession();
    if (mounted) setState(() => _stage = _Stage.auth);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final navContext = MizoLiveApp.navigatorKey.currentContext;
    if (navContext != null && mounted) {
      await showDialog<void>(
        context: navContext,
        barrierDismissible: false,
        builder: (dctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Account Block Hai', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: const Text(
            'Aap ka account admin ne block kar diya hai. Madad ke liye support se rabta karein.',
            style: TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dctx).pop(),
              child: const Text('Theek hai'),
            ),
          ],
        ),
      );
    }
    _blockDialogShowing = false;
  }

  Future<void> _warnIfRooted() async {
    if (!mounted) return;
    final rooted = await ScreenSecurity.isRooted();
    if (!rooted || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Security warning'),
        content: const Text(
          'This phone looks rooted. Rooted phones can expose app data to other apps. '
          'Avoid signing in on this device with an account that holds money, and never share your password or OTP with anyone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(),
            child: const Text('I understand'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Batch 3 (Boss: system wala): when the phone's theme flips,
  /// the app's palette flips with it — live, no restart.
  @override
  void didChangePlatformBrightness() {
    AppState.instance.setDarkMode(WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'Mizo Live',
          debugShowCheckedModeBanner: false,
          // Batch 12 — global navigator key (admin-block popup
          // jaise screen-bahar dialogs ke liye).
          navigatorKey: MizoLiveApp.navigatorKey,
          // Batch 2, system 6 — language applies immediately:
          // AppState notifies on setLanguage, this AnimatedBuilder
          // rebuilds MaterialApp with the new locale (no restart).
          // RTL languages (ur/ar/fa) flip direction automatically.
          locale: AppState.instance.appLocale,
          supportedLocales: AppLanguages.supportedLocales,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // Batch 3 (Boss: system wala): the theme follows the
          // phone — light phone = light app, dark phone = dark app.
          themeMode: ThemeMode.system,
          home: switch (_stage) {
            // Batch 3: a signed-in session survives restarts — after
            // the splash, a signed-in user goes straight to Home.
            _Stage.splash => SplashScreen(onFinished: () => setState(() => _stage = AppState.instance.isSignedIn ? _Stage.home : _Stage.auth)),
            _Stage.auth => LoginScreen(
                onSignedIn: () async {
                  await AppState.instance.markSignedIn();
                  if (mounted) setState(() => _stage = _Stage.home);
                  // Batch 12 — sign-in ke foran baad account status
                  // check (admin block foran pakra jaye).
                  _checkAccountStatus();
                },
                onRegistered: () async {
                  await AppState.instance.markSignedIn();
                  // Batch 5: new accounts set up their profile
                  // (photo + date of birth + gender, 15+ gate)
                  // before the category page.
                  if (mounted) setState(() => _stage = _Stage.profileSetup);
                  // Batch 12 — sign-in ke foran baad account status
                  // check (admin block foran pakra jaye).
                  _checkAccountStatus();
                },
              ),
            _Stage.profileSetup => ProfileSetupScreen(onDone: () => setState(() => _stage = _Stage.onboarding)),
            _Stage.onboarding => OnboardingScreen(onDone: () => setState(() => _stage = _Stage.home)),
            _Stage.home => MainShell(
                onLogout: () {
                  // Batch 11: sign out forgets the session token in
                  // memory AND in secure storage.
                  unawaited(ApiService.signOut());
                  AppState.instance.clearSignedIn();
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
