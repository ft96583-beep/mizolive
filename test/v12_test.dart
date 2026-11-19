import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/catalog.dart';
import 'package:mizolive/main.dart';
import 'package:mizolive/screens/audio_room_screen.dart';
import 'package:mizolive/screens/live_room_screen.dart';
import 'package:mizolive/screens/otp_screen.dart';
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
  const videoRoom = LiveRoom(id: 'r1', host: fixtureHost, title: 'Evening music', category: 'Music', viewers: 0, seed: 3);
  const audioRoom = LiveRoom(id: 'r3', host: fixtureHost, title: 'Late night poetry', category: 'Audio', viewers: 0, seed: 1, isAudio: true);

  setUp(() {
    final s = AppState.instance;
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
    expect(find.text('Mizo Live Premium Club'), findsOneWidget);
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
  });

  testWidgets('register: email field sits above the username field, referral code is optional', (tester) async {
    await tester.pumpWidget(MaterialApp(home: RegisterScreen(onRegistered: () {})));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final fields = find.descendant(of: find.byType(RegisterScreen), matching: find.byType(TextField));
    expect(fields, findsNWidgets(5));
    final emailY = tester.getTopLeft(fields.at(1)).dy;
    final usernameY = tester.getTopLeft(fields.at(2)).dy;
    expect(emailY, lessThan(usernameY), reason: 'the email field must be above the username field');
    expect(find.text('Referral code (optional)'), findsOneWidget);
  });

  testWidgets('welcome conversation appears in Chats after registration', (tester) async {
    await boot(tester);
    await passSplash(tester);
    final createLink = find.text('Create account');
    await tester.scrollUntilVisible(createLink, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(createLink);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final fields = find.descendant(of: find.byType(RegisterScreen), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), 'Test User');
    await tester.enterText(fields.at(1), 'test@example.com');
    await tester.enterText(fields.at(2), 'testuser');
    await tester.enterText(fields.at(3), 'secret123');
    await tester.pump();
    final createBtn = find.descendant(of: find.byType(RegisterScreen), matching: find.text('Create account'));
    await tester.scrollUntilVisible(createBtn, 200, scrollable: find.descendant(of: find.byType(RegisterScreen), matching: find.byType(Scrollable)).first);
    await tester.tap(createBtn);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text("Let's verify your email"), findsOneWidget);
    final otpField = find.descendant(of: find.byType(OtpScreen), matching: find.byType(TextField));
    await tester.enterText(otpField, '1234');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 500));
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
    expect(find.text('Welcome to Mizo Live! Here is how everything works.'), findsOneWidget);

    await tester.tap(find.text('Mizo Live Team'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SystemChatScreen), findsOneWidget);
    expect(find.textContaining('GOING LIVE'), findsOneWidget);
    expect(find.textContaining('YOUR WALLET'), findsOneWidget);
    // Read-only: no composer field at all.
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('dark mode toggle flips MaterialApp themeMode and palette', (tester) async {
    await passwordLogin(tester);
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(find.text('Settings'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Dark mode'), findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.light);

    final row = find.ancestor(of: find.text('Dark mode'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(AppState.instance.darkMode, isTrue);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
    expect(AppColors.bg, AppPalette.dark.bg);
    expect(AppColors.surface, AppPalette.dark.surface);

    // Toggle back so the singleton ends in light mode.
    final row2 = find.ancestor(of: find.text('Dark mode'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: row2, matching: find.byType(Switch)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(AppState.instance.darkMode, isFalse);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.light);
  });

  testWidgets('viewer taps a seat → request state shows', (tester) async {
    final controller = RoomGuestController(3);
    await tester.pumpWidget(MaterialApp(home: LiveRoomScreen(room: videoRoom, guests: controller)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(GuestSeatTile), findsNWidgets(3));
    await tester.tap(find.byType(GuestSeatTile).first);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(controller.myRequestedSeat, 0);
    expect(find.text('Waiting…'), findsOneWidget);
    expect(find.textContaining('Request sent'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('host accepts a seat request → the seat fills', (tester) async {
    final controller = RoomGuestController(8);
    await tester.pumpWidget(MaterialApp(home: AudioRoomScreen(room: audioRoom, hostMode: true, guests: controller)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    controller.receiveRequest(const SeatRequest(user: fixtureHost, seatIndex: 0));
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
      const me = Host(id: 'me', name: 'Me User', username: '@me', level: 3, followers: 0, seed: 1, country: 'PK', tagline: '');
      expect(c.requestSeat(2, me), isTrue);
      expect(c.requestSeat(1, me), isFalse, reason: 'one open request at a time');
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
      const me = Host(id: 'me', name: 'Me User', username: '@me', level: 3, followers: 0, seed: 1, country: 'PK', tagline: '');
      expect(c.requestSeat(0, me), isFalse);
      expect(c.requestSeat(1, me), isTrue);
    });
  });
}
