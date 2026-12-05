import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/app_config.dart';
import '../data/catalog.dart';
import '../data/chat_request.dart';
import '../data/live_goal.dart';
import '../state/app_state.dart';
import 'certificate_pinning.dart';
import 'secure_store.dart';
import 'security.dart';

/// ============================================================
///  PAK LIVE — API CONFIGURATION  (the ONLY place to connect)
/// ============================================================
/// Live hone ke liye sirf do cheezen chahiye:
///  1. [ApiConfig.baseUrl] mein backend ka address.
///  2. Payment gateway keys — dekho services/payment_service.dart
///     (PaymentConfig). Keys milte hi recharge / Premium / gifts ke
///     payment flows khud live ho jayenge; app mein koi aur
///     tabdeeli nahi karni paregi.
/// ============================================================
class ApiConfig {
  ApiConfig._();

  /// Backend base URL (2026-12-05, Build 12 fix): live API root.
  /// The API lives under /v1/* (index.php routes /v1/* to api/;
  /// bare paths do NOT reach the API — /config is even 403'd by
  /// .htaccess, which protects the config/ directory). The old
  /// base 'https://mizolive.store' (with a comment claiming the
/// front controller strips /v1) made EVERY app call fail live,
/// so no server config ever loaded and the Google button never
/// appeared. All API paths below are appended as-is to this base.
  static const String baseUrl =
      'https://mizolive.store/v1';

  /// Optional bearer/API key the backend may require.
  static const String apiKey = '';

  /// Certificate pinning (Batch 11, APK hardening): PEM of the
  /// backend server certificate (or its CA) to pin to. EMPTY =
  /// pinning off — the platform's default trust store validates
  /// the chain. When Boss supplies the backend certificate, paste
  /// its PEM here and the app trusts ONLY that certificate (any
  /// other chain, even a "valid" one, is rejected). NEVER paste a
  /// fake or example PEM — an unmatched pin bricks every call.
  static const String pinnedCertificatePem = '';

  /// Client ka testing usool: jab tak backend connect nahi,
  /// OTP screen mukammal 4-digit code qabool karti hai
  /// taake client har flow review kar sake. Backend connect
  /// hote hi (baseUrl set) verification hamesha server se hoti
  /// hai. Agar is se pehle sakhti chahiye to isay false kar dein —
  /// phir backend ke baghair login "unavailable" dikhayega.
  static const bool allowReviewAuth = false;

  static const Duration timeout = Duration(seconds: 12);

  static bool get isConfigured => baseUrl.isNotEmpty;
}

/// Typed result of every API call. Screens MUST handle all three:
/// success (data), unavailable (service abhi live nahi — paisay
/// walay flows ke liye), error (backend configured hai lekin call
/// fail hui — retry wala error state).
enum ApiStatus { success, unavailable, error }

class ApiResult<T> {
  final ApiStatus status;
  final T? data;
  final String message;

  /// HTTP status when the server answered (null when the call
  /// never reached the server). Screens use it for 404
  /// fallbacks — e.g. a new contract endpoint that the deployed
  /// backend does not serve yet.
  final int? statusCode;
  const ApiResult._(this.status, this.data, this.message, [this.statusCode]);
  factory ApiResult.success(T data) => ApiResult._(ApiStatus.success, data, '');
  factory ApiResult.unavailable([
    String message = 'This service is not available yet.',
  ]) => ApiResult._(ApiStatus.unavailable, null, message);
  factory ApiResult.error([
    String message = 'Something went wrong. Please try again.',
    int? statusCode,
  ]) => ApiResult._(ApiStatus.error, null, message, statusCode);
  factory ApiResult.errorWithData(String message, int? statusCode, T? data) =>
      ApiResult._(ApiStatus.error, data, message, statusCode);
  bool get isSuccess => status == ApiStatus.success;
  bool get isUnavailable => status == ApiStatus.unavailable;
  bool get isError => status == ApiStatus.error;
  bool get isNotFound => statusCode == 404;
}

/// One Agora RTC token from the token endpoint (Batch 13).
/// The token is short-lived (server `expires_in`, default 3600s)
/// and bound to one channel + the signed-in user's own uid.
/// `appId` comes from the same response — the app NEVER hard-codes
/// an Agora App ID; it always uses the backend's active credential.
class AgoraToken {
  final String token;
  final String channel;
  final int uid;
  final String appId;
  final int expiresIn;
  const AgoraToken({
    required this.token,
    required this.channel,
    required this.uid,
    required this.appId,
    required this.expiresIn,
  });

  static AgoraToken? fromJson(Map<String, dynamic> j) {
    final token = '${j['token'] ?? ''}'.trim();
    final channel = '${j['channel'] ?? ''}'.trim();
    final appId = '${j['app_id'] ?? ''}'.trim();
    final uid = (j['uid'] as num?)?.toInt();
    if (token.isEmpty || channel.isEmpty || appId.isEmpty || uid == null)
      return null;
    return AgoraToken(
      token: token,
      channel: channel,
      uid: uid,
      appId: appId,
      expiresIn: (j['expires_in'] as num?)?.toInt() ?? 3600,
    );
  }
}

/// Abstraction for session-token persistence. The token must NOT be
/// kept in plain shared preferences; the production implementation
/// (platform secure storage) arrives with the backend phase.
abstract class AuthTokenStore {
  Future<void> save(String token);
  Future<String?> read();
  Future<void> clear();
}

/// Batch 11 — the production token store: flutter_secure_storage
/// (Android: custom cipher storage, AES-256-GCM, key in the Android
/// Keystore; iOS: Keychain). The session token lives ONLY here —
/// never in SharedPreferences, never in a log.
/// (flutter_secure_storage 11 removed the encryptedSharedPreferences
/// option — the Jetpack backend is gone; cipher storage is now the
/// only Android backend, so default options are correct.)
class SecureTokenStore implements AuthTokenStore {
  static const _key = 'mizolive_session_token';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  void _logFallback(String op) {
    if (kDebugMode) {
      debugPrint('SecureTokenStore: $op fell back (secure storage unavailable)');
    }
  }

  @override
  Future<void> save(String token) async {
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {
      // Secure storage unavailable (web harness / emulator without
      // a keystore) — the in-memory token still works for the
      // session; it simply does not survive a restart.
      _logFallback('save');
    }
  }

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      _logFallback('read');
      return null;
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      _logFallback('clear');
    }
  }
}

/// Test-only transport override (Batch 15 test fixes).
///
/// A handler that answers an API call without touching the
/// network. It receives the same method/path/body the real
/// transport would send and returns the wire-shaped result
/// ([ApiResult] over the decoded `data` payload, exactly like
/// [_request] returns) — or `null` to fall through to the real
/// transport. The app never sets it, so production behaviour is
/// byte-for-byte unchanged while it stays `null` (the default).
/// Widget tests install a fake backend here (see
/// test/api_fake.dart): the live backend at [ApiConfig.baseUrl]
/// is not reachable from the test runner, and demo mode no
/// longer exists now that the base URL is configured.
typedef ApiTestTransport = Future<ApiResult<dynamic>?> Function(
  String method,
  String path, {
  Map<String, dynamic>? body,
  bool money,
});

/// The single API layer for the whole app. Every screen's data
/// flows through here — no screen talks to the network directly
/// and no screen invents its own data.
///
/// Wire format (backend contract):
///   success: { "ok": true,  "data": ... }
///   failure: { "ok": false, "error": "..." }
class ApiService {
  ApiService._();

  /// The running app's version (pubspec 1.2.3+6; Settings shows
  /// '1.2.3'). Sent as X-App-Version on every call so the server
  /// gate (AppVersionGate) can reject builds below the admin's
  /// min_app_version. main.dart compares this same value against
  /// /config — keep it in sync with pubspec.yaml on release.
  static const String appVersion = '1.2.3';

  /// Set when a password login is refused because the account
  /// is unverified: the email/phone the OTP code goes to. The
  /// login screen reads (and clears) it to open OTP verification.
  static String? pendingVerificationTarget;

  /// Test-only transport override — see [ApiTestTransport].
  /// `null` (the default) = the real HttpClient transport.
  static ApiTestTransport? testTransport;

  static String? _sessionToken;
  static final AuthTokenStore _tokenStore = SecureTokenStore();

  /// Batch 12 — admin block hook. Set by main.dart: jab bhi koi
  /// server response bataye ke is account ko admin ne block kar
  /// diya hai (GET /users/me `status: 'blocked'`, login/OTP
  /// response ke user `status`, ya 403 + error_code
  /// 'account_blocked'), ye callback chalta hai — main.dart foran
  /// sign-out kar ke "Aap ka account block kar diya gaya hai"
  /// popup dikhata hai.
  static void Function()? onAccountBlocked;

  /// Called when the server answers 401 to a signed-in request
  /// (token expired / revoked). main.dart signs the user out and
  /// shows the login screen.
  static void Function()? onSessionExpired;

  /// Called when the server refuses this build (HTTP 426, or a
  /// payload with error_code 'app_update_required'): the running
  /// version is below the admin's min_app_version. main.dart
  /// shows the non-dismissible force-update dialog.
  static void Function()? onUpdateRequired;

  /// Fire [onUpdateRequired] when a backend payload carries the
  /// force-update error code. Called from the real transport AND
  /// the test-transport short-circuit, so widget tests can drive
  /// it with a fake 426 payload.
  static void _reportUpdateRequiredIfAny(Object? payload) {
    if (payload is Map<String, dynamic> &&
        payload['error_code'] == 'app_update_required') {
      onUpdateRequired?.call();
    }
  }

  /// True when a decoded server payload marks the account blocked.
  /// Accepts `status` / `account_status` == 'blocked' (or
  /// 'banned' / 'suspended') on the payload itself or on a nested
  /// `user` object (login / OTP responses).
  static bool _isBlockedPayload(Map<String, dynamic> d) {
    bool blockedValue(Object? v) {
      final s = '${v ?? ''}'.trim().toLowerCase();
      return s == 'blocked' || s == 'banned' || s == 'suspended';
    }

    if (blockedValue(d['status']) || blockedValue(d['account_status']))
      return true;
    final user = d['user'];
    if (user is Map) {
      final u = user.cast<String, dynamic>();
      if (blockedValue(u['status']) || blockedValue(u['account_status']))
        return true;
    }
    return false;
  }

