import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/services/push_service.dart';

/// FCM push tap routing (2026-11-29 §11) — unit coverage of the
/// pure routing decision. Firebase itself is never touched here:
/// [PushService.routeFor] is a pure function of the data payload,
/// so these tests run without a device, a token or a backend.
void main() {
  group('PushService.routeFor', () {
    test('live + roomId opens the live room', () {
      expect(
        PushService.routeFor({'kind': 'live', 'roomId': 'r_1'}),
        PushRoute.liveRoom,
      );
    });

    test('live without roomId opens notifications', () {
      expect(
        PushService.routeFor({'kind': 'live'}),
        PushRoute.notifications,
      );
    });

    test('announcement opens notifications', () {
      expect(
        PushService.routeFor({'kind': 'announcement', 'campaign_id': '7'}),
        PushRoute.notifications,
      );
    });

    test('other kinds open notifications', () {
      for (final kind in ['payout', 'kyc', 'topup', 'agency']) {
        expect(
          PushService.routeFor({'kind': kind}),
          PushRoute.notifications,
        );
      }
    });

    test('no kind opens nothing', () {
      expect(PushService.routeFor({}), PushRoute.none);
      expect(
        PushService.routeFor({'title': 'Hi'}),
        PushRoute.none,
      );
    });

    test('kind is case-insensitive and roomId is trimmed', () {
      expect(
        PushService.routeFor({'kind': 'LIVE', 'roomId': '  r_2  '}),
        PushRoute.liveRoom,
      );
    });
  });
}
