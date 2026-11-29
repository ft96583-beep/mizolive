import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/catalog.dart';

import 'api_fake.dart';

import 'package:mizolive/screens/audio_room_screen.dart';
import 'package:mizolive/screens/chat_screen.dart';
import 'package:mizolive/screens/host_profile_screen.dart';
import 'package:mizolive/screens/live_room_screen.dart';
import 'package:mizolive/screens/login_screen.dart';
import 'package:mizolive/screens/main_shell.dart';
import 'package:mizolive/screens/onboarding_screen.dart';
import 'package:mizolive/screens/otp_screen.dart';
import 'package:mizolive/screens/rewards_screen.dart';
import 'package:mizolive/screens/search_screen.dart';
import 'package:mizolive/screens/premium_screen.dart';
import 'package:mizolive/screens/wallet_screen.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:mizolive/theme/app_theme.dart';

/// Layout safety net: every main screen is pumped at three real
/// phone sizes and must produce ZERO rendering exceptions (a
/// RenderFlex overflow is a rendering exception). Screens are fed
/// LOCALLY CONSTRUCTED fixtures — the app itself ships with empty
/// content collections.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sizes = [Size(360, 640), Size(390, 844), Size(430, 932)];

  const host = Host(
    id: 'hx1',
    name: 'Ayesha Khan',
    username: '@ayesha',
    level: 21,
    followers: 5200,
    seed: 3,
    country: 'PK',
    tagline: 'Music & evening chat',
    verified: true,
  );
  const roomVideo = LiveRoom(
    id: 'r1',
    host: host,
    title: 'Evening music & chat with everyone',
    category: 'Music',
    viewers: 1200,
    seed: 3,
  );
  const roomPk = LiveRoom(
    id: 'r2',
    host: host,
    title: 'PK battle night',
    category: 'PK',
    viewers: 800,
    seed: 5,
    isPk: true,
  );
  const roomAudio = LiveRoom(
    id: 'r3',
    host: host,
    title: 'Late night poetry',
    category: 'Audio',
    viewers: 300,
    seed: 1,
    isAudio: true,
  );

  final failures = <String>[];

  void drainExceptions(WidgetTester tester, String label) {
    Object? ex;
    while ((ex = tester.takeException()) != null) {
      failures.add('$label → $ex');
      // ignore: avoid_print
      print('$label → $ex');
    }
  }

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen,
    String label, {
    int settleMs = 700,
  }) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: screen));
    await tester.pump();
    await tester.pump(Duration(milliseconds: settleMs));
    await tester.pump();
    drainExceptions(tester, label);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    drainExceptions(tester, '$label (dispose)');
  }

  setUp(() {
    installTestDoubles();
    failures.clear();
    final s = AppState.instance;
    s.coins = 2450;
    s.diamonds = 120;
    s.isPremium = false;
    s.premiumPlanName = '';
    s.galleryAsked =
        true; // the first-launch explainer must not cover the shell here
    s.hasWelcomeThread = false;
    s.isNewAccount = false;
    s.checkInStreak = 0;
    s.lastCheckInDayKey = -1;
    s.lastStreakDayKey = -1;
  });

  tearDown(uninstallTestDoubles);

  for (final size in sizes) {
    testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Auth screens.
      await pumpScreen(
        tester,
        LoginScreen(onSignedIn: () {}, onRegistered: () {}),
        'login @$size',
      );
      await pumpScreen(
        tester,
        OtpScreen(target: 'test@example.com', onVerified: () {}),
        'otp @$size',
      );
      await pumpScreen(
        tester,
        OnboardingScreen(onDone: () {}),
        'onboarding @$size',
      );

      // Main shell + every bottom-nav tab.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MainShell(onLogout: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      drainExceptions(tester, 'shell/home @$size');

      Future<void> tapNav(String label) async {
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        drainExceptions(tester, 'shell/$label @$size');
      }

      await tapNav('Discover');
      await tester.tap(find.byIcon(Icons.videocam_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      drainExceptions(tester, 'shell/golive @$size');
      await tapNav('Chats');
      await tapNav('Profile');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));

      // Pushed screens, one by one.
      await pumpScreen(tester, const WalletScreen(), 'wallet @$size');
      await pumpScreen(tester, const PremiumScreen(), 'premium @$size');
      await pumpScreen(tester, const RewardsScreen(), 'rewards @$size');
      await pumpScreen(
        tester,
        const LiveRoomScreen(room: roomVideo),
        'liveroom(video) @$size',
        settleMs: 900,
      );
      await pumpScreen(
        tester,
        const LiveRoomScreen(room: roomPk),
        'liveroom(pk) @$size',
        settleMs: 900,
      );
      await pumpScreen(
        tester,
        const LiveRoomScreen(room: roomVideo, hostMode: true),
        'liveroom(host) @$size',
        settleMs: 900,
      );
      await pumpScreen(
        tester,
        const AudioRoomScreen(room: roomAudio),
        'audioroom @$size',
        settleMs: 900,
      );
      await pumpScreen(
        tester,
        HostProfileScreen(host: host, onOpenRoom: (_) {}, onMessage: (_) {}),
        'hostprofile @$size',
      );
      await pumpScreen(tester, const ChatScreen(peer: host), 'chat @$size');
      await pumpScreen(
        tester,
        SearchScreen(onOpenRoom: (_) {}, onOpenHost: (_) {}),
        'search @$size',
      );

      expect(
        failures,
        isEmpty,
        reason: '${failures.length} rendering exception(s) at $size',
      );
    });
  }
}
