import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/data/catalog.dart';
import 'package:mizolive/main.dart';

import 'api_fake.dart';

import 'package:mizolive/screens/chat_screen.dart';
import 'package:mizolive/screens/go_live_screen.dart';
import 'package:mizolive/screens/host_profile_screen.dart';
import 'package:mizolive/screens/live_room_screen.dart';
import 'package:mizolive/screens/otp_screen.dart';
import 'package:mizolive/screens/register_screen.dart';
import 'package:mizolive/screens/rewards_screen.dart';
import 'package:mizolive/screens/premium_screen.dart';
import 'package:mizolive/screens/txn_history_screen.dart';
import 'package:mizolive/screens/wallet_screen.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:mizolive/widgets/room_card.dart';

/// User-journey widget tests for the redesigned app.
///
/// Reality contract under test (fake backend via test/api_fake.dart
/// — demo mode is gone now that the base URL is live, so the
/// transport is faked instead of unconnected):
///  • the backend answers auth/rooms/seats/wallet/posts with
///    canned success, so feeds show honest empty states, and
///    every money flow (recharge, Premium, gifts, rewards) ends
///    in the professional "not live yet" state with balances
///    EXACTLY unchanged;
///  • login is password-only (video issue #1: the OTP tab and the
///    phone field are gone); OTP verification still happens after
///    register, and any COMPLETE OTP code is accepted there while
///    an incomplete one is refused;
///  • there is no welcome bonus — onboarding never adds coins.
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

  setUp(() {
    installTestDoubles();
    final s = AppState.instance;
    // A signed-in session survives restarts by design (the splash
    // routes a signed-in user straight to Home), so a test that
    // signs in leaks into the next boot unless reset here — every
    // test that boots the app expecting the login screen failed
    // on 'Welcome back' until this was added.
    s.isSignedIn = false;
    // No payment methods configured: the demo placeholders are
    // replaced by the manual-payment flow (QR + proof) whenever
    // they exist, so the checkout-sheet path the money tests
    // assert ("Payments are not live yet") only runs with the
    // list empty. The manual flow has no test in this file.
    AppConfig.paymentMethods = [];
    s.userName = 'New User';
    s.userHandle = '@newuser';
    s.coins = 2450;
    s.diamonds = 120;
    s.wealthXp = 0;
    s.charmXp = 0;
    s.giftsSentCount = 0;
    s.roomsWatched = 0;
    s.livesHosted = 0;
    s.followers = 0;
    s.following = 0;
    s.checkInStreak = 0;
    s.lastCheckInDayKey = -1;
    s.lastStreakDayKey = -1;
    s.claimedTaskIds.clear();
    s.followedHostIds.clear();
    s.isPremium = false;
    s.premiumPlanName = '';
    // Batch 2 state resets.
    s.liveApprovalStatus = LiveApprovalStatus.notRequested;
    s.liveApprovalEtaText = null;
    s.liveApprovalEtaAt = null;
    s.liveApprovalRejectReason = null;
    s.kycStatus = KycStatus.none;
    s.kycRejectReason = null;
    s.kycCnicLast4 = null;
    s.verificationPlan = null;
    s.verificationExpiresAt = null;
    s.verificationGrantedByAdmin = false;
    s.verificationRequested = false;
    s.languageCode = 'en';
    s.galleryAsked = true; // first-launch explainer is covered by v12 tests
    s.hasWelcomeThread = false;
    s.isNewAccount = false;
    s.avatarPath = null;
    s.bio = '';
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

  Future<void> enterOtpCode(WidgetTester tester, String code) async {
    // The OTP field is Offstage (hidden 1x1, the digit boxes are
    // the UI), so the finder must not skip offstage widgets.
    // (find.descendant with skipOffstage: false still misses it.)
    // It is the only number-keyboard field in the route stack —
    // the Login/Register screens underneath all use text keyboards
    // — so the predicate picks it out of the nine TextFields.
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.keyboardType == TextInputType.number,
      skipOffstage: false,
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, code);
    await tester.pump(const Duration(milliseconds: 400)); // auto-verify delay
    await tester.pump(
      const Duration(milliseconds: 1200),
    ); // verify + success animation
    await tester.pump(
      const Duration(milliseconds: 500),
    ); // auth routes finish exiting
    await tester.pump();
  }

  Future<void> loginToHome(WidgetTester tester) async {
    await boot(tester);
    await passSplash(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    // Password-only login (video issue #1): one identifier field
    // (username or email) + password. No OTP tab, no phone field.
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

  testWidgets('boot: splash shows the brand, then login appears', (
    tester,
  ) async {
    await boot(tester);
    expect(find.text('Mizo Live'), findsOneWidget);
    expect(find.text('Watch • Go Live • Connect'), findsOneWidget);
    await passSplash(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('password login reaches home with an honest empty feed', (
    tester,
  ) async {
    await loginToHome(tester);
    expect(find.text('No one is live yet'), findsOneWidget);
    expect(find.byType(LiveRoomCard), findsNothing);
    // The Premium Club card is gone by design (V3-F1: banners come
    // from /config `home_banners`; none set = no strip), so the
    // home screen shows the live section header instead.
    expect(find.text('Mizo Live Premium Club'), findsNothing);
    expect(find.text('Live now'), findsOneWidget);
  });

  testWidgets('incomplete OTP code does not verify; 4th digit auto-verifies', (
    tester,
  ) async {
    // OTP verification still exists after register; the login OTP
    // tab is gone (video issue #1), so the screen is driven
    // directly here. TikTok style: no Verify button — an
    // incomplete code simply never triggers verification, and the
    // 4th digit auto-verifies.
    var verified = false;
    await tester.pumpWidget(
      MaterialApp(
        home: OtpScreen(
          target: 'test@example.com',
          onVerified: () => verified = true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Let's verify your email"), findsOneWidget);
    // Resend is a RichText ("Didn't receive the code? Resend"),
    // so the parts are matched by substring, not by whole text —
    // and textContaining only sees RichText with findRichText.
    expect(
      find.textContaining("Didn't receive the code?", findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Resend', findRichText: true), findsOneWidget);
    expect(find.text('Verify & continue'), findsNothing);
    // The OTP field is Offstage (hidden 1x1, the digit boxes are
    // the UI), so the finder must not skip offstage widgets.
    // (find.descendant with skipOffstage: false still misses it.)
    // It is the only number-keyboard field on this screen.
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.keyboardType == TextInputType.number,
      skipOffstage: false,
    );
    await tester.enterText(field, '123');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(verified, isFalse);
    await tester.enterText(field, '1234');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(find.text('Email Verified!'), findsOneWidget);
    expect(verified, isTrue);
  });

  testWidgets('password login: koi bhi ek identifier + password signs in', (
    tester,
  ) async {
    await boot(tester);
    await passSplash(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    // Default tab is Password: ek hi identifier field (username / phone / email).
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
  });

  testWidgets('register → onboarding → home, with NO welcome bonus', (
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
    expect(find.text('Create your account'), findsOneWidget);
    // Field order (video issues #2, #4): name, email, username,
    // password, confirm password, referral code (optional — left
    // blank here). The confirm-password field is new since the
    // test was written; without it the submit fails validation
    // and the OTP screen never appears.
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
    final coinsBefore = AppState.instance.coins;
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
    // Registration now requires OTP verification before onboarding.
    expect(find.text("Let's verify your email"), findsOneWidget);
    await enterOtpCode(tester, '1234');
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
    expect(find.text('Hosts will appear here'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.tap(find.text('Start watching'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Assalam-o-Alaikum'), findsOneWidget);
    expect(AppState.instance.userName, 'Test User');
    expect(AppState.instance.coins, coinsBefore); // no fake bonus
  });

  testWidgets('bottom nav opens every tab with real empty states', (
    tester,
  ) async {
    await loginToHome(tester);

    await tester.tap(find.text('Discover'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // "Browse categories" was removed (video issue #9); the
    // composer card is there instead. Its text is "Share a photo
    // or video…" — "Post a photo or video" is the sheet that
    // opens when the card is tapped, not the card itself.
    expect(find.text('Share a photo or video…'), findsOneWidget);
    // The live-rooms section (and its "Nothing live here yet"
    // empty state) is gone from Discover — the tab now shows the
    // posts-feed card and the share card; the posts carousel only
    // appears once posts exist.
    expect(
      find.text('Discover posts, hosts and photos you will love.'),
      findsOneWidget,
    );
    expect(
      find.text('Photos & videos, likes, comments & follows'),
      findsOneWidget,
    );

    await tester.tap(find.text('Chats'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No messages yet'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // The hardcoded "No lives yet" card is gone (Hamza: it
    // contradicted the "Lives" stat) — with no hosted lives the
    // recent-lives section shows nothing at all, and My Posts
    // shows its own empty state instead.
    expect(find.text('No lives yet'), findsNothing);
    expect(find.text('Your recent lives'), findsNothing);
    expect(
      find.text(
        'You have not posted anything yet — your posts will show here.',
      ),
      findsOneWidget,
    );
    // The Join Premium banner is gone too — host tools (Host
    // Center) sit where it was, and the wallet cards show the
    // real balances.
    expect(find.text('Join Premium'), findsNothing);
    expect(find.text('Live stats & tools'), findsOneWidget);
    expect(find.text('Coins'), findsOneWidget);
  });

  testWidgets(
    'go live: host room starts empty, chat works, end summary is real',
    (tester) async {
      await loginToHome(tester);
      // Batch 2: the first live needs admin approval — the test
      // host is pre-approved so the room opens directly.
      AppState.instance.liveApprovalStatus = LiveApprovalStatus.approved;
      await tester.tap(find.byIcon(Icons.videocam_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Set up your show — your audience joins from the feed.'),
        findsOneWidget,
      );
      // Audio is the default mode now (owner's order); this test drives the video room.
      await tester.scrollUntilVisible(
        find.text('Video'),
        220,
        scrollable: find
            .descendant(
              of: find.byType(GoLiveScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Video'));
      await tester.pump();
      final startBtn = find.text('Start Live Now');
      await tester.scrollUntilVisible(
        startBtn,
        220,
        scrollable: find
            .descendant(
              of: find.byType(GoLiveScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(startBtn);
      await tester.pump();
      // The permission ask resolves via its safety timeout in the
      // test environment (no platform plugin answers here).
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.byType(LiveRoomScreen), findsOneWidget);
      expect(find.text('Be the first to say something'), findsOneWidget);
      expect(AppState.instance.livesHosted, 1);

      // Own chat message appears (typed by the user, nothing simulated).
      final input = find.descendant(
        of: find.byType(LiveRoomScreen),
        matching: find.byType(TextField),
      );
      await tester.enterText(input, 'Hello everyone');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.textContaining('Hello everyone', findRichText: true),
        findsOneWidget,
      );

      // Tapping anywhere on the room sends a heart (video issue
      // #14 — the old heart button is gone).
      await tester.tap(find.byType(LiveRoomScreen));
      await tester.pump();
      expect(find.text('1'), findsWidgets);

      // End live → honest summary (duration / peak viewers / likes), no diamonds.
      await tester.tap(find.text('End'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('End this live?'), findsOneWidget);
      await tester.tap(find.text('End live'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Live ended'), findsOneWidget);
      expect(find.text('Duration'), findsOneWidget);
      expect(find.text('Peak viewers'), findsOneWidget);
      expect(find.text('Total likes'), findsOneWidget);
      expect(find.textContaining('Diamonds earned'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LiveRoomScreen), findsNothing);
      // Clean up periodic timers before teardown.
      await tester.pump(const Duration(milliseconds: 3000));
    },
  );

  testWidgets(
    'gift send in a live room is NOT faked: unavailable + balance unchanged',
    (tester) async {
      // Gifting is a viewer action: the host's own room has no gift
      // button at all (the host gets three-dots → Filters /
      // Moderators / Pin / PK / Share, no Gift row), so the test
      // joins a room as a viewer instead of going live as host.
      const room = LiveRoom(
        id: 'r1',
        host: fixtureHost,
        title: 'Evening music',
        category: 'Music',
        viewers: 0,
        seed: 3,
      );
      await tester.pumpWidget(
        const MaterialApp(home: LiveRoomScreen(room: room)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LiveRoomScreen), findsOneWidget);

      final coinsBefore = AppState.instance.coins;
      // Viewers get the gift button (redeem icon) in the bottom row.
      await tester.tap(find.byIcon(Icons.redeem));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Send a Gift'), findsOneWidget);
      await tester.tap(find.text('Rose'));
      await tester.pump();
      // Rose costs 1 coin now (it was 10 when this test was
      // written), so the x10 quantity makes the 10-coin total the
      // test has always asserted.
      await tester.tap(find.text('x10'));
      await tester.pump();
      await tester.tap(find.text('Send • 10'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      // Professional unavailable state — never a fake send.
      expect(find.text('Gifting is not live yet'), findsOneWidget);
      expect(AppState.instance.coins, coinsBefore);
      expect(AppState.instance.giftsSentCount, 0);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Leave the room cleanly (a viewer has no End button — drop
      // the screen so its periodic timers stop before teardown).
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    },
  );

  testWidgets(
    'chat screen: message sends locally in review mode (video issue #20)',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ChatScreen(peer: fixtureHost)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Say hello to'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Assalam-o-Alaikum');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      // No backend yet, so the message lives in local session state
      // — but it IS shown as sent, never faked as server-delivered.
      expect(find.text('Assalam-o-Alaikum'), findsOneWidget);
      expect(find.text('Messaging is not live yet'), findsNothing);
    },
  );

  testWidgets('gift sheet refuses cleanly when coins are short', (
    tester,
  ) async {
    AppState.instance.coins = 5;
    await tester.pumpWidget(
      const MaterialApp(home: ChatScreen(peer: fixtureHost)),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.card_giftcard_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Rose'));
    await tester.pump();
    // Rose costs 1 coin now, so with 5 coins the x1 total (1)
    // would send fine — the x10 quantity (total 10) is what
    // actually exceeds the balance.
    await tester.tap(find.text('x10'));
    await tester.pump();
    await tester.tap(find.text('Send • 10'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Not enough coins'), findsOneWidget);
    expect(AppState.instance.coins, 5);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cancel'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('follow button toggles on the host profile', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HostProfileScreen(
          host: fixtureHost,
          onOpenRoom: (_) {},
          onMessage: (_) {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Follow'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No fan data yet'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No fan data yet'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Follow'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Follow'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Following'), findsOneWidget);
    expect(AppState.instance.isFollowingHost('hx1'), isTrue);
    expect(AppState.instance.following, 1);
  });

  testWidgets('Premium subscribe opens checkout and does NOT fake-activate', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PremiumScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Not a Premium member yet'), findsOneWidget);
    final btn = find.textContaining('Subscribe • Rs 599');
    await tester.scrollUntilVisible(
      btn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Let the scroll settle: a tap fired while the list is still
    // settling is swallowed by the scrollable instead of the button.
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pump();
    await tester.pump(
      const Duration(milliseconds: 900),
    ); // preparing animation, then the sheet
    await tester.pump();
    // The checkout sheet opens on its gateway step — the order is
    // only created when the user continues to payment. The sheet
    // slides in, so the tap waits for it to settle first.
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to payment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Payments are not live yet'), findsOneWidget);
    expect(find.textContaining('No amount has been charged'), findsWidgets);
    expect(AppState.instance.isPremium, isFalse);
    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(AppState.instance.isPremium, isFalse);
  });

  testWidgets('wallet recharge opens checkout; balance + history stay real', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // History lives on its own page now (Batch 8): the wallet
    // shows a "Recharge history" row, and the empty-state text
    // is on TxnHistoryScreen, not on the wallet itself.
    await tester.scrollUntilVisible(
      find.text('Recharge history'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recharge history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('No transactions yet'), findsOneWidget);
    // pageBack() looks for a BackButton widget; this AppBar uses
    // a plain leading IconButton instead, so tap it directly —
    // scoped to the history screen, since the wallet underneath
    // has the same back icon.
    await tester.tap(
      find.descendant(
        of: find.byType(TxnHistoryScreen),
        matching: find.byIcon(Icons.arrow_back_rounded),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final coinsBefore = AppState.instance.coins;
    final btn = find.textContaining('Recharge • Rs 590');
    await tester.scrollUntilVisible(
      btn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Let the scroll settle: a tap fired while the list is still
    // settling is swallowed by the scrollable instead of the button.
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pump();
    await tester.pump(
      const Duration(milliseconds: 900),
    ); // preparing animation, then the sheet
    await tester.pump();
    // The checkout sheet opens on its gateway step — the order is
    // only created when the user continues to payment. The sheet
    // slides in, so the tap waits for it to settle first.
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to payment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Payments are not live yet'), findsOneWidget);
    expect(AppState.instance.coins, coinsBefore);
    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('rewards check-in does NOT grant coins while unconnected', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RewardsScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final coinsBefore = AppState.instance.coins;
    await tester.tap(find.text("Claim today's reward"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Rewards are not live yet'), findsOneWidget);
    expect(AppState.instance.coins, coinsBefore);
    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });
}
