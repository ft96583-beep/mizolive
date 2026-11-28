import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/app_config.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';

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

  /// Backend base URL, e.g. 'https://api.mizolive.app/v1'.
  /// EMPTY = backend abhi connect nahi hua. Is surat mein:
  ///  • content endpoints khali data dete hain (screens honest
  ///    empty states dikhati hain),
  ///  • payment / paisay walay tamam flows "unavailable" dete
  ///    hain — jhoota success KABHI nahi,
  ///  • auth review-mode mein chalta hai (neeche dekho).
  static const String baseUrl = '';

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
  /// OTP screen koi bhi mukammal 4-digit code qabool karti hai
  /// taake client har flow review kar sake. Backend connect
  /// hote hi (baseUrl set) verification hamesha server se hoti
  /// hai. Agar is se pehle sakhti chahiye to isay false kar dein —
  /// phir backend ke baghair login "unavailable" dikhayega.
  static const bool allowReviewAuth = true;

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
  const ApiResult._(this.status, this.data, this.message);
  factory ApiResult.success(T data) => ApiResult._(ApiStatus.success, data, '');
  factory ApiResult.unavailable([String message = 'This service is not available yet.']) => ApiResult._(ApiStatus.unavailable, null, message);
  factory ApiResult.error([String message = 'Something went wrong. Please try again.']) => ApiResult._(ApiStatus.error, null, message);
  bool get isSuccess => status == ApiStatus.success;
  bool get isUnavailable => status == ApiStatus.unavailable;
  bool get isError => status == ApiStatus.error;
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
/// (Android: EncryptedSharedPreferences, AES-256-GCM, key in the
/// Android Keystore; iOS: Keychain). The session token lives ONLY
/// here — never in SharedPreferences, never in a log.
class SecureTokenStore implements AuthTokenStore {
  static const _key = 'mizolive_session_token';
  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  @override
  Future<void> save(String token) async {
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {
      // Secure storage unavailable (web harness / emulator without
      // a keystore) — the in-memory token still works for the
      // session; it simply does not survive a restart.
    }
  }

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}

/// The single API layer for the whole app. Every screen's data
/// flows through here — no screen talks to the network directly
/// and no screen invents its own data.
///
/// Wire format (backend contract):
///   success: { "ok": true,  "data": ... }
///   failure: { "ok": false, "error": "..." }
class ApiService {
  ApiService._();

  static String? _sessionToken;
  static final AuthTokenStore _tokenStore = SecureTokenStore();

  /// Batch 11 — restore the saved session at startup (called from
  /// main() before the first frame). No token = signed out.
  static Future<void> init() async {
    _sessionToken = await _tokenStore.read();
  }

  /// Batch 11 — sign out: forget the token in memory AND in
  /// secure storage. Called from the logout path (main.dart).
  static Future<void> signOut() async {
    _sessionToken = null;
    await _tokenStore.clear();
  }

