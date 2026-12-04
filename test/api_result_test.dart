import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/services/api_service.dart';

void main() {
  test('ApiResult success carries data', () {
    final r = ApiResult<int>.success(5);
    expect(r.isSuccess, isTrue);
    expect(r.data, 5);
  });

  test('ApiResult error keeps message and status code', () {
    final r = ApiResult<int>.error('boom', 404);
    expect(r.isError, isTrue);
    expect(r.isNotFound, isTrue);
    expect(r.message, 'boom');
  });

  test('ApiResult error preserves backend payload for auth routing', () {
    final payload = <String, dynamic>{'needs_verification': true, 'target': 'u***@mail.test'};
    final r = ApiResult<Map<String, dynamic>>.errorWithData('Verify your account', 401, payload);
    expect(r.isError, isTrue);
    expect(r.statusCode, 401);
    expect(r.data, payload);
  });

  test('ApiResult unavailable is not success', () {
    final r = ApiResult<int>.unavailable();
    expect(r.isUnavailable, isTrue);
    expect(r.isSuccess, isFalse);
  });
}
