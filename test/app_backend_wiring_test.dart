import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/chat_request.dart';
import 'package:mizolive/services/api_service.dart';
import 'package:mizolive/services/post_service.dart';
import 'package:mizolive/state/app_state.dart';

import 'api_fake.dart';

/// App-backend wiring tests (2026-11-30): the flows that used to
/// live on this device only now go through the server when the
/// backend is connected (the fake transport stands in for it).
/// Every test asserts the SERVER round-trip happened — a local-only
/// write would fail here, not pass quietly.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installTestDoubles();
  });

  tearDown(() {
    uninstallTestDoubles();
  });

  /// Canned pending incoming request for the chat-request tests
  /// ONLY. The shared fake answers empty requests by default so
  /// the Chats tab pixels stay baseline-identical for the tour
  /// goldens and the overflow test.
  Map<String, dynamic> cannedRequests() => {
        'incoming': [
          {
            'id': 'cr_fake_1',
            'from': {
              'id': 'ML-20001',
              'name': 'Ayesha Khan',
              'username': '@ayesha',
            },
            'to': {
              'id': AppState.instance.userId,
              'name': AppState.instance.userName,
              'username': AppState.instance.userHandle,
            },
            'message': 'Hi! I saw your profile and wanted to say hello.',
            'status': 'pending',
            'created_at': DateTime.now().toIso8601String(),
          },
        ],
        'outgoing': const [],
      };

  Future<ApiResult<dynamic>?> transportWithRequests(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool money = false,
  }) async {
    if (method == 'GET' && path.split('?').first == '/chats/requests') {
      return ApiResult.success(cannedRequests());
    }
    return FakeBackend().handle(method, path, body: body, money: money);
  }

  test('post create goes to the server, not local storage', () async {
    await PostService.instance.loadFeed();
    expect(PostService.instance.posts.length, 3);

    final ok = await PostService.instance.addPost(
      path: '/tmp/test-post.jpg',
      isVideo: false,
      caption: 'Hello server',
      allowComments: false,
      isPrivate: true,
    );
    expect(ok, true);

    final created = PostService.instance.posts.first;
    expect(created.id.startsWith('p_fake_'), true);
    expect(created.caption, 'Hello server');
    expect(created.allowComments, false);
    expect(created.isPrivate, true);
    // The server post is remote media, not a device file.
    expect(created.isRemoteMedia, true);
  });

  test('post delete goes to the server before the local copy drops',
      () async {
    await PostService.instance.loadFeed();
    expect(PostService.instance.postById('seed-1'), isNotNull);

    final ok = await PostService.instance.removePost('seed-1');
    expect(ok, true);
    expect(PostService.instance.postById('seed-1'), isNull);
    expect(PostService.instance.posts.length, 2);
  });

  test('notifications mark-all-read hits the server', () async {
    final r = await ApiService.markNotificationsRead();
    expect(r.isSuccess, true);
  });

  test('chat requests come from the server and accept goes through it',
      () async {
    ApiService.testTransport = transportWithRequests;
    final r = await ApiService.getChatRequests();
    expect(r.isSuccess, true);
    final d = r.data!;
    expect(d.incoming.length, 1);
    expect(d.incoming.first.peerName, 'Ayesha Khan');
    expect(d.incoming.first.peerId, 'ML-20001');
    expect(d.incoming.first.status, ChatRequestStatus.pending);
    expect(d.outgoing, isEmpty);

    AppState.instance.replaceChatRequests([...d.incoming, ...d.outgoing]);
    expect(AppState.instance.chatRequests.length, 1);
    expect(AppState.instance.isServerChatRequest('cr_fake_1'), true);

    final accepted = await ApiService.acceptChatRequest('cr_fake_1');
    expect(accepted.isSuccess, true);
    AppState.instance.acceptChatRequest('cr_fake_1');
    expect(
      AppState.instance.chatRequests.first.status,
      ChatRequestStatus.accepted,
    );
  });

  test('chat request reject goes through the server', () async {
    ApiService.testTransport = transportWithRequests;
    final r = await ApiService.getChatRequests();
    expect(r.isSuccess, true);
    final d = r.data!;
    AppState.instance.replaceChatRequests([...d.incoming, ...d.outgoing]);

    final rejected = await ApiService.rejectChatRequest('cr_fake_1');
    expect(rejected.isSuccess, true);
    AppState.instance.rejectChatRequest('cr_fake_1');
    expect(
      AppState.instance.chatRequests.first.status,
      ChatRequestStatus.rejected,
    );
  });

  test('live rooms data path for the PK sheet answers', () async {
    // The fake has no live rooms; the sheet shows the honest
    // "no hosts live" state instead of demo seeds when connected.
    // The sheet asks for 'Popular' (every live room) — an empty
    // category would hit the backend's exact-match branch and
    // always come back empty even when rooms are live.
    final r = await ApiService.getLiveRooms('Popular');
    expect(r.isSuccess, true);
    expect(r.data, isEmpty);
  });
}