  /// Single place a token is ever set: memory + secure storage.
  /// Fire-and-forget on purpose — login must not fail because
  /// the keystore is briefly busy; the memory token still works
  /// for this session.
  static void _setToken(String token) {
    _sessionToken = token;
    unawaited(_tokenStore.save(token));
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
  static SecurityContext? _pinnedContext() {
    final pem = ApiConfig.pinnedCertificatePem;
    if (pem.isEmpty) return null;
    final ctx = SecurityContext(withTrustedRoots: false);
    ctx.setTrustedCertificatesBytes(utf8.encode(pem));
    return ctx;
  }

  static HttpClient _newClient() {
    final client = HttpClient(context: _pinnedContext())..connectionTimeout = ApiConfig.timeout;
    if (ApiConfig.pinnedCertificatePem.isNotEmpty) {
      // With a pin, an untrusted chain is never acceptable.
      client.badCertificateCallback = (_, __, ___) => false;
    }
    return client;
  }

  // ---------------------------------------------------------------
  // Transport (dart:io HttpClient — zero third-party packages)
  // ---------------------------------------------------------------
  static Future<ApiResult<dynamic>> _request(String method, String path, {Map<String, dynamic>? body}) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Backend is not connected yet.');
    if (!_baseUrlOk()) return ApiResult.error('The server address must use HTTPS.');
    final client = _newClient();
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}$path');
      final req = switch (method) {
        'GET' => await client.getUrl(uri),
        'DELETE' => await client.deleteUrl(uri),
        _ => await client.postUrl(uri),
      };
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (ApiConfig.apiKey.isNotEmpty) req.headers.set('X-Api-Key', ApiConfig.apiKey);
      if (_sessionToken != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_sessionToken');
      if (body != null) req.write(jsonEncode(body));
      final res = await req.close().timeout(ApiConfig.timeout);
      final text = await res.transform(utf8.decoder).join().timeout(ApiConfig.timeout);
      if (text.isEmpty) {
        return res.statusCode >= 200 && res.statusCode < 300 ? ApiResult.success(null) : ApiResult.error('Server returned ${res.statusCode}.');
      }
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        if (decoded['ok'] == true) return ApiResult.success(decoded['data']);
        return ApiResult.error('${decoded['error'] ?? 'Request failed.'}');
      }
      return ApiResult.success(decoded);
    } on TimeoutException {
      return ApiResult.error('The server took too long to respond. Please try again.');
    } on SocketException {
      return ApiResult.error('Could not reach the server. Check your connection and try again.');
    } catch (_) {
      return ApiResult.error();
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _listOf(dynamic data) {
    if (data is List) {
      return data.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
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
    Map<String, String> files,
  ) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Backend is not connected yet.');
    if (!_baseUrlOk()) return ApiResult.error('The server address must use HTTPS.');
    final boundary = '----mizolive${DateTime.now().microsecondsSinceEpoch}';
    final client = _newClient();
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}$path');
      final req = await client.postUrl(uri);
      req.headers.set(HttpHeaders.contentTypeHeader, 'multipart/form-data; boundary=$boundary');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (ApiConfig.apiKey.isNotEmpty) req.headers.set('X-Api-Key', ApiConfig.apiKey);
      if (_sessionToken != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_sessionToken');
      void writeText(String text) => req.write(text);
      fields.forEach((name, value) {
        writeText('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n');
      });
      for (final entry in files.entries) {
        final file = File(entry.value);
        final bytes = await file.readAsBytes();
        final fileName = entry.value.split(Platform.pathSeparator).last;
        writeText('--$boundary\r\nContent-Disposition: form-data; name="${entry.key}"; filename="$fileName"\r\nContent-Type: application/octet-stream\r\n\r\n');
        req.add(bytes);
        writeText('\r\n');
      }
      writeText('--$boundary--\r\n');
      final res = await req.close().timeout(ApiConfig.timeout);
      final text = await res.transform(utf8.decoder).join().timeout(ApiConfig.timeout);
      if (text.isEmpty) {
        return res.statusCode >= 200 && res.statusCode < 300 ? ApiResult.success(null) : ApiResult.error('Server returned ${res.statusCode}.');
      }
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        if (decoded['ok'] == true) return ApiResult.success(decoded['data']);
        return ApiResult.error('${decoded['error'] ?? 'Request failed.'}');
      }
      return ApiResult.success(decoded);
    } on TimeoutException {
      return ApiResult.error('The server took too long to respond. Please try again.');
    } on SocketException {
      return ApiResult.error('Could not reach the server. Check your connection and try again.');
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
      return ApiConfig.allowReviewAuth ? ApiResult.success(true) : ApiResult.unavailable('Sign-in service is not available yet.');
    }
    final r = await _request('POST', '/auth/request-otp', body: {'target': target});
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> verifyOtp(String target, String code) async {
    if (!ApiConfig.isConfigured) {
      if (!ApiConfig.allowReviewAuth) return ApiResult.unavailable('Sign-in service is not available yet.');
      // Client testing rule: any COMPLETE 4-digit code is accepted
      // in review mode only. Incomplete codes never pass.
      return code.length == 4 ? ApiResult.success(true) : ApiResult.error('Please enter the complete 4-digit code.');
    }
    final r = await _request('POST', '/auth/verify-otp', body: {'target': target, 'code': code});
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map && data['token'] != null) _setToken('${data['token']}');
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Password auth — POST /auth/login, POST /auth/register
  // Login identifier aik hi field hai: username, phone ya email —
  // jo bhi user type kare. Server tino ko pehchanta hai.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> loginWithPassword(String identifier, String password) async {
    if (!ApiConfig.isConfigured) {
      if (!ApiConfig.allowReviewAuth) return ApiResult.unavailable('Sign-in service is not available yet.');
      // Review mode (client testing rule): mukammal credentials
      // qabool hain; backend connect hote hi asal checking server
      // par hogi — app kabhi khud password store nahi karti.
      return (identifier.trim().length >= 3 && password.length >= 4)
          ? ApiResult.success(true)
          : ApiResult.error('Please enter your username, phone or email and your password.');
    }
    final r = await _request('POST', '/auth/login', body: {'identifier': identifier.trim(), 'password': password});
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map && data['token'] != null) _setToken('${data['token']}');
    return ApiResult.success(true);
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
      if (!ApiConfig.allowReviewAuth) return ApiResult.unavailable('Sign-up service is not available yet.');
      return ApiResult.success(true);
    }
    final r = await _request('POST', '/auth/register', body: {
      'name': name,
      'username': username,
      if (contactIsPhone) 'phone': contact else 'email': contact,
      'password': password,
      if (referralCode != null && referralCode.trim().isNotEmpty) 'referral_code': referralCode.trim(),
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    final data = r.data;
    if (data is Map && data['token'] != null) _setToken('${data['token']}');
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Profile — GET /users/me
  // ---------------------------------------------------------------
  // ---------------------------------------------------------------
  // Manual top-up request — POST /wallet/topup-requests
  // (Batch 3). The user paid in their banking app and submits the
  // transaction ID (numbers only) + required screenshot; the admin verifies it.
  // Unconnected: the request is stored locally (pending) instead.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> submitTopUpRequest({
    required String methodId,
    required int amountRs,
    required int coins,
    required String transactionId,
    required bool hasScreenshot,
    String purpose = 'recharge',
    String itemTitle = '',
  }) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Top-up service is not connected yet.');
    final r = await _request('POST', '/wallet/topup-requests', body: {
      'method_id': methodId,
      'amount_rs': amountRs,
      'coins': coins,
      'transaction_id': transactionId.trim(),
      'has_screenshot': hasScreenshot,
      // Batch 5: what the payment is for — 'recharge' | 'vip' |
      // 'blue-tick' — so the admin sees the item, not just an amount.
      'purpose': purpose,
      if (itemTitle.isNotEmpty) 'item_title': itemTitle,
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  // ---------------------------------------------------------------
  // Market report — POST /market/reports (Batch 5). The user picks
  // a reason first; the report reaches the admin. Unconnected: the
  // report is stored locally (pending) instead.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> reportMarketListing({required String listingId, required String reason}) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Report service is not connected yet.');
    final r = await _request('POST', '/market/reports', body: {
      'listing_id': listingId,
      'reason': reason,
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Chat message request — POST /chats/requests (Batch 5). The
  // first message to a stranger goes as a request; the recipient
  // accepts or rejects it. Unconnected: stored locally instead.
  // ---------------------------------------------------------------
  static Future<ApiResult<bool>> sendMessageRequest({required String peerId, required String message}) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Messaging service is not connected yet.');
    final r = await _request('POST', '/chats/requests', body: {
      'peer_id': peerId,
      'message': message,
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // App config — GET /config (admin-managed values: reward
  // amounts & terms, seat bands). Unconnected: local defaults.
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> getAppConfig() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(const {});
    final r = await _request('GET', '/config');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  // ---------------------------------------------------------------
  // Profile — GET /users/me
  // ---------------------------------------------------------------
  static Future<ApiResult<Map<String, dynamic>>> getMe() async {
    if (!ApiConfig.isConfigured) {
      final s = AppState.instance;
      return ApiResult.success({'name': s.userName, 'handle': s.userHandle, 'id': s.userId, 'level': s.userLevel, 'coins': s.coins, 'diamonds': s.diamonds});
    }
    final r = await _request('GET', '/users/me');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  /// POST /users/me — profile edits (name, username, bio, avatar).
  /// Unconnected: the edit is the user's own typed data and applies
  /// locally (AppState) — there is nothing to fake; connected: the
  /// server is the source of truth and its response is applied.
  // Batch 7 (F-15): WhatsApp + social links travel with the
  // profile update (whatsapp_number / facebook_url / instagram_url
  // / youtube_url) so the backend stores them once connected.
  static Future<ApiResult<bool>> updateProfile({String? name, String? handle, String? bio, int? age, String? gender, String? whatsappNumber, String? facebookUrl, String? instagramUrl, String? youtubeUrl}) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/users/me', body: {
      if (name != null) 'name': name,
      if (handle != null) 'username': handle,
      if (bio != null) 'bio': bio,
      if (age != null) 'age': age,
      if (gender != null) 'gender': gender,
      if (whatsappNumber != null) 'whatsapp_number': whatsappNumber,
      if (facebookUrl != null) 'facebook_url': facebookUrl,
      if (instagramUrl != null) 'instagram_url': instagramUrl,
      if (youtubeUrl != null) 'youtube_url': youtubeUrl,
    });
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
  static Future<ApiResult<bool>> requestSeat(String roomId, int seatIndex) async {
    if (!ApiConfig.isConfigured) {
      return ApiConfig.allowReviewAuth ? ApiResult.success(true) : ApiResult.unavailable('Guest seats will be available when the service is connected.');
    }
    final r = await _request('POST', '/rooms/$roomId/seats/request', body: {'seat': seatIndex});
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> acceptSeat(String roomId, String userId, int seatIndex) async {
    if (!ApiConfig.isConfigured) {
      return ApiConfig.allowReviewAuth ? ApiResult.success(true) : ApiResult.unavailable('Guest seats will be available when the service is connected.');
    }
    final r = await _request('POST', '/rooms/$roomId/seats/accept', body: {'userId': userId, 'seat': seatIndex});
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> declineSeat(String roomId, String userId, int seatIndex) async {
    if (!ApiConfig.isConfigured) {
      return ApiConfig.allowReviewAuth ? ApiResult.success(true) : ApiResult.unavailable('Guest seats will be available when the service is connected.');
    }
    final r = await _request('POST', '/rooms/$roomId/seats/decline', body: {'userId': userId, 'seat': seatIndex});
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
          list = List<LiveRoom>.from(all)..sort((a, b) => b.viewers.compareTo(a.viewers));
          break;
        case 'Following':
          list = all.where((r) => AppState.instance.followedHostIds.contains(r.host.id)).toList();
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
    final r = await _request('GET', '/rooms/live?category=${Uri.encodeQueryComponent(category)}');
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
    return ApiResult.success(d is Map ? LiveRoom.fromJson(d.cast<String, dynamic>()) : null);
  }

  static Future<ApiResult<bool>> joinRoom(String id) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true); // viewing UI is local; presence joins with the RTC backend
    final r = await _request('POST', '/rooms/$id/join');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<bool>> leaveRoom(String id) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/rooms/$id/leave');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  /// POST /rooms — publishes a live room (requires the streaming
  /// backend; without it the room runs as an on-device preview so
  /// the host UI can be reviewed honestly with zero audience).
  static Future<ApiResult<Map<String, dynamic>>> createRoom(String title, String category, bool audio) async {
    if (!ApiConfig.isConfigured) return ApiResult.success({'roomId': 'preview', 'published': false});
    final r = await _request('POST', '/rooms', body: {'title': title, 'category': category, 'audio': audio});
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  // ---------------------------------------------------------------
  // Gifts — GET /gifts, POST /gifts/send
  // A gift is sent ONLY when the server confirms it. There is no
  // local coin deduction path anywhere in the app.
  // ---------------------------------------------------------------
  static Future<ApiResult<List<GiftItem>>> getGifts() async => ApiResult.success(AppData.gifts);

  static Future<ApiResult<Map<String, dynamic>>> sendGift({required String roomId, required String giftId, required int qty}) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Gifting will be available as soon as the service is connected.');
    final r = await _request('POST', '/gifts/send', body: {'roomId': roomId, 'giftId': giftId, 'qty': qty});
    if (!r.isSuccess) return ApiResult.error(r.message);
    // Server confirms the send AND returns the new wallet balance;
    // only then does the app apply it.
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (d['coins'] is num) AppState.instance.applyServerWallet(coins: (d['coins'] as num).toInt());
    return ApiResult.success(d);
  }

  // ---------------------------------------------------------------
  // Wallet — GET /wallet, GET /wallet/transactions,
  // POST /wallet/payout-request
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
      AppState.instance.applyServerWallet(coins: (d['coins'] as num).toInt(), diamonds: (d['diamonds'] as num).toInt());
    }
    return ApiResult.success(d);
  }

  static Future<ApiResult<List<Txn>>> getTransactions() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(AppData.transactions);
    final r = await _request('GET', '/wallet/transactions');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data).map(Txn.fromJson).toList());
  }

  static Future<ApiResult<bool>> requestPayout(int diamonds, String method) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Payouts will be available as soon as the service is connected.');
    final r = await _request('POST', '/wallet/payout-request', body: {'diamonds': diamonds, 'method': method});
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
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
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Payments are not live yet.');
    final r = await _request('POST', '/payments/orders', body: {'kind': kind, 'refId': refId, 'amountRs': amountRs, 'gateway': gateway});
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  static Future<ApiResult<String>> paymentOrderStatus(String orderId) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Payments are not live yet.');
    final r = await _request('GET', '/payments/orders/$orderId');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    if (d is Map && d['status'] != null) return ApiResult.success('${d['status']}');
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
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Rewards will be available as soon as the service is connected.');
    final r = await _request('POST', '/rewards/checkin');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  static Future<ApiResult<Map<String, dynamic>>> claimTask(String taskId) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Rewards will be available as soon as the service is connected.');
    final r = await _request('POST', '/rewards/tasks/$taskId/claim');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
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
    if (etaRaw is String && etaRaw.isNotEmpty) etaAt = DateTime.tryParse(etaRaw);
    AppState.instance.applyLiveApproval(
      status: status,
      etaText: d['eta_text']?.toString(),
      etaAt: etaAt,
      reason: d['reason']?.toString(),
    );
  }

  /// POST /kyc/submit (multipart: cnic_number, cnic_front,
  /// cnic_back, selfie). Success here means SUBMITTED, not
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
    final last4 = digits.length >= 4 ? digits.substring(digits.length - 4) : digits;
    if (!ApiConfig.isConfigured) {
      AppState.instance.applyKyc(status: KycStatus.pending, cnicLast4: last4);
      return ApiResult.success(true);
    }
    final r = await _multipart('/kyc/submit', {'cnic_number': digits}, {
      'cnic_front': frontPath,
      'cnic_back': backPath,
      'selfie': selfiePath,
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    AppState.instance.applyKyc(status: KycStatus.pending, cnicLast4: last4);
    return ApiResult.success(true);
  }

  /// GET /kyc/status { status, reason }.
  static Future<ApiResult<Map<String, dynamic>>> getKycStatus() async {
    if (!ApiConfig.isConfigured) {
      final s = AppState.instance;
      return ApiResult.success({'status': s.kycStatus.name, 'reason': s.kycRejectReason});
    }
    final r = await _request('GET', '/kyc/status');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    final raw = '${d['status'] ?? ''}';
    AppState.instance.applyKyc(
      status: KycStatus.values.firstWhere((e) => e.name == raw, orElse: () => KycStatus.none),
      reason: d['reason']?.toString(),
    );
    return ApiResult.success(d);
  }

  /// GET /verification/plans — admin-set plans (price + duration).
  /// Demo: the AppConfig defaults (admin overrides via /config).
  static Future<ApiResult<List<Map<String, dynamic>>>> getVerificationPlans() async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.success(AppConfig.verificationPlans.map((p) => p.toJson()).toList());
    }
    final r = await _request('GET', '/verification/plans');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data));
  }

  /// POST /verification/buy { plan } — blue-tick purchase.
  /// Demo: payments are NOT live, so this is always
  /// "unavailable" — a purchase is never faked. Connected: the
  /// server confirms the payment and returns the active plan.
  static Future<ApiResult<Map<String, dynamic>>> buyVerification(String planId) async {
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable('Blue tick purchase will be available once payments are connected. Your request has not been charged.');
    }
    final r = await _request('POST', '/verification/buy', body: {'plan': planId});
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

  /// POST /posts (multipart: media, caption, type). Demo: the
  /// post is added to the local feed (PostService).
  static Future<ApiResult<Map<String, dynamic>>> createPost({
    required String path,
    required bool isVideo,
    String caption = '',
  }) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(const {'local': true});
    final r = await _multipart('/posts', {'caption': caption, 'type': isVideo ? 'video' : 'photo'}, {'media': path});
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  /// POST /posts/:id/like { like: bool } -> { likes_count }.
  static Future<ApiResult<int?>> likePost(String postId, bool like) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(null);
    final r = await _request('POST', '/posts/$postId/like', body: {'like': like});
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    final count = d is Map ? (d['likes_count'] as num?)?.toInt() : null;
    return ApiResult.success(count);
  }

  /// POST /posts/:id/comments { text } -> { comment, comments_count }.
  static Future<ApiResult<Map<String, dynamic>>> commentPost(String postId, String text, {String? imagePath}) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(const {});
    final r = await _request('POST', '/posts/$postId/comments', body: {
      'text': text,
      if (imagePath != null && imagePath.isNotEmpty) 'image_path': imagePath,
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success((r.data as Map?)?.cast<String, dynamic>() ?? const {});
  }

  /// POST /posts/:id/save { save: bool }.
  static Future<ApiResult<bool>> savePost(String postId, bool save) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/posts/$postId/save', body: {'save': save});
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
  static Future<ApiResult<bool>> toggleFollow(String hostId, bool follow) async {
    if (!ApiConfig.isConfigured) {
      // Follow state is a local UI preference until accounts sync.
      return ApiResult.success(true);
    }
    final r = await _request(follow ? 'POST' : 'DELETE', '/users/$hostId/follow');
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<List<ChatThread>>> getThreads() async {
    if (!ApiConfig.isConfigured) {
      // The pinned welcome conversation (created once at
      // registration) always sits on top of the local list.
      final local = AppState.instance.hasWelcomeThread ? [welcomeThread, ...AppData.threads] : AppData.threads;
      return ApiResult.success(local);
    }
    final r = await _request('GET', '/chats');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data).map(ChatThread.fromJson).toList());
  }

  static Future<ApiResult<bool>> sendChatMessage(String peerId, String text) async {
    if (!ApiConfig.isConfigured) {
      // Video issue #20: Chats did nothing at all. In review mode
      // (no backend yet) sending works locally so the chat flow
      // can be exercised; the message lives in the chat screen's
      // session state. Once the backend is connected, delivery is
      // always server-confirmed.
      return ApiConfig.allowReviewAuth ? ApiResult.success(true) : ApiResult.unavailable('Messaging will be available as soon as the service is connected.');
    }
    final r = await _request('POST', '/chats/$peerId/messages', body: {'text': text});
    return r.isSuccess ? ApiResult.success(true) : ApiResult.error(r.message);
  }

  static Future<ApiResult<List<AppNotification>>> getNotifications() async {
    if (!ApiConfig.isConfigured) return ApiResult.success(AppData.notifications);
    final r = await _request('GET', '/notifications');
    if (!r.isSuccess) return ApiResult.error(r.message);
    return ApiResult.success(_listOf(r.data).map(AppNotification.fromJson).toList());
  }

  static Future<ApiResult<({List<Host> hosts, List<LiveRoom> rooms})>> search(String query) async {
    if (!ApiConfig.isConfigured) {
      final q = query.trim().toLowerCase();
      if (q.isEmpty) return ApiResult.success((hosts: <Host>[], rooms: <LiveRoom>[]));
      final hosts = AppData.hosts.where((h) => h.name.toLowerCase().contains(q) || h.username.toLowerCase().contains(q)).toList();
      final rooms = AppData.rooms.where((r) => r.title.toLowerCase().contains(q) || r.host.name.toLowerCase().contains(q)).toList();
      return ApiResult.success((hosts: hosts, rooms: rooms));
    }
    final r = await _request('GET', '/search?q=${Uri.encodeQueryComponent(query)}');
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = (r.data as Map?)?.cast<String, dynamic>() ?? const {};
    return ApiResult.success((
      hosts: _listOf(d['hosts']).map(Host.fromJson).toList(),
      rooms: _listOf(d['rooms']).map(LiveRoom.fromJson).toList(),
    ));
  }
}
