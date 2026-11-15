import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  /// Backend base URL, e.g. 'https://api.paklive.app/v1'.
  /// EMPTY = backend abhi connect nahi hua. Is surat mein:
  ///  • content endpoints khali data dete hain (screens honest
  ///    empty states dikhati hain),
  ///  • payment / paisay walay tamam flows "unavailable" dete
  ///    hain — jhoota success KABHI nahi,
  ///  • auth review-mode mein chalta hai (neeche dekho).
  static const String baseUrl = '';

  /// Optional bearer/API key the backend may require.
  static const String apiKey = '';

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

  // ---------------------------------------------------------------
  // Transport (dart:io HttpClient — zero third-party packages)
  // ---------------------------------------------------------------
  static Future<ApiResult<dynamic>> _request(String method, String path, {Map<String, dynamic>? body}) async {
    if (!ApiConfig.isConfigured) return ApiResult.unavailable('Backend is not connected yet.');
    final client = HttpClient()..connectionTimeout = ApiConfig.timeout;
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
    if (data is Map && data['token'] != null) _sessionToken = '${data['token']}';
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
    if (data is Map && data['token'] != null) _sessionToken = '${data['token']}';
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
    if (data is Map && data['token'] != null) _sessionToken = '${data['token']}';
    return ApiResult.success(true);
  }

  // ---------------------------------------------------------------
  // Profile — GET /users/me
  // ---------------------------------------------------------------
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
  static Future<ApiResult<bool>> updateProfile({String? name, String? handle, String? bio}) async {
    if (!ApiConfig.isConfigured) return ApiResult.success(true);
    final r = await _request('POST', '/users/me', body: {
      if (name != null) 'name': name,
      if (handle != null) 'username': handle,
      if (bio != null) 'bio': bio,
    });
    if (!r.isSuccess) return ApiResult.error(r.message);
    final d = r.data;
    if (d is Map) {
      AppState.instance.applyServerProfile(
        name: d['name']?.toString(),
        handle: d['handle']?.toString() ?? d['username']?.toString(),
        id: d['id']?.toString(),
        level: (d['level'] as num?)?.toInt(),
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