  static void _reportBlockedIfAny(Map<String, dynamic> d) {
    if (_isBlockedPayload(d)) onAccountBlocked?.call();
  }

  /// Batch 11 — restore the saved session at startup (called from
  /// main() before the first frame). No token = signed out.
  /// Batch 14 — also restores a previously learned certificate
  /// pin (TOFU) so pinning is active from the first call.
  static Future<void> init() async {
    _sessionToken = await _tokenStore.read();
    await CertificatePinner.loadStoredPin();
  }

  /// Batch 11 — sign out: forget the token in memory AND in
  /// secure storage. Called from the logout path (main.dart).
  /// Bumped every time the session changes (sign-out or a new
  /// token). A request remembers the value it started with; if it
  /// differs when the response arrives, the answer belongs to a
  /// previous account and is discarded instead of being applied.
  static int _sessionGeneration = 0;
  static int get sessionGeneration => _sessionGeneration;

  static Future<void> signOut() async {
    _sessionGeneration++;
    // API integration A12: tell the server to revoke this token
    // (H20) before dropping it locally — best-effort; a failed
    // logout must never block the local sign-out.
    final token = _sessionToken;
    _sessionToken = null;
    await _tokenStore.clear();
    if (token != null && token.isNotEmpty && ApiConfig.isConfigured) {
      try {
        await _request('POST', '/auth/logout');
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------
  // Push notifications — FCM device token (2026-11-29 §11).
  // POST /push/token (backend strips the optional /v1 prefix, so
  // this is the same endpoint as POST /v1/push/token): the
  // signed-in user's device token, user-isolated on the server.
  // 401 when signed out — the caller (PushService) only calls
  // this while signed in.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> registerPushToken(String token) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request(
      'POST',
      '/push/token',
      body: {'token': token, 'platform': 'android'},
    );
    return r.isSuccess
        ? ApiResult.success(true)
        : ApiResult.error(r.message, r.statusCode);
  }

  /// DELETE /push/token — unregister on sign-out so a signed-out
  /// phone stops receiving that account's pushes. Best-effort:
  /// the server also moves tokens between users and cleans up
  /// dead ones, so a missed delete is never fatal.
  static Future<ApiResult<bool>> unregisterPushToken(String token) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('DELETE', '/push/token', body: {'token': token});
    return r.isSuccess
        ? ApiResult.success(true)
        : ApiResult.error(r.message, r.statusCode);
  }

  /// Single place a token is ever set: memory + secure storage.
  /// Fire-and-forget on purpose — login must not fail because
  /// the keystore is briefly busy; the memory token still works
  /// for this session.
  static void _setToken(String token) {
    // API integration A9 (M2): an empty token must never replace a
    // live session — the honeypot 201 path used to clear it.
    if (token.isEmpty) return;
    if (token != _sessionToken) _sessionGeneration++;
    _sessionToken = token;
    unawaited(_tokenStore.save(token));
  }

  // ---------------------------------------------------------------
  // API integration A1/A2 — request identity.
  // [_newUuid] builds a RFC 4122 v4 UUID from Random.secure (no
  // uuid package in pubspec). [_deviceId] is a stable per-install
  // id in secure storage, sent as X-Device-Id on every call and as
  // device_id in auth bodies so the server can bind sessions.
  // ---------------------------------------------------------------
  static String _newUuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80; // variant 10xx
    final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  static String? _deviceIdCache;

  static Future<String> _deviceId() async {
    if (_deviceIdCache != null) return _deviceIdCache!;
    var id = await SecureLocalStore.read('mizolive_device_id');
    if (id == null || id.isEmpty) {
      id = _newUuid();
      await SecureLocalStore.write('mizolive_device_id', id);
    }
    _deviceIdCache = id;
    return id;
  }

  /// Batch 11 — the backend address must be HTTPS. A plain-http
  /// base URL is refused before any request (and before any token
  /// could travel over it). Empty = not configured (demo mode).
  static bool _baseUrlOk() {
    if (!ApiConfig.isConfigured) return true;
    final base = Uri.tryParse(ApiConfig.baseUrl);
    return base != null && base.scheme == 'https' && base.host.isNotEmpty;
  }

  /// Batch 11 — certificate pinning (see [ApiConfig.pinnedCertificatePem]).
  /// No pin configured → the platform default trust store (normal
  /// validation). Pin configured → a context trusting ONLY that
  /// certificate, and every other chain is rejected outright.
  /// Batch 14 — the pin is the compile-time PEM when set, else
  /// the PEM learned from /config (`ssl_cert_pem`, TOFU — see
  /// CertificatePinner). Either way, a fake/example PEM is never
  /// pasted: an unmatched pin bricks every call.
  static SecurityContext? _pinnedContext() {
    final pem = ApiConfig.pinnedCertificatePem.isNotEmpty
        ? ApiConfig.pinnedCertificatePem
        : CertificatePinner.pinnedPem;
    if (pem.isEmpty) return null;
    final ctx = SecurityContext(withTrustedRoots: false);
    ctx.setTrustedCertificatesBytes(utf8.encode(pem));
    return ctx;
  }

  /// Batch 14 — true when any certificate pin is active
  /// (compile-time PEM or learned PEM).
  static bool get _pinActive =>
      ApiConfig.pinnedCertificatePem.isNotEmpty || CertificatePinner.hasPin;

  /// Batch 14 — money calls fail CLOSED while the backend is
  /// configured but no certificate pin has been learned yet
  /// (see CertificatePinner.moneyCallAllowed).
  static bool get _moneyAllowed => CertificatePinner.moneyCallAllowed(
    backendConfigured: ApiConfig.isConfigured,
    pinKnown: _pinActive,
  );

  static HttpClient _newClient() {
    final client = HttpClient(context: _pinnedContext())
      ..connectionTimeout = ApiConfig.timeout;
    if (_pinActive) {
      // With a pin, an untrusted chain is never acceptable.
      client.badCertificateCallback = (_, __, ___) => false;
    }
    return client;
  }

