import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/services/api_service.dart';
import 'package:mizolive/services/connectivity_service.dart';
import 'package:mizolive/services/device_integrity.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fake backend for widget tests (Batch 15 test fixes).
///
/// The app's base URL is live (`https://mizolive.store`), so demo
/// mode is gone and every [ApiService] call would hit the real
/// network in tests. Tests install this fake as
/// [ApiService.testTransport] instead: auth/register/OTP, rooms,
/// seats, wallet, posts and the rest answer with canned success,
/// while every MONEY endpoint answers `unavailable` — the exact
/// contract the tests assert ("Payments are not live yet",
/// "Gifting is not live yet", "Rewards are not live yet"), with
/// balances exactly unchanged. Nothing here is production code:
/// the app never installs it, and the fake never returns a token
/// (so the secure-storage method channel is never touched).
///
/// Endpoints the tests never exercise answer `error` on purpose:
/// a loud failure beats a slow real-network hang if a new test
/// reaches an endpoint this fake does not know yet.
class FakeBackend {
  FakeBackend();

  /// Server-shaped DEMO seed posts (mirrors
  /// PostService._seedPosts): the feed test reads them through
  /// GET /posts exactly as the server would serve them.
  static List<Map<String, dynamic>> seedPosts() {
    final now = DateTime.now();
    Map<String, dynamic> post({
      required String id,
      required String authorId,
      required String authorName,
      required String authorHandle,
      required bool isVideo,
      required String caption,
      required Duration ago,
      required int likes,
      required int comments,
      required int shares,
    }) {
      return {
        'id': id,
        'authorId': authorId,
        'authorName': authorName,
        'authorHandle': authorHandle,
        'path': '',
        'isVideo': isVideo,
        'caption': caption,
        'createdAt': now.subtract(ago).millisecondsSinceEpoch,
        'isSeed': true,
        'likesCount': likes,
        'commentsCount': comments,
        'sharesCount': shares,
        'liked': false,
        'saved': false,
        'followingAuthor': false,
        'allowComments': true,
        'isPrivate': false,
        'comments': const [],
      };
    }

    return [
      post(
        id: 'seed-1',
        authorId: 'seed-ayesha',
        authorName: 'Ayesha Khan',
        authorHandle: '@ayesha',
        isVideo: false,
        caption: 'Evening vibes — new song cover coming tonight! What should I sing first?',
        ago: const Duration(hours: 2),
        likes: 128,
        comments: 12,
        shares: 9,
      ),
      post(
        id: 'seed-2',
        authorId: 'seed-bilal',
        authorName: 'Bilal Ahmed',
        authorHandle: '@bilal',
        isVideo: true,
        caption: 'My first week on Mizo Live — thank you for 500 followers!',
        ago: const Duration(hours: 7),
        likes: 342,
        comments: 41,
        shares: 23,
      ),
      post(
        id: 'seed-3',
        authorId: 'seed-sara',
        authorName: 'Sara Malik',
        authorHandle: '@sara',
        isVideo: false,
        caption: 'Behind the scenes of my audio room. See you at 9 tonight!',
        ago: const Duration(days: 1, hours: 3),
        likes: 87,
        comments: 8,
        shares: 4,
      ),
    ];
  }

  final Map<String, int> _likeCounts = {
    'seed-1': 128,
    'seed-2': 342,
    'seed-3': 87,
  };

