import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'api_service.dart';
import 'notification_service.dart';

/// Background message handler (FCM push, 2026-11-29 §11).
///
/// Runs in a separate isolate when a data message arrives while
/// the app is terminated. The backend always sends a notification
/// payload alongside the data, so the system tray shows the
/// message by itself; this handler only needs to exist (and
/// Firebase to be ready) so the data payload is not dropped.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// What tapping a push should open. Pure function of the data
/// payload (see [PushService.routeFor]), so it is unit-testable
/// without Firebase.
enum PushRoute {
  /// A host went live — open that live room.
  liveRoom,

  /// Anything else (announcement, payout, kyc, topup, agency,
  /// ...) — the Notifications screen, where the matching local
  /// notification already landed.
  notifications,

  /// No kind in the payload — the notification itself is the
  /// whole message; tapping it opens nothing.
  none,
}

/// FCM push (2026-11-29 §11) — Firebase project "Mizo Live"
/// (mizo-live), Android app com.mizolive.app.
///
/// Lifecycle: [init] runs from main() after Firebase is
/// initialized and the session token is restored. Everything
/// Firebase touches is guarded — push is best-effort and a
/// Firebase problem must never stop the app from starting.
/// A real push only reaches a device once the backend has the
/// service-account key (admin → "Firebase / Push") AND the app
/// registered a token; until then this service silently does
/// nothing harmful.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// Set by the app shell (main.dart): open a live room by id.
  void Function(String roomId)? onOpenLiveRoom;

  /// Set by the app shell: open the Notifications screen.
  void Function()? onOpenNotifications;

  /// A live-room id from a tap that arrived before the home
  /// stage existed (terminated launch). The shell drains it once
  /// home is showing (see [takePendingLiveRoomId]).
  String? pendingLiveRoomId;

  /// True when a tap for a non-live kind arrived before home.
  bool pendingOpenNotifications = false;

  bool _started = false;
  String? _pendingToken;

  /// Route for a push data payload, by `kind`:
  /// - `live` + roomId → open that live room.
  /// - `live` without roomId, or any other kind → Notifications.
  /// - no kind at all → nothing to open.
  static PushRoute routeFor(Map<String, String> data) {
    final kind = (data['kind'] ?? '').trim().toLowerCase();
    if (kind == 'live' &&
        (data['roomId'] ?? '').trim().isNotEmpty) {
      return PushRoute.liveRoom;
    }
    if (kind.isEmpty) return PushRoute.none;
    return PushRoute.notifications;
  }

  /// Registers the background handler, asks for notification
  /// permission, fetches the device token and registers it, and
  /// subscribes to foreground messages, taps and token refreshes.
  /// Safe to call in tests and in demo mode — every Firebase call
  /// is guarded and a failure just means "no push this run".
  Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
    } catch (_) {}
    try {
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);
      // NOTE: getToken/onTokenRefresh are deprecated in
      // firebase_messaging 17.x in favour of register() /
      // onRegistered — but those yield a Firebase Installation ID
      // (FID), not the classic FCM registration token, and the
      // backend's POST /push/token (32–512 chars) + FCM HTTP v1
      // send both expect the classic token. Keep the deprecated
      // calls until the backend speaks FIDs.
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh.listen(_registerToken);
    } catch (_) {}
    // Terminated launch: the tap that started the app. The shell
    // is not built yet, so the callback is not set — the room id
    // (if any) waits in [pendingLiveRoomId] for the shell.
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _handleOpenedMessage(initial);
    } catch (_) {}
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {}
    try {
      // ignore: deprecated_member_use — see the note above: the
      // backend needs the classic FCM registration token, not
      // the FID that register()/onRegistered would yield.
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _registerToken(token);
      }
    } catch (_) {}
  }

  /// Called by the shell right after sign-in / registration, so a
  /// token fetched while signed out still reaches the backend.
  Future<void> registerPendingToken() async {
    final token = _pendingToken;
    if (token == null || token.isEmpty) return;
    if (!AppState.instance.isSignedIn) return;
    await _registerToken(token);
  }

  /// Drains the pending live-room id (null when nothing pending).
  String? takePendingLiveRoomId() {
    final id = pendingLiveRoomId;
    pendingLiveRoomId = null;
    return id;
  }

  /// Drains the pending "open notifications" flag.
  bool takePendingOpenNotifications() {
    final value = pendingOpenNotifications;
    pendingOpenNotifications = false;
    return value;
  }

  /// POST /v1/push/token via [ApiService]. Signed out → remember
  /// the token and retry after sign-in. A failed POST is
  /// remembered the same way and retried on the next token
  /// refresh or cold start — never fatal.
  Future<void> _registerToken(String token) async {
    if (!AppState.instance.isSignedIn) {
      _pendingToken = token;
      return;
    }
    _pendingToken = null;
    try {
      final r = await ApiService.registerPushToken(token);
      if (!r.isSuccess) _pendingToken = token;
    } catch (_) {
      _pendingToken = token;
    }
  }

  /// Foreground message: FCM does not display anything itself
  /// while the app is open, so the message lands in the app's own
  /// local notification centre (Notifications screen + badge).
  void _handleForegroundMessage(RemoteMessage message) {
    final notification = message.notification;
    final title = (notification?.title ?? message.data['title'] ?? '')
        .trim();
    final body = (notification?.body ?? message.data['body'] ?? '')
        .trim();
    final kind = (message.data['kind'] ?? '').trim().toLowerCase();
    NotificationService.instance.add(
      title: title.isEmpty ? 'Mizo Live' : title,
      body: body,
      icon: kind == 'live' ? Icons.live_tv : Icons.notifications,
    );
  }

  /// A tapped push: keep it in the local centre, then route by
  /// `kind`. While the shell is not home yet the destination
  /// waits in the pending fields for the shell to drain.
  void _handleOpenedMessage(RemoteMessage message) {
    final data = message.data.map(
      (key, value) => MapEntry(key, value.toString()),
    );
    _handleForegroundMessage(message);
    switch (routeFor(data)) {
      case PushRoute.liveRoom:
        final roomId = data['roomId']!.trim();
        if (onOpenLiveRoom != null) {
          onOpenLiveRoom!(roomId);
        } else {
          pendingLiveRoomId = roomId;
        }
      case PushRoute.notifications:
        if (onOpenNotifications != null) {
          onOpenNotifications!();
        } else {
          pendingOpenNotifications = true;
        }
      case PushRoute.none:
        break;
    }
  }
}