  // ---------------------------------------------------------------
  // Transport (dart:io HttpClient — zero third-party packages)
  // ---------------------------------------------------------------
  static Future<ApiResult<dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool money = false,
  }) async {
    final test = testTransport;
    if (test != null) {
      final fake = await test(method, path, body: body, money: money);
      if (fake != null) {
        _reportUpdateRequiredIfAny(fake.data);
        return fake;
      }
    }
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Backend is not connected yet.');
    if (!_baseUrlOk())
      return ApiResult.error('The server address must use HTTPS.');
    // Batch 14 — fail-closed: money calls need a learned pin.
    if (money && !_moneyAllowed)
      return ApiResult.error(CertificatePinner.pinMissingMessage);
    final client = _newClient();
    final startGeneration = _sessionGeneration;
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}$path');
      final req = switch (method) {
        'GET' => await client.getUrl(uri),
        'DELETE' => await client.deleteUrl(uri),
        _ => await client.postUrl(uri),
      };
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // Forced-update gate: the server rejects authenticated calls
      // from builds below min_app_version (HTTP 426).
      req.headers.set('X-App-Version', appVersion);
      // API integration A2: stable per-install device id.
      req.headers.set('X-Device-Id', await _deviceId());
      // API integration A1 (B8): a fresh UUID v4 per money call —
      // the server replays a completed key for 24 h instead of
      // charging twice (double-tap / network retry).
      if (money) req.headers.set('Idempotency-Key', _newUuid());
      if (ApiConfig.apiKey.isNotEmpty)
        req.headers.set('X-Api-Key', ApiConfig.apiKey);
      if (_sessionToken != null)
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_sessionToken',
        );
      if (body != null) req.write(jsonEncode(body));
      final res = await req.close().timeout(ApiConfig.timeout);
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(ApiConfig.timeout);
      // The account changed while this request was in flight:
      // never let the old account's answer touch the new session.
      if (startGeneration != _sessionGeneration) {
        return ApiResult.error('Your session changed. Please try again.');
      }
      if (res.statusCode == 401 && _sessionToken != null && !path.startsWith('/auth/')) {
        onSessionExpired?.call();
      }
      // Server gate: this build is below min_app_version — even
      // with an empty body, the version is too old to continue.
      if (res.statusCode == 426) onUpdateRequired?.call();
      final httpOk = res.statusCode >= 200 && res.statusCode < 300;
      if (text.isEmpty) {
        return httpOk
            ? ApiResult.success(null)
            : ApiResult.error('Server returned ${res.statusCode}.', res.statusCode);
      }
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        _reportUpdateRequiredIfAny(decoded);
        // A body-level `ok:true` must never override an HTTP failure.
        if (decoded['error_code'] == 'account_blocked') onAccountBlocked?.call();
        if (httpOk && decoded['ok'] == true) return ApiResult.success(decoded['data']);
        return ApiResult.errorWithData(
          '${decoded['error'] ?? decoded['message'] ?? 'Request failed (${res.statusCode}).'}',
          res.statusCode,
          decoded,
        );
      }
      if (!httpOk) return ApiResult.errorWithData('Server returned ${res.statusCode}.', res.statusCode, decoded);
      return ApiResult.success(decoded);
    } on TimeoutException {
      return ApiResult.error(
        'The server took too long to respond. Please try again.',
      );
    } on SocketException {
      return ApiResult.error(
        'Could not reach the server. Check your connection and try again.',
      );
    } on TlsException {
      // Pinned certificate mismatch or a bad HTTPS handshake.
      return ApiResult.error(
        'Secure connection failed. Please update the app or try again later.',
      );
    } on FormatException {
      // The server answered with something that is not JSON
      // (an HTML error page, a proxy page, a PHP warning...).
      return ApiResult.error('The server sent an unexpected reply. Please try again.');
    } catch (_) {
      return ApiResult.error();
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _listOf(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
    return const [];
  }

  /// Multipart upload (KYC documents, post media) — dart:io has
  /// no built-in multipart helper, so the body is built by hand:
  /// text fields + file parts under one boundary. Used only when
  /// the backend is connected; demo mode never reaches here.
  static Future<ApiResult<dynamic>> _multipart(
    String path,
    Map<String, String> fields,
    Map<String, String> files, {
    bool money = false,
  }) async {
    final test = testTransport;
    if (test != null) {
      final fake = await test('MULTIPART', path, body: fields, money: money);
      if (fake != null) {
        _reportUpdateRequiredIfAny(fake.data);
        return fake;
      }
    }
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Backend is not connected yet.');
    if (!_baseUrlOk())
      return ApiResult.error('The server address must use HTTPS.');
    // Batch 14 — fail-closed: money calls need a learned pin.
    if (money && !_moneyAllowed)
      return ApiResult.error(CertificatePinner.pinMissingMessage);
    final boundary = '----mizolive${DateTime.now().microsecondsSinceEpoch}';
    final client = _newClient();
    final startGeneration = _sessionGeneration;
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}$path');
      final req = await client.postUrl(uri);
      req.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // Forced-update gate: the server rejects authenticated calls
      // from builds below min_app_version (HTTP 426).
      req.headers.set('X-App-Version', appVersion);
      // API integration A2: stable per-install device id.
      req.headers.set('X-Device-Id', await _deviceId());
      // API integration A1 (B8): fresh UUID v4 per money call.
      if (money) req.headers.set('Idempotency-Key', _newUuid());
      if (ApiConfig.apiKey.isNotEmpty)
        req.headers.set('X-Api-Key', ApiConfig.apiKey);
      if (_sessionToken != null)
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_sessionToken',
        );
      void writeText(String text) => req.write(text);
      fields.forEach((name, value) {
        writeText(
          '--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n',
        );
      });
      for (final entry in files.entries) {
        final file = File(entry.value);
        if (!await file.exists()) {
          return ApiResult.error('Selected upload file is no longer available.');
        }
        final fileName = entry.value.split(Platform.pathSeparator).last;
        writeText(
          '--$boundary\r\nContent-Disposition: form-data; name="${entry.key}"; filename="$fileName"\r\nContent-Type: application/octet-stream\r\n\r\n',
        );
        await req.addStream(file.openRead());
        writeText('\r\n');
      }
      writeText('--$boundary--\r\n');
      final res = await req.close().timeout(ApiConfig.timeout);
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(ApiConfig.timeout);
      // The account changed while this request was in flight:
      // never let the old account's answer touch the new session.
      if (startGeneration != _sessionGeneration) {
        return ApiResult.error('Your session changed. Please try again.');
      }
      final httpOk = res.statusCode >= 200 && res.statusCode < 300;
      if (res.statusCode == 401 && _sessionToken != null && !path.startsWith('/auth/')) {
        onSessionExpired?.call();
      }
      // Server gate: this build is below min_app_version — even
      // with an empty body, the version is too old to continue.
      if (res.statusCode == 426) onUpdateRequired?.call();
      if (text.isEmpty) {
        return httpOk ? ApiResult.success(null) : ApiResult.error('Server returned ${res.statusCode}.', res.statusCode);
      }
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        _reportUpdateRequiredIfAny(decoded);
        if (decoded['error_code'] == 'account_blocked') onAccountBlocked?.call();
        if (httpOk && decoded['ok'] == true) return ApiResult.success(decoded['data']);
        return ApiResult.errorWithData('${decoded['error'] ?? decoded['message'] ?? 'Request failed (${res.statusCode}).'}', res.statusCode, decoded);
      }
      if (!httpOk) return ApiResult.errorWithData('Server returned ${res.statusCode}.', res.statusCode, decoded);
      return ApiResult.success(decoded);
    } on TimeoutException {
      return ApiResult.error(
        'The server took too long to respond. Please try again.',
      );
    } on SocketException {
      return ApiResult.error(
        'Could not reach the server. Check your connection and try again.',
      );
    } catch (_) {
      return ApiResult.error();
    } finally {
      client.close(force: true);
    }
  }

  // ---------------------------------------------------------------
  // Auth — POST /auth/request-otp, POST /auth/verify-otp
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> requestOtp(String target) async {
    if (!ApiConfig.isConfigured) {
      // Review mode: no SMS/email is actually sent yet (no backend),
      // the OTP screen itself explains the testing rule.
      return ApiConfig.allowReviewAuth
          ? ApiResult.success(true)
          : ApiResult.unavailable('Sign-in service is not available yet.');
    }
    final r = await _request(
      'POST',
      '/auth/request-otp',
      body: {'target': target},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map && data['sent'] == false) {
      return ApiResult.error('Verification email could not be sent. Please try again later.');
    }
    return ApiResult.success(true);
  }

  static Future<ApiResult<bool>> verifyOtp(String target, String code) async {
    if (!ApiConfig.isConfigured) {
      if (!ApiConfig.allowReviewAuth)
        return ApiResult.unavailable('Sign-in service is not available yet.');
      // Review branch (disabled in production): only a complete
      // 4-digit code could pass; incomplete codes never pass.
      return code.length == 4
          ? ApiResult.success(true)
          : ApiResult.error('Please enter the complete 4-digit code.');
    }
    final r = await _request(
      'POST',
      '/auth/verify-otp',
      body: {'target': target, 'code': code, 'device_id': await _deviceId()},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map) _reportBlockedIfAny(data.cast<String, dynamic>());
    final token = data is Map ? '${data['token'] ?? ''}'.trim() : '';
    // API integration A10 (M3): an empty token means no account
    // was found for this target — say so plainly.
    if (token.isEmpty) return ApiResult.error('No account found for this number or email. Please register first.');
    _setToken(token);
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Password auth — POST /auth/login, POST /auth/register
  // Login identifier aik hi field hai: username, phone ya email —
  // jo bhi user type kare. Server tino ko pehchanta hai.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> loginWithPassword(
    String identifier,
    String password,
  ) async {
    if (!ApiConfig.isConfigured) {
      if (!ApiConfig.allowReviewAuth)
        return ApiResult.unavailable('Sign-in service is not available yet.');
      // Review mode (client testing rule): mukammal credentials
      // qabool hain; backend connect hote hi asal checking server
      // par hogi — app kabhi khud password store nahi karti.
      return (identifier.trim().length >= 3 && password.length >= 4)
          ? ApiResult.success(true)
          : ApiResult.error(
              'Please enter your username, phone or email and your password.',
            );
    }
    final r = await _request(
      'POST',
      '/auth/login',
      body: {
        'identifier': identifier.trim(),
        'password': password,
        'device_id': await _deviceId(),
      },
    );
    if (!r.isSuccess) {
      // Preserve the backend error payload so unverified-account
      // routing can use its actual target instead of losing it.
      final d = r.data;
      if (d is Map && d['needs_verification'] == true) {
        pendingVerificationTarget = '${d['target'] ?? ''}';
      }
      return ApiResult.errorWithData(r.message, r.statusCode, r.data);
    }
    final data = r.data;
    if (data is Map) _reportBlockedIfAny(data.cast<String, dynamic>());
    final token = data is Map ? '${data['token'] ?? ''}'.trim() : '';
    if (token.isEmpty) return ApiResult.error('Login response did not include a valid authentication token.');
    _setToken(token);
    return ApiResult.success(true);
  }

  /// Google sign-in: the app sends Google's ID token; the server
  /// verifies it and returns true when a new account was created.
  static Future<ApiResult<bool>> loginWithGoogle(String idToken) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Sign-in service is not available yet.');
    final r = await _request(
      'POST',
      '/auth/google',
      body: {'id_token': idToken, 'device_id': await _deviceId()},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map) {
      final map = data.cast<String, dynamic>();
      _reportBlockedIfAny(map);
      final token = '${map['token'] ?? ''}'.trim();
      if (token.isEmpty) return ApiResult.error('Google sign-in response did not include a valid authentication token.');
      _setToken(token);
      final user = map['user'];
      if (user is Map) {
        final u = user.cast<String, dynamic>();
        AppState.instance.applyServerProfile(name: '${u['name'] ?? ''}', handle: '@${u['username'] ?? u['handle'] ?? ''}', id: '${u['id'] ?? ''}');
      }
      return ApiResult.success(map['is_new_user'] == true);
    }
    return ApiResult.error('Google sign-in failed. Try again.');
  }

  static Future<ApiResult<bool>> registerWithPassword({
    required String name,
    required String username,
    required String contact,
    required bool contactIsPhone,
    required String password,
    String? referralCode,
  }) async {
    if (!ApiConfig.isConfigured) {
      if (!ApiConfig.allowReviewAuth)
        return ApiResult.unavailable('Sign-up service is not available yet.');
      return ApiResult.success(true);
    }
    final r = await _request(
      'POST',
      '/auth/register',
      body: {
        'name': name,
        'username': username,
        if (contactIsPhone) 'phone': contact else 'email': contact,
        'password': password,
        'device_id': await _deviceId(),
        if (referralCode != null && referralCode.trim().isNotEmpty)
          'referral_code': referralCode.trim(),
      },
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map) _reportBlockedIfAny(data.cast<String, dynamic>());
    if (data is Map && data['token'] != null) _setToken('${data['token']}');
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Profile — GET /users/me
  // ---------------------------------------------------------------
  /// POST (money endpoint, path obfuscated — see
  /// SecureEndpoints). The user paid in their banking app and
  /// submits the transaction ID (numbers only) + required
  /// screenshot; the admin verifies it.
  // ---------------------------------------------------------------
  // Manual top-up request (Batch 3).
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> submitTopUpRequest({
    required String methodId,
    required int amountRs,
    required int coins,
    required String transactionId,
    required String? screenshotPath,
    String purpose = 'recharge',
    String itemTitle = '',
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Top-up service is not connected yet.');
    // P14 (2026-11-29): the backend REQUIRES the payment screenshot
    // as a real multipart FILE (field `screenshot`) — the old
    // has_screenshot flag alone gets HTTP 400. No file, no request.
    if (screenshotPath == null || screenshotPath.isEmpty) {
      return ApiResult.error('Payment screenshot is required.');
    }
    final r = await _multipart(
      SecureEndpoints.topUpPath,
      {
        'method_id': methodId,
        'amount_rs': amountRs.toString(),
        'coins': coins.toString(),
        'transaction_id': transactionId.trim(),
        'purpose': purpose,
        if (itemTitle.isNotEmpty) 'item_title': itemTitle,
      },
      {'screenshot': screenshotPath},
      money: true,
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  // ---------------------------------------------------------------
  // Market report — POST /market/reports (Batch 5). The user picks
  // a reason first; the report reaches the admin. Unconnected: the
  // report is stored locally (pending) instead.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> reportMarketListing({
    required String listingId,
    required String reason,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Report service is not connected yet.');
    final r = await _request(
      'POST',
      '/market/reports',
      body: {'listing_id': listingId, 'reason': reason},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Support tickets (Batch 12+13 build, 2026-11-29). The user
  // files a ticket from the Support screen; the admin answers it
  // in the panel's Support Queue. LIVE since the 2026-11-29
  // backend audit: POST /support/tickets -> 201 (ticket #1,
  // open) and GET /support/tickets/mine -> 200 were verified
  // end-to-end against the real backend (ticket, admin reply,
  // assign, close). Contract: POST {category, subject, message}
  // -> data {id}; GET /mine -> data = list of ticket maps.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> createSupportTicket({
    required String category,
    required String subject,
    required String message,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Support service is not connected yet.');
    final r = await _request(
      'POST',
      '/support/tickets',
      body: {
        'category': category,
        'subject': subject.trim(),
        'message': message.trim(),
      },
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  static Future<ApiResult<List<Map<String, dynamic>>>>
  getMySupportTickets() async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Support service is not connected yet.');
    final r = await _request('GET', '/support/tickets/mine');
    if (!r.isSuccess) return ApiResult.error(r.message);
    // API integration A4 (B5): the backend returns a map
    // {items, limit, offset, total}, not a bare list.
    final d = r.data;
    if (d is Map) return ApiResult.success(_listOf(d['items']));
    return ApiResult.success(_listOf(d));
  }

  // ---------------------------------------------------------------
  // Chat history — GET /chats/:id/messages (API integration A13).
  // The app used to send messages but never load server history,
  // so a fresh install saw an empty thread. Bare list of
  // mizo_chat_message_json: {id, from_id, to_id, text, is_voice,
  // voice_url, voice_duration_sec, read_at, created_at} — newest
  // first, limit 1–50 (default 20).
  // ---------------------------------------------------------------
  static Future<ApiResult<List<Map<String, dynamic>>>> getChatMessages(
    String peerId, {
    int limit = 20,
  }) async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable('Messaging service is not connected yet.');
    }
    final r = await _request(
      'GET',
      '/chats/${Uri.encodeComponent(peerId)}/messages?limit=$limit',
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data));
  }

  // ---------------------------------------------------------------
  // Chat message request — POST /chats/requests (Batch 5). The
  // first message to a stranger goes as a request; the recipient
  // accepts or rejects it. Unconnected: stored locally instead.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> sendMessageRequest({
    required String peerId,
    required String message,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Messaging service is not connected yet.');
    final r = await _request(
      'POST',
      '/chats/requests',
      body: {'peer_id': peerId, 'message': message},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Chat message requests — list / accept / reject (2026-11-30
  // app-backend wiring). The server owns the queue: GET returns
  // pending incoming + outgoing requests; accept seeds the
  // opening message as the first message of the thread
  // server-side. Until the backend is connected the requests
  // live on this device (AppState, SharedPreferences).
  // ---------------------------------------------------------------
  static Future<
    ApiResult<({List<ChatRequest> incoming, List<ChatRequest> outgoing})>
  >
  getChatRequests() async {
    if (!ApiConfig.isConfigured)
      return ApiResult.success((incoming: <ChatRequest>[], outgoing: <ChatRequest>[]));
    final r = await _request('GET', '/chats/requests');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    return ApiResult.success((
      incoming: _listOf(d['incoming'])
          .map((m) => _chatRequestFromServer(m, outgoing: false))
          .whereType<ChatRequest>()
          .toList(),
      outgoing: _listOf(d['outgoing'])
          .map((m) => _chatRequestFromServer(m, outgoing: true))
          .whereType<ChatRequest>()
          .toList(),
    ));
  }

  /// Server shape: {id, from: {host}, to: {host}, message,
  /// status, created_at}. Incoming = peer is `from`, outgoing =
  /// peer is `to`.
  static ChatRequest? _chatRequestFromServer(
    Map<String, dynamic> j, {
    required bool outgoing,
  }) {
    final peer = (j[outgoing ? 'to' : 'from'] as Map?)?.cast<String, dynamic>();
    if (peer == null) return null;
    final id = '${j['id'] ?? ''}';
    final peerId = '${peer['id'] ?? ''}';
    final peerName = '${peer['name'] ?? ''}';
    if (id.isEmpty || peerId.isEmpty || peerName.isEmpty) return null;
    final statusRaw = '${j['status'] ?? 'pending'}';
    final status = ChatRequestStatus.values.firstWhere(
      (e) => e.name == statusRaw,
      orElse: () => ChatRequestStatus.pending,
    );
    final created = DateTime.tryParse('${j['created_at'] ?? ''}');
    return ChatRequest(
      id: id,
      peerId: peerId,
      peerName: peerName,
      peerUsername: '${peer['username'] ?? ''}',
      message: '${j['message'] ?? ''}',
      outgoing: outgoing,
      status: status,
      createdAtMs: created?.millisecondsSinceEpoch ?? 0,
    );
  }

  static Future<ApiResult<bool>> acceptChatRequest(String requestId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/chats/requests/$requestId/accept');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> rejectChatRequest(String requestId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/chats/requests/$requestId/reject');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  // ---------------------------------------------------------------
  // App config — GET /config (admin-managed values: reward
  // amounts & terms, seat bands). Unconnected: local defaults.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> getAppConfig() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(const {});
    final r = await _request('GET', '/config');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    // Batch 14 — TOFU pin bootstrap: /config itself is the one
    // call that runs on platform trust; its `ssl_cert_pem`
    // (when the admin set it) becomes the pin for every later
    // call. No pin in the config = money calls stay fail-closed
    // until the admin sets it.
    CertificatePinner.learnPin(data['ssl_cert_pem']?.toString());
    return ApiResult.success(data);
  }

  // ---------------------------------------------------------------
  // Profile — GET /users/me
  // ---------------------------------------------------------------
  /// Account deletion (required by Google Play): DELETE /users/me.
  /// The backend must erase or anonymise the account and revoke
  /// its tokens, then answer `{ok:true}`.
  /// API integration A5 (B6): the backend requires proof — the
  /// current password, or a fresh Google ID token for Google-created
  /// accounts (their password is a random hash nobody knows).
  static Future<ApiResult<dynamic>> deleteAccount({
    String? password,
    String? googleIdToken,
  }) async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable('Backend is not connected yet.');
    }
    return _request(
      'DELETE',
      '/users/me',
      body: {
        if (password != null && password.isNotEmpty) 'password': password,
        if (googleIdToken != null && googleIdToken.isNotEmpty)
          'google_id_token': googleIdToken,
      },
    );
  }

  /// Report a user: POST /users/:id/report {reason}.
  static Future<ApiResult<dynamic>> reportUser(String userId, String reason) async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable('Backend is not connected yet.');
    }
    return _request(
      'POST',
      '/users/${Uri.encodeComponent(userId)}/report',
      body: {'reason': reason},
    );
  }

  /// Block a user: POST /users/:id/block.
  static Future<ApiResult<dynamic>> blockUser(String userId) async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable('Backend is not connected yet.');
    }
    return _request('POST', '/users/${Uri.encodeComponent(userId)}/block');
  }

  static Future<ApiResult<Map<String, dynamic>>> getMe() async {
    if (!ApiConfig.isConfigured) {
      final s = AppState.instance;
      return ApiResult.success({
        'name': s.userName,
        'handle': s.userHandle,
        'id': s.userId,
        'level': s.userLevel,
        'coins': s.coins,
        'diamonds': s.diamonds,
      });
    }
    final r = await _request('GET', '/users/me');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    // Batch 12 — admin block: server ke `status: 'blocked'` par
    // foran sign-out + popup (callback main.dart mein hai).
    // API integration A11 (M7): user_me_json DOES return `status`
    // (and `google_linked`) — the old "not yet added" note was stale.
    _reportBlockedIfAny(d);
    // Agency + payout wiring (2026-11-29): the /users/me
    // result used to be discarded (main.dart called getMe and
    // threw the profile away). Apply it now — name/handle/level
    // AND the agency-holder flag, which is what the ID-transfer
    // gate reads (AppState.canUseIdTransfer). A missing key
    // leaves the local value alone; it never clears it.
    AppState.instance.applyServerProfile(
      name: d['name']?.toString(),
      handle: d['handle']?.toString() ?? d['username']?.toString(),
      id: d['id']?.toString() ?? d['public_id']?.toString(),
      level: (d['level'] as num?)?.toInt(),
      age: (d['age'] as num?)?.toInt(),
      gender: d['gender']?.toString(),
    );
    final holder = d['is_agency_holder'];
    if (holder is bool) AppState.instance.setAgencyHolder(holder);
    if (holder is num) AppState.instance.setAgencyHolder(holder.toInt() != 0);
    if (holder is String)
      AppState.instance.setAgencyHolder(
        holder == '1' || holder.toLowerCase() == 'true',
      );
    // M6 follow-up (2026-12-05, Boss: proper working): the tick
    // must show after an admin grant — /users/me returns `verified`
    // + `verification_plan` (+ `verification_expires_at`), so sync
    // it here on every profile load. NEVER pass the whole `d` to
    // _applyVerificationJson: d['status'] is the ACCOUNT status
    // ('active'/'suspended'/'banned') and `d` has no `plan` key —
    // passing it would CLEAR the tick. Only an explicit small map
    // is applied. Ambiguous payloads (verified true but no plan,
    // or no verified flag at all) leave the local tick alone.
    final verPlan = d['verification_plan'];
    if (d['verified'] == true && verPlan is String && verPlan.isNotEmpty) {
      _applyVerificationJson(<String, dynamic>{
        'plan': verPlan,
        'expires_at': d['verification_expires_at'],
        'granted_by_admin': true,
      });
    } else if (d['verified'] == false || verPlan == null) {
      AppState.instance.applyVerification(plan: null);
    }
    return ApiResult.success(d);
  }

  /// POST /users/me — profile edits (name, username, bio, avatar).
  /// Unconnected: the edit is the user's own typed data and applies
  /// locally (AppState) — there is nothing to fake; connected: the
  /// server is the source of truth and its response is applied.
  // Batch 7 (F-15): WhatsApp + social links travel with the
  // profile update (whatsapp_number / facebook_url / instagram_url
  // / youtube_url) so the backend stores them once connected.
  static Future<ApiResult<bool>> updateProfile({
    String? name,
    String? handle,
    String? bio,
    int? age,
    String? gender,
    String? whatsappNumber,
    String? facebookUrl,
    String? instagramUrl,
    String? youtubeUrl,
  }) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request(
      'POST',
      '/users/me',
      body: {
        if (name != null) 'name': name,
        if (handle != null) 'username': handle,
        if (bio != null) 'bio': bio,
        if (age != null) 'age': age,
        if (gender != null) 'gender': gender,
        if (whatsappNumber != null) 'whatsapp_number': whatsappNumber,
        if (facebookUrl != null) 'facebook_url': facebookUrl,
        if (instagramUrl != null) 'instagram_url': instagramUrl,
        if (youtubeUrl != null) 'youtube_url': youtubeUrl,
      },
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    if (d is Map) {
      AppState.instance.applyServerProfile(
        name: d['name']?.toString(),
        handle: d['handle']?.toString() ?? d['username']?.toString(),
        id: d['id']?.toString(),
        level: (d['level'] as num?)?.toInt(),
        age: (d['age'] as num?)?.toInt(),
        gender: d['gender']?.toString(),
      );
    }
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Guest seats — POST /rooms/:id/seats/request|accept|decline
  // Multi-guest (TT Live style): a viewer requests a seat, the
  // host accepts or declines. Unconnected + review mode: the calls
  // succeed locally so the room state machine can be exercised;
  // the seat state itself always lives in RoomGuestController and
  // is never invented by this layer.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> requestSeat(
    String roomId,
    int seatIndex,
  ) async {
    if (!ApiConfig.isConfigured) {
      return ApiConfig.allowReviewAuth
          ? ApiResult.success(true)
          : ApiResult.unavailable(
              'Guest seats will be available when the service is connected.',
            );
    }
    final r = await _request(
      'POST',
      '/rooms/$roomId/seats/request',
      body: {'seat': seatIndex},
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> acceptSeat(
    String roomId,
    String userId,
    int seatIndex,
  ) async {
    if (!ApiConfig.isConfigured) {
      return ApiConfig.allowReviewAuth
          ? ApiResult.success(true)
          : ApiResult.unavailable(
              'Guest seats will be available when the service is connected.',
            );
    }
    final r = await _request(
      'POST',
      '/rooms/$roomId/seats/accept',
      body: {'userId': userId, 'seat': seatIndex},
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> declineSeat(
    String roomId,
    String userId,
    int seatIndex,
  ) async {
    if (!ApiConfig.isConfigured) {
      return ApiConfig.allowReviewAuth
          ? ApiResult.success(true)
          : ApiResult.unavailable(
              'Guest seats will be available when the service is connected.',
            );
    }
    final r = await _request(
      'POST',
      '/rooms/$roomId/seats/decline',
      body: {'userId': userId, 'seat': seatIndex},
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  // ---------------------------------------------------------------
  // Live rooms — GET /rooms/live?category=, GET /rooms/:id,
  // POST /rooms/:id/join, POST /rooms/:id/leave, POST /rooms
  // ---------------------------------------------------------------
  static Future<ApiResult<List<LiveRoom>>> getLiveRooms(String category) async {
    if (!ApiConfig.isConfigured) {
      // Local catalogue cache (empty until the backend feeds it).
      const all = AppData.rooms;
      final List<LiveRoom> list;
      switch (category) {
        case 'Popular':
          list = List<LiveRoom>.from(all)
            ..sort((a, b) => b.viewers.compareTo(a.viewers));
          break;
        case 'Following':
          list = all
              .where(
                (r) => AppState.instance.followedHostIds.contains(r.host.id),
              )
              .toList();
          break;
        case 'New':
          list = all.where((r) => r.host.level < 25).toList();
          break;
        case 'Audio':
          list = all.where((r) => r.isAudio).toList();
          break;
        case 'PK':
          list = all.where((r) => r.isPk).toList();
          break;
        default:
          list = all.where((r) => r.category == category).toList();
      }
      return ApiResult.success(list);
    }
    final r = await _request(
      'GET',
      '/rooms/live?category=${Uri.encodeQueryComponent(category)}',
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data).map(LiveRoom.fromJson).toList());
  }

  static Future<ApiResult<LiveRoom?>> getRoom(String id) async {
    if (!ApiConfig.isConfigured) {
      for (final room in AppData.rooms) {
        if (room.id == id) return ApiResult.success(room);
      }
      return ApiResult.success(null);
    }
    final r = await _request('GET', '/rooms/$id');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    return ApiResult.success(
      d is Map ? LiveRoom.fromJson(d.cast<String, dynamic>()) : null,
    );
  }

  static Future<ApiResult<bool>> joinRoom(String id) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.success(
        true,
      ); // viewing UI is local; presence joins with the RTC backend
    final r = await _request('POST', '/rooms/$id/join');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> leaveRoom(String id) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/rooms/$id/leave');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  // ---------------------------------------------------------------
  // Rankings — GET /rankings?kind=hosts|gifters&period_days=
  // Real server data only (gift diamonds / gift coins).
  // ---------------------------------------------------------------
  static Future<ApiResult<List<Map<String, dynamic>>>> getRankings({
    required bool gifters,
    required int periodDays,
  }) async {
    final r = await _request(
      'GET',
      '/rankings?kind=${gifters ? 'gifters' : 'hosts'}&period_days=$periodDays',
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    final items = d is Map ? d['items'] : null;
    if (items is List) {
      return ApiResult.success(
        items.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList(),
      );
    }
    return ApiResult.success(const []);
  }

  // ---------------------------------------------------------------
  // Agora RTC — token endpoint (path obfuscated — see
  // SecureEndpoints) {channel, role}.
  // The token is minted by the backend from the ACTIVE admin
  // credential (rotation); the certificate NEVER reaches the app.
  // The uid is ALWAYS the signed-in user's own id — the server
  // ignores any client-sent uid (no RTC impersonation). 503 =
  // Agora is not configured yet (admin must add credentials).
  // ---------------------------------------------------------------
  static Future<ApiResult<AgoraToken>> fetchAgoraToken({
    required String channel,
    required bool publisher,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Live streaming is not connected yet.');
    final r = await _request(
      'POST',
      SecureEndpoints.agoraTokenPath,
      body: {
        'channel': channel,
        'role': publisher ? 'publisher' : 'subscriber',
      },
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final t = AgoraToken.fromJson(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
    if (t == null)
      return ApiResult.error('The server did not return a streaming token.');
    return ApiResult.success(t);
  }

  /// POST /pk/challenge {room_id, opponent_id} — room host only.
  /// Returns the battle id on success. Demo opponents (seed ids)
  /// never reach here — the screen keeps the local demo PK for
  /// them; this is only for real opponents once live.
  static Future<ApiResult<String>> challengePk({
    required String roomId,
    required String opponentId,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('PK needs the live backend.');
    final r = await _request(
      'POST',
      '/pk/challenge',
      body: {'room_id': roomId, 'opponent_id': opponentId},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    return ApiResult.success('${d['id'] ?? ''}');
  }

  /// POST /rooms/:id/end — the HOST ends the room on the server.
  /// Without this the room stayed 'live' forever and kept
  /// showing on Home after the host left.
  static Future<ApiResult<bool>> endRoom(String roomId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/rooms/$roomId/end');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(true);
  }

  /// GET /pk/room/:room_id — the room's current battle, or null
  /// when the room has never had one. Both sides poll this: the
  /// challenged opponent sees the incoming challenge here, and
  /// scores/winner always come from the server.
  static Future<ApiResult<Map<String, dynamic>?>> getRoomPk(
    String roomId,
  ) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request('GET', '/pk/room/$roomId');
    if (!r.isSuccess) return ApiResult.error(r.message);
    if (r.data == null) return ApiResult.success(null);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// POST /pk/:id/accept — opponent only. Starts the 120s round.
  static Future<ApiResult<Map<String, dynamic>>> acceptPk(String id) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('PK needs the live backend.');
    final r = await _request('POST', '/pk/$id/accept');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// POST /pk/:id/decline — opponent only.
  static Future<ApiResult<bool>> declinePk(String id) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('PK needs the live backend.');
    final r = await _request('POST', '/pk/$id/decline');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(true);
  }

  /// POST /pk/:id/finish — room host only; winner from scores.
  static Future<ApiResult<Map<String, dynamic>>> finishPk(String id) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('PK needs the live backend.');
    final r = await _request('POST', '/pk/$id/finish');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// Batch 12 — PK block check. Returns success(true) = PK nahi
  /// ho sakta (host ya opponent block hai), success(false) = clear.
  /// GET /rooms/:id se host/opponent ka block state dekha jata
  /// hai (`host_blocked` / `opponent_blocked` / `host_status` /
  /// `opponent_status` == 'blocked'). Asal waqt par (mid-PK)
  /// block ki enforcement ko Agora RTC + server push chahiye —
  /// app-side check PK shuru hone se pehle hota hai.
  static Future<ApiResult<bool>> checkPkBlocked({
    required String roomId,
    required String opponentId,
  }) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(false);
    final r = await _request('GET', '/rooms/$roomId');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    bool blockedValue(Object? v) {
      final s = '${v ?? ''}'.trim().toLowerCase();
      return s == 'blocked' || s == 'banned' || s == 'suspended';
    }

    final blocked =
        d['host_blocked'] == true ||
        d['opponent_blocked'] == true ||
        blockedValue(d['host_status']) ||
        blockedValue(d['opponent_status']);
    return ApiResult.success(blocked);
  }

  /// POST /rooms — publishes a live room (requires the streaming
  /// backend; without it the room runs as an on-device preview so
  /// the host UI can be reviewed honestly with zero audience).
  static Future<ApiResult<Map<String, dynamic>>> createRoom(
    String title,
    String category,
    bool audio,
  ) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.success({'roomId': 'preview', 'published': false});
    final r = await _request(
      'POST',
      '/rooms',
      body: {'title': title, 'category': category, 'audio': audio},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  // ---------------------------------------------------------------
  // Gifts — GET /gifts, POST gift send (money endpoint).
  // A gift is sent ONLY when the server confirms it. There is no
  // local coin deduction path anywhere in the app.
  // ---------------------------------------------------------------
  static Future<ApiResult<List<GiftItem>>> getGifts() async =>
      ApiResult.success(AppData.gifts);

  static Future<ApiResult<Map<String, dynamic>>> sendGift({
    required String roomId,
    required String giftId,
    required int qty,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Gifting will be available as soon as the service is connected.',
      );
    final r = await _request(
      'POST',
      '/gifts/send',
      money: true,
      body: {'roomId': roomId, 'giftId': giftId, 'qty': qty},
    );
    if (r.isUnavailable) return ApiResult.unavailable(r.message);
    if (!r.isSuccess) return ApiResult.error(r.message);
    // Server confirms the send AND returns the new wallet balance;
    // only then does the app apply it.
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (d['coins'] is num)
      AppState.instance.applyServerWallet(coins: (d['coins'] as num).toInt());
    return ApiResult.success(d);
  }

  // ---------------------------------------------------------------
  // Wallet — GET /wallet, GET /wallet/transactions,
  // POST payout (money endpoint, path obfuscated — see
  // SecureEndpoints)
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> getWallet() async {
    if (!ApiConfig.isConfigured) {
      final s = AppState.instance;
      return ApiResult.success({'coins': s.coins, 'diamonds': s.diamonds});
    }
    final r = await _request('GET', '/wallet');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (d['coins'] is num && d['diamonds'] is num) {
      AppState.instance.applyServerWallet(
        coins: (d['coins'] as num).toInt(),
        diamonds: (d['diamonds'] as num).toInt(),
      );
    }
    return ApiResult.success(d);
  }

  static Future<ApiResult<List<Txn>>> getTransactions() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(AppData.transactions);
    final r = await _request('GET', '/wallet/transactions');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data).map(Txn.fromJson).toList());
  }

  /// POST payout (money endpoint, path obfuscated — see
  /// SecureEndpoints). The account details the user typed are
  /// part of the request now — the old call sent only
  /// {diamonds, method} and the backend never learned WHERE to
  /// send the money. Body (contract): {diamonds, method,
  /// holder_name, phone, account_number, bank_name?}. The
  /// `account_name` / `name` / `number` aliases ride along so
  /// the already-deployed backend (which reads those keys)
  /// accepts the same call. `method` is the method ID
  /// (payout_methods key), never the display name — the server
  /// rejects unknown method ids. Returns the server's payout
  /// record ({id, status: 'pending', ...}) on success.
  static Future<ApiResult<Map<String, dynamic>>> requestPayout({
    required int diamonds,
    required String method,
    required String holderName,
    required String phone,
    required String accountNumber,
    String? bankName,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Payouts will be available as soon as the service is connected.',
      );
    final r = await _request(
      'POST',
      SecureEndpoints.payoutPath,
      money: true,
      body: {
        'diamonds': diamonds,
        'method': method,
        'holder_name': holderName.trim(),
        'account_name': holderName.trim(),
        'name': holderName.trim(),
        'phone': phone.trim(),
        'account_number': accountNumber.trim(),
        'number': accountNumber.trim(),
        if (bankName != null && bankName.trim().isNotEmpty)
          'bank_name': bankName.trim(),
      },
    );
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// GET /wallet/payouts — my payout requests, newest first
  /// [{id, diamonds, method, status: pending|approved|rejected|
  /// paid, created_at}]. A 404 means the deployed backend does
  /// not serve this route yet — the screen says so honestly
  /// instead of inventing a history.
  static Future<ApiResult<List<PayoutRequest>>> getMyPayouts() async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Payout history will be available as soon as the service is connected.',
      );
    final r = await _request('GET', '/wallet/payouts');
    if (!r.isSuccess) {
      if (r.isNotFound)
        return ApiResult.error(
          'Payout history is not available yet — the server update is pending.',
          404,
        );
      return ApiResult.error(r.message, r.statusCode);
    }
    return ApiResult.success(
      _listOf(r.data).map(PayoutRequest.fromJson).toList(),
    );
  }

  // ---------------------------------------------------------------
  // Agencies (2026-11-29): GET /agencies, POST /agencies/request,
  // POST /agencies/:id/join, GET /agencies/mine. The deployed
  // backend (audited 2026-11-29) serves GET /agencies + POST
  // /agencies/join today; /request, /:id/join and /mine are the
  // contract the backend worker is landing — every new route
  // falls back honestly when it 404s instead of faking a result.
  // ---------------------------------------------------------------

  /// GET /agencies — the admin's active agencies.
  static Future<ApiResult<List<AgencyInfo>>> getAgencies() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(AppConfig.agencies);
    final r = await _request('GET', '/agencies');
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    final parsed = _listOf(r.data)
        .map(AgencyInfo.fromJson)
        .whereType<AgencyInfo>()
        .toList();
    if (parsed.isNotEmpty) AppConfig.agencies = parsed;
    return ApiResult.success(parsed);
  }

  /// POST /agencies/request {name, description, logo_url?} ->
  /// 201 {id, status: 'pending'}. Creates MY agency request;
  /// the admin reviews it. 404 = the route is not deployed yet.
  static Future<ApiResult<Map<String, dynamic>>> requestAgency({
    required String name,
    required String description,
    String? logoUrl,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Agency creation will be available as soon as the service is connected.',
      );
    final r = await _request(
      'POST',
      '/agencies/request',
      body: {
        'name': name.trim(),
        'description': description.trim(),
        if (logoUrl != null && logoUrl.trim().isNotEmpty)
          'logo_url': logoUrl.trim(),
      },
    );
    if (!r.isSuccess) {
      if (r.isNotFound)
        return ApiResult.error(
          'Agency creation is not available yet — the server update is pending.',
          404,
        );
      return ApiResult.error(r.message, r.statusCode);
    }
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// Join an agency. Contract route first:
  /// POST /agencies/:id/join -> 201 {status: 'pending'}.
  /// Falls back to the deployed route POST /agencies/join
  /// {agency_id} -> 201 (immediate member, live-verified).
  /// Either way the agency-holder flag is applied from the
  /// server's answer, never set locally.
  static Future<ApiResult<Map<String, dynamic>>> joinAgency(
    String agencyId,
  ) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Joining an agency will be available as soon as the service is connected.',
      );
    final id = agencyId.trim();
    var r = await _request('POST', '/agencies/$id/join');
    if (!r.isSuccess && r.isNotFound) {
      r = await _request('POST', '/agencies/join', body: {'agency_id': id});
    }
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (d['is_agency_holder'] == true) AppState.instance.setAgencyHolder(true);
    return ApiResult.success(d);
  }

  /// GET /agencies/mine -> {agency, status} or null (no agency
  /// yet). 404 = the route is not deployed yet — success(null)
  /// with the screen explaining the check is unavailable, never
  /// a hard-coded "not in an agency yet".
  static Future<ApiResult<Map<String, dynamic>?>> getMyAgency() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request('GET', '/agencies/mine');
    if (!r.isSuccess) {
      if (r.isNotFound) return ApiResult.success(null);
      return ApiResult.error(r.message, r.statusCode);
    }
    final d = r.data;
    if (d == null) return ApiResult.success(null);
    final map = (d as Map?)?.cast<String, dynamic>() ?? const {};
    if (map.isEmpty) return ApiResult.success(null);
    final status = '${map['status'] ?? ''}'.toLowerCase();
    if (status == 'active' || status == 'approved')
      AppState.instance.setAgencyHolder(true);
    return ApiResult.success(map);
  }

  /// GET /referrals/mine — my referral stats (count + reward).
  /// 404 = the route is not deployed yet.
  static Future<ApiResult<ReferralStats?>> getMyReferrals() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request('GET', '/referrals/mine');
    if (!r.isSuccess) {
      if (r.isNotFound) return ApiResult.success(null);
      return ApiResult.error(r.message, r.statusCode);
    }
    final d = r.data;
    if (d is! Map) return ApiResult.success(null);
    return ApiResult.success(ReferralStats.fromJson(d.cast<String, dynamic>()));
  }

  /// GET /gifts/received — gifts I received as a host.
  /// 404 = the route is not deployed yet.
  static Future<ApiResult<GiftHistory?>> getGiftsReceived() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request('GET', '/gifts/received');
    if (!r.isSuccess) {
      if (r.isNotFound) return ApiResult.success(null);
      return ApiResult.error(r.message, r.statusCode);
    }
    final d = r.data;
    if (d is! Map) return ApiResult.success(null);
    return ApiResult.success(GiftHistory.fromJson(d.cast<String, dynamic>()));
  }

  // ---------------------------------------------------------------
  // Live goal bar (2026-11-29, Boss-approved) — POST /live/goal,
  // GET /live/goal, POST /live/goal/cancel. The server owns every
  // number: the app sends only the target and displays only the
  // totals the server returns (verified gift sends). 404 = the
  // route is not deployed yet (goal silently unavailable).
  // ---------------------------------------------------------------

  /// POST /live/goal — host sets (or replaces) the room goal.
  static Future<ApiResult<LiveGoal?>> setLiveGoal({
    required String roomId,
    required int targetDiamonds,
  }) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request(
      'POST',
      '/live/goal',
      body: {'roomId': roomId, 'target_diamonds': targetDiamonds},
    );
    if (!r.isSuccess) {
      if (r.isNotFound) return ApiResult.success(null);
      return ApiResult.error(r.message, r.statusCode);
    }
    final d = r.data;
    if (d is! Map) return ApiResult.success(null);
    return ApiResult.success(
      LiveGoal.fromJson((d['goal'] as Map?)?.cast<String, dynamic>()),
    );
  }

  /// GET /live/goal — latest goal + server-computed progress.
  /// Null when the room has no goal yet.
  static Future<ApiResult<LiveGoal?>> getLiveGoal(String roomId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request(
      'GET',
      '/live/goal?roomId=${Uri.encodeQueryComponent(roomId)}',
    );
    if (!r.isSuccess) {
      if (r.isNotFound) return ApiResult.success(null);
      return ApiResult.error(r.message, r.statusCode);
    }
    final d = r.data;
    if (d is! Map) return ApiResult.success(null);
    return ApiResult.success(
      LiveGoal.fromJson((d['goal'] as Map?)?.cast<String, dynamic>()),
    );
  }

  /// POST /live/goal/cancel — host cancels the active goal.
  static Future<ApiResult<LiveGoal?>> cancelLiveGoal(String roomId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request(
      'POST',
      '/live/goal/cancel',
      body: {'roomId': roomId},
    );
    if (!r.isSuccess) {
      if (r.isNotFound) return ApiResult.success(null);
      return ApiResult.error(r.message, r.statusCode);
    }
    final d = r.data;
    if (d is! Map) return ApiResult.success(null);
    return ApiResult.success(
      LiveGoal.fromJson((d['goal'] as Map?)?.cast<String, dynamic>()),
    );
  }

  // ---------------------------------------------------------------
  // Shop (2026-11-29): GET /shop/items, POST /shop/buy,
  // POST /shop/send — live backend routes (audit-verified).
  // Buying used to deduct coins on this device only; the server
  // never heard about it. Now the server charges + grants, and
  // the app applies ONLY the server-confirmed balance.
  // ---------------------------------------------------------------

  /// GET /shop/items — the server catalogue (config first,
  /// then the shop_items table).
  static Future<ApiResult<List<ShopItem>>> getShopItems() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(AppConfig.shopItems);
    final r = await _request('GET', '/shop/items');
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    final parsed = _listOf(r.data)
        .map(ShopItem.fromJson)
        .whereType<ShopItem>()
        .toList();
    if (parsed.isNotEmpty) AppConfig.shopItems = parsed;
    return ApiResult.success(parsed);
  }

  /// POST /shop/buy {item_id} -> 201 {grant_id, item_id,
  /// expires_at, coins (new balance)}. 400 "Not enough coins"
  /// when the server balance is short — the local balance is
  /// never deducted first.
  static Future<ApiResult<Map<String, dynamic>>> buyShopItem(
    String itemId,
  ) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'The shop will be available as soon as the service is connected.',
      );
    final r = await _request(
      'POST',
      '/shop/buy',
      money: true,
      body: {'item_id': itemId},
    );
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (d['coins'] is num)
      AppState.instance.applyServerWallet(coins: (d['coins'] as num).toInt());
    return ApiResult.success(d);
  }

  /// POST /shop/send {item_id, friend_id} -> 201 (grant to the
  /// friend; sender pays). `friend_id` is the friend's public
  /// id (e.g. ML-10001) or username.
  static Future<ApiResult<Map<String, dynamic>>> sendShopItem({
    required String itemId,
    required String friendId,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Sending items will be available as soon as the service is connected.',
      );
    final r = await _request(
      'POST',
      '/shop/send',
      money: true,
      body: {'item_id': itemId, 'friend_id': friendId},
    );
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (d['coins'] is num)
      AppState.instance.applyServerWallet(coins: (d['coins'] as num).toInt());
    return ApiResult.success(d);
  }

  // ---------------------------------------------------------------
  // Market seller application (2026-11-29): POST
  // /market/seller-applications -> 201 {id, status: 'pending'}.
  // Live backend route (Level 10+; a pending application blocks
  // a second one). The old flow set 'pending' on this device
  // only and nothing ever approved it.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> applyForSeller() async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Seller applications will be available as soon as the service is connected.',
      );
    final r = await _request('POST', '/market/seller-applications');
    if (!r.isSuccess) return ApiResult.error(r.message, r.statusCode);
    AppState.instance.applySellerApplication('pending');
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  // ---------------------------------------------------------------
  // Payments — POST /payments/orders, GET /payments/orders/:id
  // The backend creates the order with the gateway (JazzCash /
  // EasyPaisa) using merchant keys that stay server-side, and
  // returns the gateway payment page URL for handoff. The app
  // NEVER marks anything paid locally: confirmation always comes
  // from GET /payments/orders/:id.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> createPaymentOrder({
    required String kind,
    required String refId,
    required int amountRs,
    required String gateway,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Payments are not live yet.');
    final r = await _request(
      'POST',
      '/payments/orders',
      money: true,
      body: {
        'kind': kind,
        'refId': refId,
        'amountRs': amountRs,
        'gateway': gateway,
      },
    );
    if (r.isUnavailable) return ApiResult.unavailable(r.message);
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  static Future<ApiResult<String>> paymentOrderStatus(String orderId) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable('Payments are not live yet.');
    final r = await _request('GET', '/payments/orders/$orderId');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    if (d is Map && d['status'] != null)
      return ApiResult.success('${d['status']}');
    return ApiResult.error('Unexpected response from the server.');
  }

  /// After a server-confirmed payment, pulls the fresh wallet so
  /// balances shown in the app are exactly the server's numbers.
  static Future<void> refreshWallet() async {
    await getWallet();
  }

  // ---------------------------------------------------------------
  // Rewards — POST /rewards/checkin, POST /rewards/tasks/:id/claim
  // Grants are decided by the server; the app never grants coins
  // on its own.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> claimCheckIn() async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Rewards will be available as soon as the service is connected.',
      );
    final r = await _request('POST', '/rewards/checkin');
    if (r.isUnavailable) return ApiResult.unavailable(r.message);
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  static Future<ApiResult<Map<String, dynamic>>> claimTask(
    String taskId,
  ) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.unavailable(
        'Rewards will be available as soon as the service is connected.',
      );
    final r = await _request('POST', '/rewards/tasks/$taskId/claim');
    if (r.isUnavailable) return ApiResult.unavailable(r.message);
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  // ---------------------------------------------------------------
  // Batch 2 — Live approval (first time), KYC, blue tick, posts.
  // Demo mode (no backend): requests are recorded on this device
  // and the matching screen explains that a real admin decides
  // once the backend is connected. NOTHING here grants approval,
  // KYC or a tick locally — grants come from the server (or, in
  // demo mode only, from an explicitly labelled DEMO button on
  // the screen, so the flow can be reviewed).
  // ---------------------------------------------------------------

  /// POST /live/request-approval — first-time live approval.
  /// Demo: records the request locally as pending (no admin
  /// exists yet, so no ETA is set — the admin sets it).
  static Future<ApiResult<Map<String, dynamic>>> requestLiveApproval() async {
    if (!ApiConfig.isConfigured) {
      AppState.instance.applyLiveApproval(status: LiveApprovalStatus.pending);
      return ApiResult.success(const {'status': 'pending'});
    }
    final r = await _request('POST', '/live/request-approval');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    _applyLiveApprovalJson(d);
    return ApiResult.success(d);
  }

  /// GET /live/approval-status { status, eta_text, eta_at, reason }.
  static Future<ApiResult<Map<String, dynamic>>> getLiveApprovalStatus() async {
    if (!ApiConfig.isConfigured) {
      final s = AppState.instance;
      return ApiResult.success({
        'status': s.liveApprovalStatus.name,
        'eta_text': s.liveApprovalEtaText,
        'eta_at': s.liveApprovalEtaAt?.toIso8601String(),
        'reason': s.liveApprovalRejectReason,
      });
    }
    final r = await _request('GET', '/live/approval-status');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    _applyLiveApprovalJson(d);
    return ApiResult.success(d);
  }

  static void _applyLiveApprovalJson(Map<String, dynamic> d) {
    final raw = '${d['status'] ?? ''}';
    final status = LiveApprovalStatus.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => LiveApprovalStatus.notRequested,
    );
    DateTime? etaAt;
    final etaRaw = d['eta_at'];
    if (etaRaw is String && etaRaw.isNotEmpty)
      etaAt = DateTime.tryParse(etaRaw);
    AppState.instance.applyLiveApproval(
      status: status,
      etaText: d['eta_text']?.toString(),
      etaAt: etaAt,
      reason: d['reason']?.toString(),
    );
  }

  /// KYC submit (multipart: cnic_number, cnic_front,
  /// cnic_back, selfie — money endpoint, path obfuscated, see
  /// SecureEndpoints). Success here means SUBMITTED, not
  /// verified — the admin verifies manually. Demo: stored
  /// locally as pending (only the last 4 CNIC digits are kept
  /// on the device; the full number goes to the server only).
  static Future<ApiResult<bool>> submitKyc({
    required String cnicNumber,
    required String frontPath,
    required String backPath,
    required String selfiePath,
  }) async {
    final digits = cnicNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final last4 = digits.length >= 4
        ? digits.substring(digits.length - 4)
        : digits;
    if (!ApiConfig.isConfigured) {
      AppState.instance.applyKyc(status: KycStatus.pending, cnicLast4: last4);
      return ApiResult.success(true);
    }
    final r = await _multipart(
      SecureEndpoints.kycSubmitPath,
      {'cnic_number': digits},
      {'cnic_front': frontPath, 'cnic_back': backPath, 'selfie': selfiePath},
      money: true,
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    AppState.instance.applyKyc(status: KycStatus.pending, cnicLast4: last4);
    return ApiResult.success(true);
  }

  /// GET /kyc/status { status, reason }.
  static Future<ApiResult<Map<String, dynamic>>> getKycStatus() async {
    if (!ApiConfig.isConfigured) {
      final s = AppState.instance;
      return ApiResult.success({
        'status': s.kycStatus.name,
        'reason': s.kycRejectReason,
      });
    }
    final r = await _request('GET', '/kyc/status');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    final raw = '${d['status'] ?? ''}';
    AppState.instance.applyKyc(
      status: KycStatus.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => KycStatus.none,
      ),
      reason: d['reason']?.toString(),
    );
    return ApiResult.success(d);
  }

  /// GET /verification/plans — admin-set plans (price + duration).
  /// Demo: the AppConfig defaults (admin overrides via /config).
  static Future<ApiResult<List<Map<String, dynamic>>>>
  getVerificationPlans() async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.success(
        AppConfig.verificationPlans.map((p) => p.toJson()).toList(),
      );
    }
    final r = await _request('GET', '/verification/plans');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data));
  }

  /// Verification buy (money endpoint, path obfuscated — see
  /// SecureEndpoints) { plan } — blue-tick purchase.
  ///
  /// The server only ever returns `pending_payment` here: the
  /// order is created and the tick is granted ONLY after the
  /// admin confirms the manual payment — never from this call.
  /// The screen then opens the manual payment flow
  /// (ManualPaymentScreen, kind 'blue-tick') for the TID +
  /// screenshot proof. Demo (not configured): "unavailable".
  static Future<ApiResult<Map<String, dynamic>>> buyVerification(
    String planId,
  ) async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable(
        'Blue tick purchase will be available once payments are connected. Your request has not been charged.',
      );
    }
    final r = await _request(
      'POST',
      SecureEndpoints.verificationBuyPath,
      money: true,
      body: {'plan': planId},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    _applyVerificationJson(d);
    return ApiResult.success(d);
  }

  /// POST /verification/request — ask the admin for a tick
  /// (grant path). Demo: records the request locally; the grant
  /// itself arrives from the admin/backend.
  static Future<ApiResult<bool>> requestVerificationGrant() async {
    if (!ApiConfig.isConfigured) {
      AppState.instance.setVerificationRequested(true);
      return ApiResult.success(true);
    }
    final r = await _request('POST', '/verification/request');
    if (!r.isSuccess) return ApiResult.error(r.message);
    AppState.instance.setVerificationRequested(true);
    return ApiResult.success(true);
  }

  static void _applyVerificationJson(Map<String, dynamic> d) {
    // M6 (2026-12-05, Boss: Buy wapas lagao): a `pending_payment`
    // record is NOT a grant — applying it would store a plan with
    // no expiry. Only a real grant (expiry / admin flag) may set
    // the tick; the buy flow's tick arrives only after the admin
    // confirms the manual payment.
    if (d['status'] == 'pending_payment') return;
    final raw = '${d['plan'] ?? ''}';
    final plan = VerificationPlanKind.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => VerificationPlanKind.weekly,
    );
    DateTime? exp;
    final expRaw = d['expires_at'];
    if (expRaw is String && expRaw.isNotEmpty) exp = DateTime.tryParse(expRaw);
    AppState.instance.applyVerification(
      plan: raw.isEmpty ? null : plan,
      expiresAt: exp,
      grantedByAdmin: d['granted_by_admin'] == true,
    );
  }

  // ---------------------------------------------------------------
  // Batch 2 — Posts feed: GET /posts, POST /posts (multipart),
  // POST /posts/:id/like, /comments, /save, /share.
  // Demo mode: PostService owns the local feed (see
  // services/post_service.dart); these calls return the local
  // state so the feed works offline with honest DEMO labels.
  // ---------------------------------------------------------------
  static Future<ApiResult<List<Map<String, dynamic>>>> getPosts() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(const []);
    final r = await _request('GET', '/posts');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data));
  }

  /// POST /posts (multipart: media, caption, type, allow_comments,
  /// is_private). Demo: the post is added to the local feed
  /// (PostService).
  static Future<ApiResult<Map<String, dynamic>>> createPost({
    required String path,
    required bool isVideo,
    String caption = '',
    bool allowComments = true,
    bool isPrivate = false,
  }) async {
    if (!ApiConfig.isConfigured)
      return ApiResult.success(const {'local': true});
    final r = await _multipart(
      '/posts',
      {
        'caption': caption,
        'type': isVideo ? 'video' : 'photo',
        'allow_comments': allowComments ? '1' : '0',
        'is_private': isPrivate ? '1' : '0',
      },
      {'media': path},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// DELETE /posts/:id — owner only (server enforces 403 for
  /// anyone else). Returns true only when the server confirms
  /// the delete, so the local feed never drops a post the server
  /// still has.
  static Future<ApiResult<bool>> deletePost(String postId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('DELETE', '/posts/$postId');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  /// POST /posts/:id/like { like: bool } -> { likes_count }.
  static Future<ApiResult<int?>> likePost(String postId, bool like) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request(
      'POST',
      '/posts/$postId/like',
      body: {'like': like},
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    final count = d is Map ? (d['likes_count'] as num?)?.toInt() : null;
    return ApiResult.success(count);
  }

  /// POST /posts/:id/comments { text } -> { comment, comments_count }.
  /// API integration A7 (M5): a local file path is NOT an image_path
  /// — the backend accepts only https:// URLs, uploads/... paths,
  /// or a multipart `image` file. Local picks go multipart.
  static Future<ApiResult<Map<String, dynamic>>> commentPost(
    String postId,
    String text, {
    String? imagePath,
  }) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(const {});
    final isLocalFile =
        imagePath != null &&
        imagePath.isNotEmpty &&
        !imagePath.startsWith('http') &&
        !imagePath.startsWith('uploads/');
    final r = isLocalFile
        ? await _multipart(
            '/posts/$postId/comments',
            {'text': text},
            {'image': imagePath},
          )
        : await _request(
            'POST',
            '/posts/$postId/comments',
            body: {
              'text': text,
              if (imagePath != null && imagePath.isNotEmpty)
                'image_path': imagePath,
            },
          );
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      (r.data as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  /// POST /posts/:id/save { save: bool }.
  static Future<ApiResult<bool>> savePost(String postId, bool save) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request(
      'POST',
      '/posts/$postId/save',
      body: {'save': save},
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  /// POST /posts/:id/share -> { shares_count }.
  static Future<ApiResult<int?>> sharePost(String postId) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request('POST', '/posts/$postId/share');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    final count = d is Map ? (d['shares_count'] as num?)?.toInt() : null;
    return ApiResult.success(count);
  }

  // ---------------------------------------------------------------
  // Social — follow, chats, notifications, search
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> toggleFollow(
    String hostId,
    bool follow,
  ) async {
    if (!ApiConfig.isConfigured) {
      // Follow state is a local UI preference until accounts sync.
      return ApiResult.success(true);
    }
    final r = await _request(
      follow ? 'POST' : 'DELETE',
      '/users/$hostId/follow',
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<List<ChatThread>>> getThreads() async {
    if (!ApiConfig.isConfigured) {
      // The pinned welcome conversation (created once at
      // registration) always sits on top of the local list.
      final local = AppState.instance.hasWelcomeThread
          ? [welcomeThread, ...AppData.threads]
          : AppData.threads;
      return ApiResult.success(local);
    }
    final r = await _request('GET', '/chats');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final server = _listOf(r.data).map(ChatThread.fromJson).toList();
    // REAL BUG (found by the Batch 15 test run): the pinned welcome
    // conversation — created once at registration — "always sits on
    // top of the local list", but only the unconfigured path
    // prepended it; once the backend was connected the welcome
    // thread vanished from Chats entirely. Prepend it here too.
    if (AppState.instance.hasWelcomeThread)
      return ApiResult.success([welcomeThread, ...server]);
    return ApiResult.success(server);
  }

  static Future<ApiResult<bool>> sendChatMessage(
    String peerId,
    String text,
  ) async {
    if (!ApiConfig.isConfigured) {
      // Video issue #20: Chats did nothing at all. In review mode
      // (no backend yet) sending works locally so the chat flow
      // can be exercised; the message lives in the chat screen's
      // session state. Once the backend is connected, delivery is
      // always server-confirmed.
      return ApiConfig.allowReviewAuth
          ? ApiResult.success(true)
          : ApiResult.unavailable(
              'Messaging will be available as soon as the service is connected.',
            );
    }
    final r = await _request(
      'POST',
      '/chats/$peerId/messages',
      body: {'text': text},
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<List<AppNotification>>> getNotifications() async {
    if (!ApiConfig.isConfigured)
      return ApiResult.success(AppData.notifications);
    final r = await _request('GET', '/notifications');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(
      _listOf(r.data).map(AppNotification.fromJson).toList(),
    );
  }

  /// POST /notifications/read {all: true} — marks every server
  /// notification read. The local event list is marked separately
  /// (NotificationService.markAllRead); this call only touches
  /// the server rows, so the unread dot never comes back after
  /// a reload.
  static Future<ApiResult<bool>> markNotificationsRead() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request(
      'POST',
      '/notifications/read',
      body: {'all': true},
    );
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<({List<Host> hosts, List<LiveRoom> rooms})>> search(
    String query,
  ) async {
    if (!ApiConfig.isConfigured) {
      final q = query.trim().toLowerCase();
      if (q.isEmpty)
        return ApiResult.success((hosts: <Host>[], rooms: <LiveRoom>[]));
      final hosts = AppData.hosts
          .where(
            (h) =>
                h.name.toLowerCase().contains(q) ||
                h.username.toLowerCase().contains(q),
          )
          .toList();
      final rooms = AppData.rooms
          .where(
            (r) =>
                r.title.toLowerCase().contains(q) ||
                r.host.name.toLowerCase().contains(q),
          )
          .toList();
      return ApiResult.success((hosts: hosts, rooms: rooms));
    }
    // API integration A8 (M4): the server 400s on q < 2 chars —
    // short queries return empty results client-side instead.
    if (query.trim().length < 2) {
      return ApiResult.success((hosts: <Host>[], rooms: <LiveRoom>[]));
    }
    final r = await _request(
      'GET',
      '/search?q=${Uri.encodeQueryComponent(query)}',
    );
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    return ApiResult.success((
      hosts: _listOf(d['hosts']).map(Host.fromJson).toList(),
      rooms: _listOf(d['rooms']).map(LiveRoom.fromJson).toList(),
    ));
  }
}
