import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:image_picker/image_picker.dart';
import 'services/local_files.dart';
import 'widgets/common.dart';
import 'data/app_config.dart';
import 'services/api_service.dart';
import 'services/connectivity_service.dart';
import 'services/localization.dart';
import 'services/push_service.dart';
import 'services/security.dart';
import 'theme/app_theme.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'screens/audio_room_screen.dart';
import 'screens/live_room_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/main_shell.dart';
import 'screens/posts_feed_screen.dart';

/// Mizo Live — app entry.
/// Flow: Splash → Login → (Register, via the link on Login) →
/// quick setup for new accounts → Home. Signing out returns to
/// Login. All data flows through services/api_service.dart; the
/// app goes fully live by setting ApiConfig.baseUrl (and payment
/// keys) — no other change is needed.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Global error nets: a stray error must be logged, never kill the
  // app silently. (Plug Crashlytics/Sentry in here later.)
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught error: $error\n$stack');
    return true;
  };
  // Device-local preferences (theme mode, avatar, one-time flags)
  // load before the first frame so there is no light-flash for
  // dark-mode users.
  await AppState.instance.loadPrefs();
  await NotificationService.instance.load();
  // FCM push (2026-11-29 §11): Firebase first — PushService.init
  // needs it. Guarded: a Firebase problem must never stop the
  // app from starting; push is best-effort.
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  // Batch 11 (APK hardening): restore the saved session token
  // from secure storage (never SharedPreferences) before the
  // first frame, so a signed-in user stays signed in.
  await ApiService.init();
  // FCM push (§11): register the device token (only while signed
  // in — otherwise PushService remembers it until sign-in) and
  // subscribe to foreground messages, taps and token refreshes.
  await PushService.instance.init();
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
    if (!AppConfig.supportedLocales.contains(AppState.instance.languageCode)) {
      AppState.instance.setLanguage(AppConfig.defaultLocale);
    }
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

enum _Stage { splash, auth, profileSetup, onboarding, home, maintenance }

class _MizoLiveAppState extends State<MizoLiveApp> with WidgetsBindingObserver {
  _Stage _stage = _Stage.splash;

  /// Startup-enforcement dialogs, once per app run.
  bool _startupChecksDone = false;

  /// Forced-update dialog: once per app run (a second signal while
  /// the popup is already up is ignored). The running version is
  /// ApiService.appVersion — the single source of truth, compared
  /// against the admin's min_app_version from /config.
  bool _forceDialogShowing = false;

  /// FCM push tap (§11): a room id / notifications request that
  /// arrived before the home stage existed (terminated launch).
  /// Drained once home is showing (see [_openPendingPush]).
  String? _pendingPushRoomId;
  bool _pendingPushOpenNotifications = false;

