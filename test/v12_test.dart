import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/catalog.dart';
import 'package:mizolive/main.dart';

import 'api_fake.dart';

import 'package:mizolive/screens/audio_room_screen.dart';
import 'package:mizolive/screens/live_room_screen.dart';
import 'package:mizolive/screens/register_screen.dart';
import 'package:mizolive/screens/system_chat_screen.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:mizolive/state/room_controller.dart';
import 'package:mizolive/theme/app_theme.dart';
import 'package:mizolive/widgets/seat_widgets.dart';

/// v1.2 upgrade coverage:
///  • the word "VIP" is gone from user-visible text (login + home),
///  • the splash fits a small 360×640 screen without overflow,
///  • registration ends with a pinned Mizo Live Team welcome
///    conversation in Chats (read-only instructions view),
///  • the Settings dark-mode toggle flips MaterialApp.themeMode
///    and the active palette,
///  • the register email field sits ABOVE the username field,
///    with an optional referral code field (video issues #2, #4:
///    the Phone/Email switch and the phone field are gone),
///  • the multi-guest seat flow: viewer requests → host accepts →
///    the seat fills (and the controller's rules hold).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const fixtureHost = Host(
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
  const videoRoom = LiveRoom(
    id: 'r1',
    host: fixtureHost,
    title: 'Evening music',
    category: 'Music',
    viewers: 0,
    seed: 3,
  );
  const audioRoom = LiveRoom(
    id: 'r3',
    host: fixtureHost,
    title: 'Late night poetry',
    category: 'Audio',
    viewers: 0,
    seed: 1,
    isAudio: true,
  );

  setUp(() {
    installTestDoubles();
    final s = AppState.instance;
    // A signed-in session survives restarts by design, so a test
    // that signs in leaks into the next boot unless reset here.
    s.isSignedIn = false;
    s.userName = 'New User';
    s.userHandle = '@newuser';
    s.coins = 0;
    s.diamonds = 0;
    s.isPremium = false;
    s.premiumPlanName = '';
    s.galleryAsked = true; // first-launch explainer has its own path; keep these tests focused
    s.hasWelcomeThread = false;
    s.isNewAccount = false;
    s.avatarPath = null;
    s.bio = '';
    if (s.darkMode) s.setDarkMode(false);
    s.followedHostIds.clear();
  });

  tearDown(uninstallTestDoubles);

  Future<void> boot(WidgetTester tester) async {
    await tester.pumpWidget(const MizoLiveApp());
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> passSplash(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump();
  }

  Future<void> passwordLogin(WidgetTester tester) async {
    await boot(tester);
    await passSplash(tester);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'rohan_user');
    await tester.enterText(fields.at(1), 'mypassword');
    await tester.pump();
    await tester.tap(find.text('Login'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Assalam-o-Alaikum'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  testWidgets('no "VIP" text anywhere on login or home', (tester) async {
    await boot(tester);
    await passSplash(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.textContaining('VIP'), findsNothing);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'rohan_user');
    await tester.enterText(fields.at(1), 'mypassword');
    await tester.pump();
    await tester.tap(find.text('Login'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Assalam-o-Alaikum'), findsOneWidget);
    // The Premium Club card is gone by design (V3-F1: banners come
    // from /config `home_banners`; none set = no strip) — the home
    // screen shows the live section header instead, still with no
    // "VIP" text anywhere.
    expect(find.text('Mizo Live Premium Club'), findsNothing);
    expect(find.text('Live now'), findsOneWidget);
    expect(find.textContaining('VIP'), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  });

  testWidgets('splash fits a 360x640 screen without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MizoLiveApp());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Mizo Live'), findsOneWidget);
    expect(find.text('Watch • Go Live • Connect'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Let the splash finish (2200ms) before teardown — ending the
    // test with its timer still pending fails the test invariant.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'register: email field sits above the username field, referral code is optional',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: RegisterScreen(onRegistered: () {})),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final fields = find.descendant(
        of: find.byType(RegisterScreen),
        matching: find.byType(TextField),
      );
      // Six now: name, email, username, password, confirm password,
      // referral code — the confirm-password field is new since the
      // test was written.
      expect(fields, findsNWidgets(6));
      final emailY = tester.getTopLeft(fields.at(1)).dy;
      final usernameY = tester.getTopLeft(fields.at(2)).dy;
      expect(
        emailY,
        lessThan(usernameY),
        reason: 'the email field must be above the username field',
      );
      expect(find.text('Referral code (optional)'), findsOneWidget);
    },
  );

  testWidgets('welcome conversation appears in Chats after registration', (
    tester,
  ) async {
    await boot(tester);
    await passSplash(tester);
    final createLink = find.text('Create account');
    await tester.scrollUntilVisible(
      createLink,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(createLink);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final fields = find.descendant(
      of: find.byType(RegisterScreen),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), 'Test User');
    await tester.enterText(fields.at(1), 'test@example.com');
    await tester.enterText(fields.at(2), 'testuser');
    await tester.enterText(fields.at(3), 'secret123');
    await tester.enterText(fields.at(4), 'secret123');
    await tester.pump();
    final createBtn = find.descendant(
      of: find.byType(RegisterScreen),
      matching: find.text('Create account'),
    );
    await tester.scrollUntilVisible(
      createBtn,
      200,
      scrollable: find
          .descendant(
            of: find.byType(RegisterScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(createBtn);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text("Let's verify your email"), findsOneWidget);
    // The OTP field is Offstage (hidden 1x1, the digit boxes are
    // the UI) — it is the only number-keyboard field in the route
    // stack, so the predicate picks it out.
    final otpField = find.byWidgetPredicate(
      (w) => w is TextField && w.keyboardType == TextInputType.number,
      skipOffstage: false,
    );
    await tester.enterText(otpField, '1234');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    // Profile setup now sits between registration and onboarding
    // (Batch 5): a 15+ birthday and a gender are required before
    // the interests screen.
    expect(find.text('Set up your profile'), findsOneWidget);
    await tester.tap(find.text('Day'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // The day menu is lazy — only the first items are built, so
    // pick a day that is visible without scrolling (5, not 15).
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('Month'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('January'));
    await tester.pump();
    await tester.tap(find.text('Year'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(
      find.text('2000'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('2000'));
    await tester.pump();
    await tester.tap(find.text('Male'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text('What do you enjoy?'), findsOneWidget);
    await tester.tap(find.text('Poetry'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.tap(find.text('Start watching'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Assalam-o-Alaikum'), findsOneWidget);
    expect(AppState.instance.hasWelcomeThread, isTrue);

    await tester.tap(find.text('Chats'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Mizo Live Team'), findsOneWidget);
    expect(
      find.text('Welcome to Mizo Live! Here is how everything works.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Mizo Live Team'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SystemChatScreen), findsOneWidget);
    expect(find.textContaining('GOING LIVE'), findsOneWidget);
    expect(find.textContaining('YOUR WALLET'), findsOneWidget);
    // Read-only: no composer field at all.
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('dark mode follows the system brightness (no in-app toggle)', (
    tester,
  ) async {
    // Batch 3 (Boss: system wala): there is no manual switch in
    // the app — the theme follows the phone. The app observes
    // platform brightness changes and swaps the palette.
    await passwordLogin(tester);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );
    expect(AppState.instance.darkMode, isFalse);

    tester.view.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    addTearDown(() {
      tester.view.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(AppState.instance.darkMode, isTrue);
    expect(AppColors.bg, AppPalette.dark.bg);
    expect(AppColors.surface, AppPalette.dark.surface);
    // themeMode stays system — the palette is what follows.
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );

    // Back to light so the singleton ends in light mode.
    tester.view.platformDispatcher.platformBrightnessTestValue =
        Brightness.light;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(AppState.instance.darkMode, isFalse);
    expect(AppColors.bg, AppPalette.light.bg);
    expect(AppColors.surface, AppPalette.light.surface);
  });

  testWidgets('viewer taps a seat → request state shows', (tester) async {
    final controller = RoomGuestController(3);
    await tester.pumpWidget(
      MaterialApp(
        home: LiveRoomScreen(room: videoRoom, guests: controller),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(GuestSeatTile), findsNWidgets(3));
    await tester.tap(find.byType(GuestSeatTile).first);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(controller.myRequestedSeat, 0);
    expect(find.text('Waiting…'), findsOneWidget);
    // The confirmation snackbar reads "Seat requested — …", not
    // "Request sent".
    expect(find.textContaining('Seat requested'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('host accepts a seat request → the seat fills', (tester) async {
    final controller = RoomGuestController(8);
    await tester.pumpWidget(
      MaterialApp(
        home: AudioRoomScreen(
          room: audioRoom,
          hostMode: true,
          guests: controller,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    controller.receiveRequest(
      const SeatRequest(user: fixtureHost, seatIndex: 0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('wants to join'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(controller.seats[0].guest?.id, 'hx1');
    expect(controller.pendingRequests, isEmpty);
    expect(find.text('Ayesha'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  group('RoomGuestController rules', () {
    test('request → accept fills the seat; decline and clear behave', () {
      final c = RoomGuestController(4);
      const me = Host(
        id: 'me',
        name: 'Me User',
        username: '@me',
        level: 3,
        followers: 0,
        seed: 1,
        country: 'PK',
        tagline: '',
      );
      expect(c.requestSeat(2, me), isTrue);
      expect(
        c.requestSeat(1, me),
        isFalse,
        reason: 'one open request at a time',
      );
      c.receiveRequest(const SeatRequest(user: me, seatIndex: 2));
      expect(c.pendingRequests.length, 1);
      expect(c.accept(c.pendingRequests.first), isTrue);
      expect(c.seats[2].guest?.id, 'me');
      expect(c.mySeat, 2);
      expect(c.myRequestedSeat, isNull);
      c.clearSeat(2);
      expect(c.seats[2].isEmpty, isTrue);
      expect(c.mySeat, isNull);

      c.receiveRequest(const SeatRequest(user: fixtureHost, seatIndex: 0));
      c.decline(c.pendingRequests.first);
      expect(c.pendingRequests, isEmpty);
      expect(c.seats[0].isEmpty, isTrue);
    });

    test('a taken seat cannot be requested', () {
      final c = RoomGuestController(2);
      c.seats[0].guest = fixtureHost;
      const me = Host(
        id: 'me',
        name: 'Me User',
        username: '@me',
        level: 3,
        followers: 0,
        seed: 1,
        country: 'PK',
        tagline: '',
      );
      expect(c.requestSeat(0, me), isFalse);
      expect(c.requestSeat(1, me), isTrue);
    });
  });
}
