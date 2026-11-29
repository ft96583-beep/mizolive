import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/screens/kyc_screen.dart';
import 'package:mizolive/screens/language_screen.dart';
import 'package:mizolive/screens/live_approval_screen.dart';
import 'package:mizolive/screens/posts_feed_screen.dart';
import 'package:mizolive/screens/verification_screen.dart';
import 'package:mizolive/screens/wallet_screen.dart';
import 'package:mizolive/services/localization.dart';
import 'package:mizolive/services/post_service.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:mizolive/widgets/app_logo.dart';

import 'api_fake.dart';

/// Batch 2 smoke tests (fake backend via test/api_fake.dart —
/// demo mode is gone now that the base URL is live, so the
/// transport is faked instead of unconnected):
///  1. Remote logo — bundled asset by default, admin URL + fallback.
///  2. Live approval — pending copy + ETA, admin approval opens live.
///  3. KYC — form validation, payout blocked until approved.
///  4. Posts feed — DEMO seeds, like increments the real count.
///  5. Blue tick — request-only behind the KYC gate, no purchase.
///  6. Language — switch applies, missing keys fall back to English.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installTestDoubles();
    final s = AppState.instance;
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
    AppConfig.logoUrl = '';
  });

  tearDown(() {
    uninstallTestDoubles();
    AppState.instance.languageCode = 'en';
    AppConfig.logoUrl = '';
  });

  test(
    'language: Urdu translates core keys, unknown keys fall back to English',
    () {
      expect(tr('nav.home'), 'Home');
      AppState.instance.setLanguage('ur');
      expect(tr('nav.home'), 'ہوم');
      expect(tr('nav.discover'), 'دریافت کریں');
      expect(tr('auth.login'), 'لاگ ان');
      // A key with no translation anywhere returns the key itself —
      // never blank, never an error.
      expect(tr('no.such.key'), 'no.such.key');
      // An unknown language code falls back to English.
      AppState.instance.setLanguage('xx');
      expect(tr('nav.home'), 'Home');
      AppState.instance.setLanguage('en');
      expect(AppLanguages.byCode('fa')?.rtl, true);
      expect(AppLanguages.byCode('en')?.rtl, false);
      expect(AppLanguages.all.length, 14);
    },
  );

  testWidgets('language screen: lists 14 languages, tap applies immediately', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LanguageScreen()));
    await tester.pump();
    expect(find.text('اردو'), findsOneWidget);
    // The list is a lazy ListView — Russian is below the fold
    // until scrolled into view. The scrollable must be the
    // ListView's own Scrollable: the search field carries its
    // own internal Scrollable, so the default finder sees two,
    // and a ListView widget itself is not a Scrollable.
    final listScroll = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Русский'),
      200,
      scrollable: listScroll,
    );
    expect(find.text('Русский'), findsOneWidget);
    // Urdu sits above Russian in the list, so scrolling back up
    // needs a negative delta — a positive one only moves down
    // and can never bring it into view again.
    await tester.scrollUntilVisible(
      find.text('اردو'),
      -200,
      scrollable: listScroll,
    );
    // Let the scroll animation settle first: a tap fired while
    // the list is still settling is swallowed by the scrollable
    // (it stops the scroll instead of reaching the row).
    await tester.pumpAndSettle();
    // Tap the row itself (the Pressable), not the inner label.
    await tester.tap(
      find
          .ancestor(
            of: find.text('اردو'),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    await tester.pump();
    expect(AppState.instance.languageCode, 'ur');
    expect(tr('nav.home'), 'ہوم');
    // The tick (check icon) marks the current language.
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets(
    'remote logo: bundled asset by default; bad admin URL falls back to it',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: AppLogo(width: 48, height: 48))),
        ),
      );
      await tester.pump();
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is AssetImage),
        findsOneWidget,
      );
      // Admin URL that can never load (no network in tests) must
      // fall back to the bundled asset instead of a broken image.
      // The failed Image.network stays in the tree (it rendered an
      // error state) with the asset fallback nested inside it, so
      // the assertion is "an asset image is showing", not a count
      // of Image widgets.
      AppConfig.logoUrl = 'https://example.invalid/logo.png';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: AppLogo(width: 48, height: 48))),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is AssetImage),
        findsOneWidget,
      );
    },
  );

  testWidgets('live approval: pending copy shows, admin approval opens live', (
    tester,
  ) async {
    AppState.instance.applyLiveApproval(status: LiveApprovalStatus.pending);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => const LiveApprovalScreen(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Your verification is pending'), findsOneWidget);
    expect(
      find.textContaining('Tab tak aap following/followers barhao'),
      findsOneWidget,
    );
    // No DEMO/simulate button exists any more — a fake admin
    // approval in the shipped app is never acceptable. The
    // approval arrives from the server (here driven through
    // state, exactly as the server response would apply it),
    // and the approved screen offers to start the live.
    AppState.instance.applyLiveApproval(status: LiveApprovalStatus.approved);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('You are approved!'), findsOneWidget);
    await tester.tap(find.text('Start Live Now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(AppState.instance.liveApprovalStatus, LiveApprovalStatus.approved);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets(
    'kyc: empty submit shows validation, payout stays blocked until approved',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: KycScreen()));
      await tester.pump();
      expect(find.text('CNIC number (13 digits)'), findsOneWidget);
      await tester.tap(find.text('Submit KYC'));
      await tester.pump();
      expect(
        find.text('Please enter your 13-digit CNIC number.'),
        findsOneWidget,
      );

      // Wallet payout is blocked while KYC is not approved. The
      // gate is not on the wallet card — opening "Cash out" starts
      // the CashoutScreen wizard (diamonds → method → details),
      // and the KYC dialog fires when the payout is actually
      // requested at the last step.
      await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // The wallet has two scrollables (the outer page + the coin
      // package grid), so scrollUntilVisible needs the outer one
      // named or it fails with "Too many elements". The payout
      // entry is labelled "Cash out" now (Batch 7 redesign), not
      // "Request payout" — and "Cash out" also labels a grid tile,
      // so the entry is found by its unique subtitle instead.
      await tester.scrollUntilVisible(
        find.textContaining('convert them to PKR'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.textContaining('convert them to PKR'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Step 0: enter diamonds (balance must cover them).
      AppState.instance.diamonds = 100;
      await tester.enterText(find.byType(TextField), '10');
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Step 1: keep the default payout method, continue.
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Step 2: request the payout — KYC is not approved, so the
      // dialog blocks it here.
      await tester.tap(find.textContaining('Request payout'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('KYC verification required'), findsOneWidget);
    },
  );

  testWidgets('posts feed: DEMO seeds show, like increments the real count', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PostsFeedScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Ayesha Khan'), findsOneWidget);
    expect(find.text('DEMO'), findsWidgets);
    expect(find.text('128'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.favorite_border_rounded).first);
    await tester.pump();
    expect(find.text('129'), findsOneWidget);
    expect(PostService.instance.postById('seed-1')?.liked, true);
  });

  testWidgets(
    'blue tick: request-only behind the KYC gate, no purchase anywhere',
    (tester) async {
      expect(AppConfig.verificationPlans.length, 3);
      expect(
        AppConfig.verificationPlans.firstWhere((p) => p.id == 'weekly').priceRs,
        499,
      );
      await tester.pumpWidget(const MaterialApp(home: VerificationScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // The Buy system is gone (Batch 7): no plans for sale, no
      // Buy button — the tick is request-only and the request sits
      // behind the KYC gate.
      expect(find.text('Choose a plan'), findsNothing);
      expect(find.textContaining('Buy'), findsNothing);
      expect(find.text('Ask the admin for a blue tick'), findsOneWidget);
      // KYC not approved yet: the request is refused at the gate.
      await tester.scrollUntilVisible(
        find.text('Request from admin'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Request from admin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text(
          'Complete KYC verification first — the blue tick unlocks once KYC is approved.',
        ),
        findsOneWidget,
      );
      expect(AppState.instance.verificationRequested, isFalse);
      // KYC approved: the request goes to the admin; the tick
      // itself stays off until the admin grants it.
      AppState.instance.kycStatus = KycStatus.approved;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.scrollUntilVisible(
        find.text('Request from admin'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Request from admin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(
          'Request sent to the admin. They review your account quality and decide.',
        ),
        findsOneWidget,
      );
      expect(AppState.instance.verificationRequested, isTrue);
      expect(AppState.instance.isVerified, false);
    },
  );

  test('verification: weekly/monthly expire, lifetime never does', () {
    final s = AppState.instance;
    s.applyVerification(
      plan: VerificationPlanKind.weekly,
      expiresAt: DateTime.now().add(const Duration(days: 7)),
    );
    expect(s.isVerified, true);
    expect(s.verificationDaysLeft, greaterThanOrEqualTo(6));
    s.applyVerification(
      plan: VerificationPlanKind.weekly,
      expiresAt: DateTime.now().subtract(const Duration(days: 1)),
    );
    expect(s.isVerified, false);
    s.checkVerificationExpiry();
    expect(s.verificationPlan, null);
    s.applyVerification(plan: VerificationPlanKind.lifetime);
    expect(s.isVerified, true);
    expect(s.verificationDaysLeft, null);
    s.applyVerification(plan: null);
    expect(s.isVerified, false);
  });
}