  Future<ApiResult<dynamic>?> handle(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool money = false,
  }) async {
    // Multipart uploads (KYC documents, post media) ride here:
    // the server confirms the upload; the screens then re-read
    // the fresh status themselves. POST /posts returns the
    // created server post (2026-11-30 wiring) so PostService can
    // insert it instead of saving locally.
    if (method == 'MULTIPART') {
      if (path.split('?').first == '/posts') {
        final now = DateTime.now();
        return ApiResult.success({
          'id': 'p_fake_${now.microsecondsSinceEpoch}',
          'user_id': AppState.instance.userId,
          'author_name': AppState.instance.userName,
          'author_handle': AppState.instance.userHandle,
          'type': (body?['type'] as String?) ?? 'photo',
          'media_url': 'https://cdn.test/posts/p_fake_1.jpg',
          'caption': (body?['caption'] as String?) ?? '',
          'likes_count': 0,
          'comments_count': 0,
          'shares_count': 0,
          'liked': false,
          'saved': false,
          'following_author': false,
          'allow_comments': body?['allow_comments'] != '0',
          'is_private': body?['is_private'] == '1',
          'comments': const [],
          'created_at': now.toIso8601String(),
        });
      }
      return ApiResult.success(const {});
    }

    final clean = path.split('?').first;
    final s = AppState.instance;

    switch ('$method $clean') {
      // Auth — success, deliberately WITHOUT a token: the app
      // would persist a token through secure storage, whose
      // method channel has no implementation in tests.
      case 'POST /auth/login':
      case 'POST /auth/register':
      case 'POST /auth/verify-otp':
        return ApiResult.success(const {});
      case 'POST /auth/request-otp':
        return ApiResult.success(true);

      // Config — empty: the app keeps its built-in defaults
      // (applyFromJson tolerates every missing key).
      case 'GET /config':
        return ApiResult.success(const {});

      // Profile / wallet — mirror the current local state so a
      // server round-trip never clobbers what the test set up.
      case 'GET /users/me':
        return ApiResult.success({
          'name': s.userName,
          'handle': s.userHandle,
          'id': s.userId,
          'level': s.userLevel,
          'coins': s.coins,
          'diamonds': s.diamonds,
        });
      case 'POST /users/me':
        return ApiResult.success(true);
      case 'GET /wallet':
        return ApiResult.success({'coins': s.coins, 'diamonds': s.diamonds});
      case 'GET /wallet/transactions':
      case 'GET /wallet/payouts':
      case 'GET /chats':
      case 'GET /rooms/live':
      case 'GET /agencies':
      case 'GET /agencies/mine':
      case 'GET /referrals/mine':
      case 'GET /gifts/received':
      case 'GET /shop/items':
        return ApiResult.success(const []);

      // Rooms + seats.
      case 'POST /rooms':
        return ApiResult.success(const {
          'roomId': 'fake-room-1',
          'published': true,
          'channel': 'fake-room-1',
        });
      case 'GET /live/goal':
        return ApiResult.success(null); // no goal on this room
      case 'POST /live/goal':
      case 'POST /live/goal/cancel':
        return ApiResult.success(null);

      // Live approval / KYC — mirror the state the test set, so
      // a status re-read on screen open never overwrites it.
      case 'GET /live/approval-status':
        return ApiResult.success({
          'status': s.liveApprovalStatus.name,
          'eta_text': s.liveApprovalEtaText,
          'eta_at': s.liveApprovalEtaAt?.toIso8601String(),
          'reason': s.liveApprovalRejectReason,
        });
      case 'POST /live/request-approval':
        return ApiResult.success(const {'status': 'pending'});
      case 'GET /kyc/status':
        return ApiResult.success({
          'status': s.kycStatus.name,
          'reason': s.kycRejectReason,
        });

      // Blue tick — request-only (no purchase exists any more).
      case 'GET /verification/plans':
        return ApiResult.success(
          AppConfig.verificationPlans.map((p) => p.toJson()).toList(),
        );
      case 'POST /verification/request':
        return ApiResult.success(true);

      // Posts feed — the server-shaped DEMO seeds.
      case 'GET /posts':
        return ApiResult.success(seedPosts());

      // Notifications — mark-all-read (2026-11-30 wiring).
      case 'POST /notifications/read':
        return ApiResult.success(const {'read': 1});

      // Chat requests — empty by default (2026-11-30 wiring):
      // most tests pump the Chats tab, and a canned request
      // there would change its pixels (tour goldens) and height
      // (overflow at 360x640). The wiring test injects its own
      // canned request through its own transport instead.
      case 'GET /chats/requests':
        return ApiResult.success(const {
          'incoming': [],
          'outgoing': [],
        });

      // Money endpoints — honestly unavailable, exactly as the
      // app promises while payments are not connected. Balances
      // never move and nothing is ever faked as paid/sent.
      case 'POST /payments/orders':
        return ApiResult.unavailable('Payments are not live yet.');
      case 'POST /gifts/send':
        return ApiResult.unavailable(
          'Gifting will be available as soon as the service is connected.',
        );
      case 'POST /rewards/checkin':
        return ApiResult.unavailable(
          'Rewards will be available as soon as the service is connected.',
        );
    }

    // Parameterised paths.
    if (clean.startsWith('/rooms/') && clean.endsWith('/join')) {
      return ApiResult.success(const {});
    }
    if (clean.startsWith('/rooms/') && clean.endsWith('/leave')) {
      return ApiResult.success(const {});
    }
    if (clean.startsWith('/rooms/') && clean.contains('/seats/')) {
      return ApiResult.success(true);
    }
    if ((method == 'POST' || method == 'DELETE') &&
        RegExp(r'^/users/[^/]+/follow$').hasMatch(clean)) {
      return ApiResult.success(true);
    }
    if (clean.startsWith('/rewards/tasks/') && clean.endsWith('/claim')) {
      return ApiResult.unavailable(
        'Task rewards will be available as soon as the service is connected.',
      );
    }
    final likeMatch = RegExp(r'^/posts/([^/]+)/like$').firstMatch(clean);
    if (method == 'POST' && likeMatch != null) {
      final id = likeMatch.group(1)!;
      final liked = body?['like'] == true;
      final current = _likeCounts[id] ?? 0;
      final next = liked ? current + 1 : (current - 1).clamp(0, 1 << 30);
      _likeCounts[id] = next;
      return ApiResult.success({'likes_count': next});
    }

    // Post delete (2026-11-30 wiring): the server confirms the
    // delete; the local copy is dropped only then.
    final deleteMatch = RegExp(r'^/posts/([^/]+)$').firstMatch(clean);
    if (method == 'DELETE' && deleteMatch != null) {
      return ApiResult.success(const {'deleted': true});
    }

    // Chat request decisions (2026-11-30 wiring).
    final requestDecision =
        RegExp(r'^/chats/requests/([^/]+)/(accept|reject)$').firstMatch(clean);
    if (method == 'POST' && requestDecision != null) {
      return ApiResult.success(const {});
    }

    // Unknown endpoint: loud error, never a real network call.
    return ApiResult.error('FakeBackend: unhandled $method $clean');
  }
}

/// Installs everything widget tests need to run without a backend
/// or platform plugins: a mocked SharedPreferences store (the
/// method channel has no implementation in tests), the online
/// connectivity override (the real check never completes in
/// tests and leaves a dangling 5s timer), a clean device-
/// integrity report (the real check's method channel never
/// answers in tests, so the sensitive-action gate would hang
/// forever instead of passing), and the fake backend transport.
/// Call in setUp; undo with [uninstallTestDoubles].
void installTestDoubles() {
  SharedPreferences.setMockInitialValues({});
  ConnectivityService.testOnline = true;
  DeviceIntegrity.testOverride = const IntegrityReport();
  ApiService.testTransport = FakeBackend().handle;
}

/// Undoes [installTestDoubles]. Call in tearDown.
void uninstallTestDoubles() {
  ApiService.testTransport = null;
  ConnectivityService.testOnline = null;
  DeviceIntegrity.testOverride = null;
}
