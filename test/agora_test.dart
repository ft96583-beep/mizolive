import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/data/catalog.dart';
import 'package:mizolive/services/agora_service.dart';
import 'package:mizolive/services/api_service.dart';

/// Batch 13 — Agora RTC integration coverage (pure logic only; no
/// engine is ever created here, so these run on the VM):
///  • the token model parses the POST /agora/token response and
///    rejects incomplete payloads (no fake token is ever used),
///  • the room channel comes from the server's `agora_channel`
///    and falls back to the room id,
///  • the channel name is sanitised to the charset the token
///    endpoint accepts (max 64 chars),
///  • `agora_app_id` flows from GET /config into AppConfig and an
///    absent key never wipes a known value,
///  • with no backend configured the service reports unavailable
///    and a join fails closed without touching the engine.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const fixtureHost = Host(
    id: 'hx1',
    name: 'Ayesha Khan',
    username: '@ayesha',
    level: 21,
    followers: 5200,
    seed: 3,
    country: 'PK',
    tagline: '',
    verified: true,
  );

  group('AgoraToken.fromJson', () {
    test('parses a full token response', () {
      final t = AgoraToken.fromJson({
        'token': '006abc',
        'channel': 'room_123',
        'uid': 42,
        'app_id': 'appid123',
        'expires_in': 3600,
      });
      expect(t, isNotNull);
      expect(t!.token, '006abc');
      expect(t.channel, 'room_123');
      expect(t.uid, 42);
      expect(t.appId, 'appid123');
      expect(t.expiresIn, 3600);
    });

    test('rejects a token without a token string', () {
      expect(AgoraToken.fromJson({'channel': 'room_123', 'uid': 42, 'app_id': 'appid123'}), isNull);
    });

    test('rejects a token without an app id', () {
      expect(AgoraToken.fromJson({'token': '006abc', 'channel': 'room_123', 'uid': 42}), isNull);
    });

    test('rejects a token without a uid', () {
      expect(AgoraToken.fromJson({'token': '006abc', 'channel': 'room_123', 'app_id': 'appid123'}), isNull);
    });

    test('defaults expires_in to 3600 when missing', () {
      final t = AgoraToken.fromJson({'token': '006abc', 'channel': 'room_123', 'uid': 7, 'app_id': 'appid123'});
      expect(t!.expiresIn, 3600);
    });
  });

  group('LiveRoom channel', () {
    test('fromJson reads agora_channel', () {
      final room = LiveRoom.fromJson({
        'id': 'room_abc',
        'host': {'id': 'hx1', 'name': 'Ayesha', 'username': '@ayesha', 'level': 21, 'followers': 1, 'seed': 3, 'country': 'PK', 'verified': false},
        'title': 'Live',
        'category': 'Chat',
        'viewers': 0,
        'seed': 3,
        'agora_channel': 'room_abc',
      });
      expect(room.agoraChannel, 'room_abc');
    });

    test('agoraChannel falls back to the room id', () {
      const room = LiveRoom(id: 'my-room', host: fixtureHost, title: 'Live', category: 'Chat', viewers: 0, seed: 3);
      expect(room.agoraChannel, 'my-room');
    });
  });

  group('AgoraService.channelFor', () {
    test('keeps a valid server channel unchanged', () {
      const room = LiveRoom(id: 'room_abc', channel: 'room_abc', host: fixtureHost, title: 'Live', category: 'Chat', viewers: 0, seed: 3);
      expect(AgoraService.channelFor(room), 'room_abc');
    });

    test('falls back to the room id when no channel is set', () {
      const room = LiveRoom(id: 'preview', host: fixtureHost, title: 'Live', category: 'Chat', viewers: 0, seed: 3);
      expect(AgoraService.channelFor(room), 'preview');
    });

    test('replaces characters the token endpoint rejects', () {
      const room = LiveRoom(id: 'room:1/2', host: fixtureHost, title: 'Live', category: 'Chat', viewers: 0, seed: 3);
      expect(AgoraService.channelFor(room), 'room-1-2');
    });

    test('truncates a channel longer than 64 chars', () {
      final longId = 'r' * 80;
      final room = LiveRoom(id: longId, host: fixtureHost, title: 'Live', category: 'Chat', viewers: 0, seed: 3);
      final channel = AgoraService.channelFor(room);
      expect(channel.length, 64);
      expect(channel, 'r' * 64);
    });

    test('never returns an empty channel', () {
      const room = LiveRoom(id: '', host: fixtureHost, title: 'Live', category: 'Chat', viewers: 0, seed: 3);
      expect(AgoraService.channelFor(room), isNotEmpty);
    });
  });

  group('AppConfig.agoraAppId', () {
    test('applyFromJson reads agora_app_id', () {
      AppConfig.agoraAppId = '';
      AppConfig.applyFromJson({'agora_app_id': '  abc123  '});
      expect(AppConfig.agoraAppId, 'abc123');
      AppConfig.agoraAppId = '';
    });

    test('an absent key never wipes a known app id', () {
      AppConfig.agoraAppId = 'known-app-id';
      AppConfig.applyFromJson({'currency': 'Rs'});
      expect(AppConfig.agoraAppId, 'known-app-id');
      AppConfig.agoraAppId = '';
    });

    test('an empty app id means not configured', () {
      AppConfig.agoraAppId = '';
      expect(AppConfig.agoraAppId, isEmpty);
    });
  });

  group('AgoraService availability', () {
    test('isAvailable is false with no Agora App ID configured', () {
      // Batch 12+13 build: ApiConfig.baseUrl IS set now (the live
      // Hostinger backend), but no agora_app_id has arrived from
      // /config yet — RTC stays unavailable until the admin adds
      // Agora credentials in the panel.
      expect(ApiConfig.isConfigured, isTrue);
      expect(AppConfig.agoraAppId, isEmpty);
      expect(AgoraService.isAvailable, isFalse);
    });

    test('join fails closed without touching the engine', () async {
      final ok = await AgoraService.instance.join(channel: 'room_abc', asHost: true);
      expect(ok, isFalse);
      expect(AgoraService.instance.status.value, AgoraStatus.unavailable);
      expect(AgoraService.instance.engine, isNull);
      expect(AgoraService.instance.isLive, isFalse);
    });

    test('leave is a safe no-op when never joined', () async {
      await AgoraService.instance.leave();
      expect(AgoraService.instance.isLive, isFalse);
    });
  });
}
