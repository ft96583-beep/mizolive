import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/services/api_service.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// M6 buyVerification (Dec 2026, Boss: Buy wapas lagao, proper
/// working) — the purchase contract, driven through the fake
/// transport (ApiService.testTransport), which short-circuits
/// _request before any network call.
///
/// The rule under test: POST /verification/buy only ever returns
/// `pending_payment` — that record is NOT a grant, so it must
/// never set a verification plan or show a tick. Only a real
/// grant payload (expiry / admin flag) may apply the tick.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    ApiService.testTransport = null;
    AppState.instance.applyVerification(plan: null);
  });

  tearDown(() {
    ApiService.testTransport = null;
    AppState.instance.applyVerification(plan: null);
  });

  test('server plan maps parse to options; incomplete maps are dropped', () {
    final monthly = VerificationPlanOption.fromJson({
      'id': 'monthly',
      'label': 'Monthly',
      'price_rs': 1499,
      'duration_days': 30,
    });
    expect(monthly, isNotNull);
    expect(monthly!.id, 'monthly');
    expect(monthly.label, 'Monthly');
    expect(monthly.priceRs, 1499);
    expect(monthly.durationText, '30 days');
    expect(monthly.isLifetime, isFalse);

    final lifetime = VerificationPlanOption.fromJson({
      'id': 'lifetime',
      'label': 'Lifetime',
      'price_rs': 9999,
      'duration_days': -1,
    });
    expect(lifetime, isNotNull);
    expect(lifetime!.isLifetime, isTrue);
    expect(lifetime.durationText, 'Never expires');

    // Missing any one field -> not a plan (never buyable).
    expect(
      VerificationPlanOption.fromJson({
        'id': 'monthly',
        'label': 'Monthly',
        'price_rs': 1499,
      }),
      isNull,
    );
    expect(
      VerificationPlanOption.fromJson({
        'label': 'Monthly',
        'price_rs': 1499,
        'duration_days': 30,
      }),
      isNull,
    );
    expect(
      VerificationPlanOption.fromJson({
        'id': 'monthly',
        'label': 'Monthly',
        'duration_days': 30,
      }),
      isNull,
    );
  });

  test('buyVerification pending_payment never marks the account verified', () async {
    ApiService.testTransport = (method, path, {body, money = false}) async {
      expect(money, isTrue);
      expect(body?['plan'], 'monthly');
      return ApiResult<dynamic>.success(<String, dynamic>{
        'plan': 'monthly',
        'status': 'pending_payment',
        'order_id': 'ord_test123',
      });
    };
    final r = await ApiService.buyVerification('monthly');
    expect(r.isSuccess, isTrue);
    expect(r.data?['status'], 'pending_payment');
    expect(r.data?['order_id'], 'ord_test123');
    expect(AppState.instance.verificationPlan, isNull);
    expect(AppState.instance.isVerified, isFalse);
  });

  test('a granted payload still applies the tick', () async {
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.success(<String, dynamic>{
          'plan': 'monthly',
          'status': 'granted',
          'expires_at': DateTime.now().add(const Duration(days: 30)).toIso8601String(),
          'granted_by_admin': true,
        });
    final r = await ApiService.buyVerification('monthly');
    expect(r.isSuccess, isTrue);
    expect(AppState.instance.verificationPlan, VerificationPlanKind.monthly);
    expect(AppState.instance.isVerified, isTrue);
  });

  test('buyVerification surfaces a server error without touching verification state', () async {
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.error('KYC verification required.', 403);
    final r = await ApiService.buyVerification('monthly');
    expect(r.isError, isTrue);
    expect(r.message, 'KYC verification required.');
    expect(AppState.instance.verificationPlan, isNull);
    expect(AppState.instance.isVerified, isFalse);
  });

  test('getMe applies a granted verification plan from the server', () async {
    ApiService.testTransport = (method, path, {body, money = false}) async {
      expect(method, 'GET');
      expect(path, '/users/me');
      return ApiResult<dynamic>.success(<String, dynamic>{
        'id': 'ML-10001',
        'name': 'Test One',
        'handle': 'testone',
        'level': 1,
        'status': 'active',
        'verified': true,
        'verification_plan': 'monthly',
        'verification_expires_at':
            DateTime.now().add(const Duration(days: 30)).toIso8601String(),
      });
    };
    final r = await ApiService.getMe();
    expect(r.isSuccess, isTrue);
    expect(AppState.instance.verificationPlan, VerificationPlanKind.monthly);
    expect(AppState.instance.isVerified, isTrue);
  });

  test('getMe clears the tick when the server revokes the plan', () async {
    AppState.instance.applyVerification(
      plan: VerificationPlanKind.monthly,
      expiresAt: DateTime.now().add(const Duration(days: 30)),
      grantedByAdmin: true,
    );
    expect(AppState.instance.isVerified, isTrue);
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.success(<String, dynamic>{
          'id': 'ML-10001',
          'name': 'Test One',
          'handle': 'testone',
          'level': 1,
          'status': 'active',
          'verified': false,
          'verification_plan': null,
          'verification_expires_at': null,
        });
    final r = await ApiService.getMe();
    expect(r.isSuccess, isTrue);
    expect(AppState.instance.verificationPlan, isNull);
    expect(AppState.instance.isVerified, isFalse);
  });
}
