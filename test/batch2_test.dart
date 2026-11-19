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

/// Batch 2 smoke tests (no backend connected — demo mode):
///  1. Remote logo — bundled asset by default, admin URL + fallback.
///  2. Live approval — pending copy + ETA, DEMO simulate approves.
///  3. KYC — form validation, payout blocked until approved.
///  4. Posts feed — DEMO seeds, like increments the real count.
///  5. Blue tick — plans from config, Buy never fakes a payment.
///  6. Language — switch applies, missing keys fall back to English.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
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
    AppState.instance.languageCode = 'en';
    AppConfig.logoUrl = '';
  });

  test('language: Urdu translates core keys, unknown keys fall back to English', () {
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
  });

  testWidgets('language screen: lists 14 languages, tap applies immediately', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LanguageScreen()));
    await tester.pump();
    expect(find.text('اردو'), findsOneWidget);
    expect(find.text('Русский'), findsOneWidget);
    await tester.tap(find.text('اردو'));
    await tester.pump();
    expect(AppState.instance.languageCode, 'ur');
    expect(tr('nav.home'), 'ہوم');
    // The tick (check icon) marks the current language.
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('remote logo: bundled asset by default; bad admin URL falls back to it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: AppLogo(width: 48, height: 48)))));
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    // Admin URL that can never load (no network in tests) must
    // fall back to the bundled asset instead of a broken image.
    AppConfig.logoUrl = 'https://example.invalid/logo.png';
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: AppLogo(width: 48, height: 48)))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('live approval: pending copy shows, DEMO simulate approves and pops', (tester) async {
    AppState.instance.applyLiveApproval(status: LiveApprovalStatus.pending);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => Navigator.of(context).push<bool>(MaterialPageRoute<bool>(builder: (_) => const LiveApprovalScreen())),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Aapki verification pending me hai'), findsOneWidget);
    expect(find.textContaining('Tab tak aap following/followers barhao'), findsOneWidget);
    await tester.tap(find.text('DEMO: simulate admin approval (testing only)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(AppState.instance.liveApprovalStatus, LiveApprovalStatus.approved);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('kyc: empty submit shows validation, payout stays blocked until approved', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: KycScreen()));
    await tester.pump();
    expect(find.text('CNIC number (13 digits)'), findsOneWidget);
    await tester.tap(find.text('Submit KYC'));
    await tester.pump();
    expect(find.text('Please enter your 13-digit CNIC number.'), findsOneWidget);

    // Wallet payout is blocked while KYC is not approved.
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(find.text('Request payout'), 200);
    await tester.tap(find.text('Request payout'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('KYC verification required'), findsOneWidget);
  });

  testWidgets('posts feed: DEMO seeds show, like increments the real count', (tester) async {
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

  testWidgets('blue tick: plans from config, Buy never fakes a payment', (tester) async {
    expect(AppConfig.verificationPlans.length, 3);
    expect(AppConfig.verificationPlans.firstWhere((p) => p.id == 'weekly').priceRs, 499);
    await tester.pumpWidget(const MaterialApp(home: VerificationScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Choose a plan'), findsOneWidget);
    expect(find.text('Rs 499'), findsWidgets);
    await tester.tap(find.text('Buy • Rs 499').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Payments are not live yet'), findsOneWidget);
    expect(AppState.instance.isVerified, false);
  });

  test('verification: weekly/monthly expire, lifetime never does', () {
    final s = AppState.instance;
    s.applyVerification(plan: VerificationPlanKind.weekly, expiresAt: DateTime.now().add(const Duration(days: 7)));
    expect(s.isVerified, true);
    expect(s.verificationDaysLeft, greaterThanOrEqualTo(6));
    s.applyVerification(plan: VerificationPlanKind.weekly, expiresAt: DateTime.now().subtract(const Duration(days: 1)));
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
