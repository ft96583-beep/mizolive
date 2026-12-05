import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/services/api_service.dart';

/// Forced update — ApiService side (Dec 2026, Boss: no user may keep
/// using an old version, no 'Later' anywhere).
///
/// The server gate (HTTP 426 / error_code 'app_update_required')
/// must fire ApiService.onUpdateRequired so main.dart shows the
/// non-dismissible update dialog. Driven through the fake transport
/// (ApiService.testTransport), which short-circuits _request — the
/// error-code reporting runs on that path too, by design.
void main() {
  setUp(() {
    ApiService.testTransport = null;
    ApiService.onUpdateRequired = null;
  });

  tearDown(() {
    ApiService.testTransport = null;
    ApiService.onUpdateRequired = null;
  });

  test('appVersion matches the shipped version', () {
    expect(ApiService.appVersion, '1.2.3');
  });

  test('a 426 / app_update_required payload fires onUpdateRequired', () async {
    var fired = false;
    ApiService.onUpdateRequired = () => fired = true;
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.errorWithData(
          'This version of Mizo Live is too old. Please update to continue.',
          426,
          {'error_code': 'app_update_required'},
        );
    final r = await ApiService.deleteAccount();
    expect(r.isError, isTrue);
    expect(fired, isTrue);
  });

  test('other error codes do not fire onUpdateRequired', () async {
    var fired = false;
    ApiService.onUpdateRequired = () => fired = true;
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.errorWithData(
          'Forbidden',
          403,
          {'error_code': 'account_blocked'},
        );
    final r = await ApiService.deleteAccount();
    expect(r.isError, isTrue);
    expect(fired, isFalse);
  });

  test('a successful response does not fire onUpdateRequired', () async {
    var fired = false;
    ApiService.onUpdateRequired = () => fired = true;
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.success(<String, dynamic>{'deleted': true});
    final r = await ApiService.deleteAccount();
    expect(r.isSuccess, isTrue);
    expect(fired, isFalse);
  });

  test('an error without an error_code does not fire onUpdateRequired', () async {
    var fired = false;
    ApiService.onUpdateRequired = () => fired = true;
    ApiService.testTransport = (method, path, {body, money = false}) async =>
        ApiResult<dynamic>.error('Server returned 500.', 500);
    final r = await ApiService.deleteAccount();
    expect(r.isError, isTrue);
    expect(fired, isFalse);
  });
}