  /// Batch 12 — admin block: once per app run (a second block
  /// signal while the popup is already up is ignored).
  bool _blockDialogShowing = false;
  bool _accountBlockHandled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // FCM push tap (§11): route a tapped push. Home already
    // showing → open at once; otherwise remember it and open
    // once the home stage is reached ([_openPendingPush]).
    PushService.instance.onOpenLiveRoom = (roomId) {
      if (_stage == _Stage.home) {
        unawaited(_openLiveRoomFromPush(roomId));
      } else {
        _pendingPushRoomId = roomId;
      }
    };
    PushService.instance.onOpenNotifications = () {
      if (_stage == _Stage.home) {
        _openNotificationsFromPush();
      } else {
        _pendingPushOpenNotifications = true;
      }
    };
    // Terminated launch via a push tap: the tap arrived before
    // this shell existed — PushService kept it pending.
    _pendingPushRoomId = PushService.instance.takePendingLiveRoomId();
    _pendingPushOpenNotifications =
        PushService.instance.takePendingOpenNotifications();
    // Batch 11 (APK hardening): rooted-device check, once per
    // cold start. Advisory only — the app warns, it never locks
    // the user out. Normal phones see nothing at all.
    WidgetsBinding.instance.addPostFrameCallback((_) => _warnIfRooted());
    // Batch 12 — admin block: any server response that marks this
    // account blocked signs the user out at once + popup.
    ApiService.onAccountBlocked = _handleAccountBlocked;
    ApiService.onSessionExpired = _handleSessionExpired;
    // Forced update: the server gate (HTTP 426 / error_code
    // 'app_update_required') refused this build — show the same
    // non-dismissible update dialog as the startup check.
    ApiService.onUpdateRequired = _handleUpdateRequired;
    // Batch 12 — config auto-sync: internet wapas aate hi /config
    // dobara fetch ho (logo, banners, prices, gifts, payment
    // methods foran update hon — restart/update nahi chahiye).
    ConnectivityService.instance.onReconnected = () {
      unawaited(_resyncConfig());
    };
    ConnectivityService.instance.startListening();
    // Batch 12 — startup block check: signed-in session ke saath
    // app khule to foran server se status lo. Sign-in ke baad bhi
    // yehi check onSignedIn/onRegistered se chalta hai — warna
    // block kabhi pakra hi na jata (getMe app mein kahin aur call
    // nahi hota).
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAccountStatus());
    if (AppState.instance.isSignedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(PushService.instance.registerPendingToken()));
    }
    // Agency + payout wiring (2026-11-29): startup enforcement
    // from the admin's /config — maintenance mode, force-update,
    // update notice and the one-time home popup.
    WidgetsBinding.instance.addPostFrameCallback((_) => _enforceStartupConfig());
  }

  /// Compares dotted versions ('1.2.0' vs '1.10.0'): < 0 when
  /// [a] is older than [b], 0 when equal, > 0 when newer.
  /// Non-numeric parts compare as 0.
  static int _compareVersions(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
    final n = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < n; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  /// The non-dismissible force-update dialog: no 'Later', no
  /// backdrop dismiss, one button — 'Update now' — that opens the
  /// update URL through the central allowlist (SafeLinks). Shown
  /// from the startup check, the resume re-check and the server
  /// gate (426). The dialog never pops on its own: an old build
  /// cannot be used again until it is updated.
  Future<void> _showForceUpdateDialog(String minVersion) async {
    if (_forceDialogShowing || !mounted) return;
    _forceDialogShowing = true;
    final url = AppConfig.forceUpdateUrl.isNotEmpty
        ? AppConfig.forceUpdateUrl
        : AppConfig.apkUrl;
    final navContext = MizoLiveApp.navigatorKey.currentContext;
    final ctx = navContext ?? context;
    await showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Update required', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Text(
          minVersion.isNotEmpty
              ? 'Mizo Live $minVersion is required to keep using the app. Please update to continue.'
              : 'A newer Mizo Live is required to keep using the app. Please update to continue.',
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              if (url.isNotEmpty) {
                // Always go through the central allowlist (SafeLinks).
                await SafeLinks.openSafeLink(ctx, url);
              }
            },
            child: const Text('Update now'),
          ),
        ],
      ),
    );
    _forceDialogShowing = false;
  }

  /// Startup enforcement, once per cold start, from the config
  /// main() already fetched: maintenance closes the app, and a
  /// min_app_version above the running version forces an update.
  /// There is NO dismissible update notice any more — every newer
  /// version is forced through min_app_version, so 'Later' cannot
  /// exist anywhere in the app.
  Future<void> _enforceStartupConfig() async {
    if (_startupChecksDone || !mounted) return;
    _startupChecksDone = true;
    if (AppConfig.maintenanceMode) {
      setState(() => _stage = _Stage.maintenance);
      return;
    }
    final minVersion = AppConfig.minAppVersion;
    if (minVersion.isNotEmpty && _compareVersions(ApiService.appVersion, minVersion) < 0) {
      await _showForceUpdateDialog(minVersion);
      return;
    }
  }

  /// Resume re-check: the admin may have forced a new version while
  /// this old build sat in the background. Re-fetch /config on
  /// every foreground return and block at once — no restart needed.
  /// Maintenance flips the stage; a forced version shows the same
  /// non-dismissible dialog as the startup check.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_recheckForceUpdate());
    }
  }

  Future<void> _recheckForceUpdate() async {
    if (!mounted || _forceDialogShowing) return;
    final config = await ApiService.getAppConfig();
    if (config.isSuccess && config.data != null) {
      AppConfig.applyFromJson(config.data!);
    }
    if (!mounted || _forceDialogShowing) return;
    if (AppConfig.maintenanceMode) {
      if (_stage != _Stage.maintenance) setState(() => _stage = _Stage.maintenance);
      return;
    }
    final minVersion = AppConfig.minAppVersion;
    if (minVersion.isNotEmpty &&
        _compareVersions(ApiService.appVersion, minVersion) < 0) {
      await _showForceUpdateDialog(minVersion);
    }
  }

  /// Server gate (HTTP 426 / error_code 'app_update_required'): an
  /// API call was refused because this build is below the admin's
  /// min_app_version. Re-fetch /config for the fresh min, then
  /// block with the same non-dismissible dialog. When /config gives
  /// no min (stale cache), still block — the gate already refused
  /// this build, so the version is too old whatever the cache says.
  Future<void> _handleUpdateRequired() async {
    if (_forceDialogShowing) return;
    final config = await ApiService.getAppConfig();
    if (config.isSuccess && config.data != null) {
      AppConfig.applyFromJson(config.data!);
    }
    if (!mounted || _forceDialogShowing) return;
    final minVersion = AppConfig.minAppVersion;
    if (minVersion.isEmpty ||
        _compareVersions(ApiService.appVersion, minVersion) < 0) {
      await _showForceUpdateDialog(minVersion);
    }
  }

  /// Maintenance over: re-fetch /config; if the admin lifted
  /// maintenance, go back to the normal flow.
  Future<void> _retryAfterMaintenance() async {
    final config = await ApiService.getAppConfig();
    if (config.isSuccess && config.data != null) {
      AppConfig.applyFromJson(config.data!);
    }
    if (!mounted) return;
    if (!AppConfig.maintenanceMode) {
      _startupChecksDone = false;
      setState(() => _stage = _Stage.splash);
      WidgetsBinding.instance.addPostFrameCallback((_) => _enforceStartupConfig());
    } else {
      setState(() {});
    }
  }

  /// Batch 12 — account status check (GET /users/me). Blocked
  /// ho to ApiService.onAccountBlocked chalta hai (sign-out +
  /// popup).
  void _checkAccountStatus() {
    if (AppState.instance.isSignedIn) unawaited(ApiService.getMe());
  }

  /// FCM push tap (§11): open the live room a push pointed at.
  /// The room may have ended by the time the user taps — then
  /// nothing opens (the notification itself already landed in
  /// the Notifications centre).
  Future<void> _openLiveRoomFromPush(String roomId) async {
    final r = await ApiService.getRoom(roomId);
    final room = r.data;
    if (room == null || !mounted) return;
    final ctx = MizoLiveApp.navigatorKey.currentContext;
    if (ctx == null) return;
    Navigator.of(ctx).push(
      MaterialPageRoute<void>(
        builder: (_) => room.isAudio
            ? AudioRoomScreen(room: room)
            : LiveRoomScreen(room: room),
      ),
    );
  }

  /// FCM push tap (§11): open the Notifications screen.
  void _openNotificationsFromPush() {
    final ctx = MizoLiveApp.navigatorKey.currentContext;
    if (ctx == null || !mounted) return;
    Navigator.of(ctx).push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationsScreen(),
      ),
    );
  }

  /// FCM push tap (§11): drain a tap that arrived before home
  /// was showing (terminated launch). Called on every transition
  /// into the home stage.
  void _openPendingPush() {
    final roomId = _pendingPushRoomId;
    _pendingPushRoomId = null;
    if (roomId != null && roomId.isNotEmpty) {
      unawaited(_openLiveRoomFromPush(roomId));
      return;
    }
    if (_pendingPushOpenNotifications) {
      _pendingPushOpenNotifications = false;
      _openNotificationsFromPush();
    }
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
    // Maintenance can switch on/off while the app runs: the
    // admin's flag wins over whatever stage we are on.
    if (mounted) {
      if (AppConfig.maintenanceMode && _stage != _Stage.maintenance) {
        setState(() => _stage = _Stage.maintenance);
      } else if (!AppConfig.maintenanceMode && _stage == _Stage.maintenance) {
        _startupChecksDone = false;
        setState(() => _stage = _Stage.splash);
      }
    }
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

  /// 401 from the server on a signed-in call: the saved token is
  /// no longer valid. Sign out and show the login screen.
  void _handleSessionExpired() {
    if (!AppState.instance.isSignedIn) return;
    unawaited(ApiService.signOut());
    AppState.instance.clearSignedIn();
    AppState.instance.resetSession();
    if (mounted) setState(() => _stage = _Stage.auth);
    final c = MizoLiveApp.navigatorKey.currentContext;
    if (c != null && c.mounted) {
      ScaffoldMessenger.maybeOf(c)?.showSnackBar(
        const SnackBar(content: Text('Session expired. Please sign in again.')),
      );
    }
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
          // App Links: a share link (/p/ post, /u/ profile,
          // /r/ referral, /room/ live room) opens IN the app.
          // /p/ lands on the posts feed; the others open the
          // app home (profile/room deep targets resolve after
          // sign-in from the same link data).
          onGenerateRoute: (settings) {
            final path = settings.name ?? '';
            if (path.startsWith('/p/')) {
              return MaterialPageRoute<void>(
                builder: (_) => const PostsFeedScreen(),
                settings: settings,
              );
            }
            return null;
          },
          home: switch (_stage) {
            // Batch 3: a signed-in session survives restarts — after
            // the splash, a signed-in user goes straight to Home.
            _Stage.splash => SplashScreen(onFinished: () {
                  setState(() => _stage = AppState.instance.isSignedIn ? _Stage.home : _Stage.auth);
                  if (_stage == _Stage.home) _openPendingPush();
                }),
            _Stage.maintenance => Scaffold(
                backgroundColor: AppColors.bg,
                body: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(22)),
                            child: Icon(Icons.construction_rounded, size: 34, color: AppColors.goldText),
                          ),
                          const SizedBox(height: 18),
                          Text('Under maintenance', style: ts(20, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          Text(
                            'Mizo Live is down for maintenance right now. Please check back in a little while — your account and balance are safe.',
                            style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          GradientButton(label: 'Try again', onTap: _retryAfterMaintenance),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            _Stage.auth => LoginScreen(
                onSignedIn: () async {
                  await AppState.instance.markSignedIn();
                  if (mounted) setState(() => _stage = _Stage.home);
                  // FCM push (§11): a token fetched while signed
                  // out registers now.
                  unawaited(PushService.instance.registerPendingToken());
                  if (_stage == _Stage.home) _openPendingPush();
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
                  // FCM push (§11): a token fetched while signed
                  // out registers now.
                  unawaited(PushService.instance.registerPendingToken());
                  // Batch 12 — sign-in ke foran baad account status
                  // check (admin block foran pakra jaye).
                  _checkAccountStatus();
                },
              ),
            _Stage.profileSetup => ProfileSetupScreen(onDone: () => setState(() => _stage = _Stage.onboarding)),
            _Stage.onboarding => OnboardingScreen(onDone: () {
                  setState(() => _stage = _Stage.home);
                  _openPendingPush();
                }),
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
