import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/widgets.dart';

import '../data/app_config.dart';
import '../data/catalog.dart';
import 'api_service.dart';

/// Live RTC state of the one Agora channel the app is in.
enum AgoraStatus {
  /// Not in any channel (never joined, or left).
  idle,

  /// Token fetched, join request sent, waiting for the engine's
  /// onJoinChannelSuccess confirmation.
  joining,

  /// In the channel — local stream publishing (host) or receiving
  /// (audience). Remote uids arrive in [AgoraService.remoteUids].
  live,

  /// The last join failed (bad token, no Agora on the server, no
  /// network, engine error). [AgoraService.lastError] says why.
  failed,

  /// Live streaming is not available at all (no backend, or the
  /// backend has no Agora App ID). The app stays in local-preview
  /// demo mode — this is a state, not an error.
  unavailable,
}

/// Agora RTC, the app's live-video engine (Batch 13).
///
/// The contract, end to end:
///   • the App ID comes ONLY from GET /config -> `agora_app_id`
///     ([AppConfig.agoraAppId]) — it follows admin credential
///     rotation with no app update; it is NEVER hard-coded here,
///     and the certificate NEVER reaches the app at all;
///   • the token comes from POST /agora/token
///     ([ApiService.fetchAgoraToken]) — the server mints it from
///     the ACTIVE credential, bound to one channel + the signed-in
///     user's own uid;
///   • one channel per room: the room's `agora_channel` (the room
///     id). A PK battle runs in the SAME channel — the opponent is
///     just another broadcaster there, so their video arrives as a
///     remote uid, never a second channel.
///
/// When Agora is not available ([isAvailable] false) every call
/// fails closed with `false` / [AgoraStatus.unavailable] and the
/// screens keep their honest local preview — the service NEVER
/// throws, so a missing backend or a missing engine can never
/// crash a room.
class AgoraService {
  AgoraService._();

  static final AgoraService instance = AgoraService._();

  /// True only when live RTC is possible at all: the backend is
  /// connected AND it published an Agora App ID.
  static bool get isAvailable => ApiConfig.isConfigured && AppConfig.agoraAppId.isNotEmpty;

  /// The channel a room joins: the server's `agora_channel` when
  /// present, otherwise the room id. Sanitised to the charset the
  /// token endpoint accepts (letters, digits, space, `_` `.` `-`,
  /// max 64 chars) — a bad channel name is a 400 on the server,
  /// never a silent failure here.
  static String channelFor(LiveRoom room) {
    var c = room.agoraChannel;
    // Hyphen last in the class so it is a literal, not a range.
    c = c.replaceAll(RegExp(r'[^A-Za-z0-9_. -]'), '-').trim();
    if (c.isEmpty) c = 'mizolive-live';
    if (c.length > 64) c = c.substring(0, 64);
    return c;
  }

  RtcEngine? _engine;
  RtcEngineEventHandler? _handler;
  String? _channel;
  bool _isHost = false;
  bool _tokenRefreshing = false;
  Completer<bool>? _joinCompleter;
  Future<bool>? _joinFuture;

  /// Current RTC state (listen to this to swap preview <-> live).
  final ValueNotifier<AgoraStatus> status = ValueNotifier(AgoraStatus.idle);

  /// Remote user ids publishing in the channel right now. The
  /// screen owns one [VideoViewController] per uid and disposes it
  /// when the uid leaves. Always assigned as a NEW set so
  /// listeners fire.
  final ValueNotifier<Set<int>> remoteUids = ValueNotifier(<int>{});

  /// Our own uid in the channel (the server-assigned user id from
  /// the token), or null when not joined.
  final ValueNotifier<int?> localUid = ValueNotifier<int?>(null);

  /// Why the last join failed, in plain words (server message
  /// when there is one). Null when nothing failed yet.
  String? lastError;

  RtcEngine? get engine => _engine;
  String? get channel => _channel;
  bool get isLive => status.value == AgoraStatus.live;
  bool get isHost => _isHost;

  Future<RtcEngine?> _ensureEngine() async {
    if (_engine != null) return _engine;
    try {
      final engine = createAgoraRtcEngine();
      await engine.initialize(RtcEngineContext(appId: AppConfig.agoraAppId));
      await engine.enableVideo();
      _handler = RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          // A late success (after the join timed out and we left)
          // must not resurrect a dead join — only a join still in
          // flight for THIS channel counts.
          if (status.value != AgoraStatus.joining) return;
          if (connection.channelId != null && connection.channelId != _channel) return;
          localUid.value = connection.localUid;
          status.value = AgoraStatus.live;
          if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
            _joinCompleter!.complete(true);
          }
        },
        onUserJoined: (RtcConnection connection, int rUid, int elapsed) {
          remoteUids.value = {...remoteUids.value, rUid};
        },
        onUserOffline: (RtcConnection connection, int rUid, UserOfflineReasonType reason) {
          remoteUids.value = remoteUids.value.where((u) => u != rUid).toSet();
        },
        onLeaveChannel: (RtcConnection connection, RtcStats stats) {
          remoteUids.value = <int>{};
          localUid.value = null;
          // Only a live/joining session leaves — a failed join's
          // cleanup leave must not erase the failed state.
          if (status.value == AgoraStatus.live || status.value == AgoraStatus.joining) {
            status.value = AgoraStatus.idle;
          }
          if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
            _joinCompleter!.complete(false);
          }
        },
        onTokenPrivilegeWillExpire: (RtcConnection connection, String token) {
          unawaited(_refreshToken());
        },
        onError: (ErrorCodeType err, String msg) {
          lastError = msg.isNotEmpty ? msg : 'Live engine error ($err).';
        },
      );
      engine.registerEventHandler(_handler!);
      _engine = engine;
      return engine;
    } catch (e) {
      // Engine creation fails on platforms without the native
      // RTC library (tests, web harness without the plugin) —
      // that is "unavailable", never a crash.
      lastError = 'Live engine could not start.';
      _engine = null;
      return null;
    }
  }

  /// Join [channel] as a host (broadcaster, publishes camera +
  /// mic) or a viewer (audience, receives only). Returns true
  /// only after the engine confirms the join. A second call while
  /// a join is in flight awaits the same join; joining a
  /// different channel leaves the old one first.
  Future<bool> join({required String channel, required bool asHost}) async {
    if (!isAvailable) {
      status.value = AgoraStatus.unavailable;
      lastError = 'Live streaming is not set up yet.';
      return false;
    }
    if (isLive && _channel == channel && _isHost == asHost) return true;
    if (_joinFuture != null) return _joinFuture!;
    if (isLive || status.value == AgoraStatus.joining) {
      await leave();
    }
    final future = _joinInner(channel: channel, asHost: asHost);
    _joinFuture = future;
    try {
      return await future;
    } finally {
      _joinFuture = null;
    }
  }

  Future<bool> _joinInner({required String channel, required bool asHost}) async {
    status.value = AgoraStatus.joining;
    lastError = null;
    final tokenResult = await ApiService.fetchAgoraToken(channel: channel, publisher: asHost);
    if (!tokenResult.isSuccess || tokenResult.data == null) {
      status.value = AgoraStatus.failed;
      lastError = tokenResult.message.isNotEmpty ? tokenResult.message : 'Could not get a streaming token.';
      return false;
    }
    final token = tokenResult.data!;
    final engine = await _ensureEngine();
    if (engine == null) {
      status.value = AgoraStatus.failed;
      return false;
    }
    _channel = channel;
    _isHost = asHost;
    _joinCompleter = Completer<bool>();
    try {
      await engine.joinChannel(
        token: token.token,
        channelId: channel,
        uid: token.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
          clientRoleType: asHost ? ClientRoleType.clientRoleBroadcaster : ClientRoleType.clientRoleAudience,
          publishCameraTrack: asHost,
          publishMicrophoneTrack: asHost,
          autoSubscribeAudio: true,
          autoSubscribeVideo: true,
        ),
      );
    } catch (_) {
      status.value = AgoraStatus.failed;
      lastError = 'Could not join the live channel.';
      _joinCompleter = null;
      return false;
    }
    // The join call returning only means the request was sent —
    // the engine's onJoinChannelSuccess is the real confirmation.
    // A missing confirmation in 12s is a failed join, not a
    // silent half-live room.
    final joined = await _joinCompleter!.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => false,
    );
    _joinCompleter = null;
    if (!joined) {
      status.value = AgoraStatus.failed;
      lastError ??= 'Could not join the live channel. Check your connection and try again.';
      try {
        await engine.leaveChannel();
      } catch (_) {}
      return false;
    }
    return true;
  }

  /// Leave the current channel (keeps the engine warm for the
  /// next room — [release] is for a full teardown).
  Future<void> leave() async {
    if (_joinCompleter != null && !_joinCompleter!.isCompleted) {
      _joinCompleter!.complete(false);
    }
    _channel = null;
    remoteUids.value = <int>{};
    localUid.value = null;
    if (status.value != AgoraStatus.idle) status.value = AgoraStatus.idle;
    final engine = _engine;
    if (engine == null) return;
    try {
      await engine.leaveChannel();
    } catch (_) {}
  }

  /// Full teardown: unregister the handler, leave, release the
  /// engine. The next join builds a fresh engine.
  Future<void> release() async {
    await leave();
    final engine = _engine;
    final handler = _handler;
    _engine = null;
    _handler = null;
    if (engine == null) return;
    try {
      if (handler != null) engine.unregisterEventHandler(handler);
      await engine.release();
    } catch (_) {}
  }

  /// Host mic on/off. No-op (true) when not live — the screen's
  /// local mute flag still drives the mute badge.
  Future<bool> setMicrophoneMuted(bool muted) async {
    final engine = _engine;
    if (engine == null || !isLive) return true;
    try {
      await engine.muteLocalAudioStream(muted);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Host camera on/off. Disabling stops both capture and publish;
  /// re-enabling restores both.
  Future<bool> setVideoEnabled(bool enabled) async {
    final engine = _engine;
    if (engine == null || !isLive) return true;
    try {
      await engine.enableLocalVideo(enabled);
      await engine.muteLocalVideoStream(!enabled);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Front <-> back camera (host only, live only).
  Future<bool> switchCamera() async {
    final engine = _engine;
    if (engine == null || !isLive) return false;
    try {
      await engine.switchCamera();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The token lives ~1h; the engine warns 30s before it
  /// expires. A fresh token keeps the stream alive without a
  /// rejoin — a failed refresh just lets the token lapse (the
  /// user drops, honestly, instead of a fake "still live").
  Future<void> _refreshToken() async {
    if (_tokenRefreshing || _channel == null) return;
    _tokenRefreshing = true;
    try {
      final engine = _engine;
      if (engine == null) return;
      final result = await ApiService.fetchAgoraToken(channel: _channel!, publisher: _isHost);
      if (result.isSuccess && result.data != null) {
        await engine.renewToken(result.data!.token);
      }
    } catch (_) {
      // Renewal failure is not fatal here — the stream keeps
      // running until the old token actually expires.
    } finally {
      _tokenRefreshing = false;
    }
  }

  /// Local preview controller (host). The CALLER owns it and must
  /// dispose it when the room closes. Null when no engine exists
  /// (not joined) — the caller falls back to the local camera.
  VideoViewController? buildLocalVideoController() {
    final engine = _engine;
    if (engine == null) return null;
    return VideoViewController(
      rtcEngine: engine,
      canvas: const VideoCanvas(uid: 0),
    );
  }

  /// Remote video controller for one remote uid. The CALLER owns
  /// it and must dispose it when the uid leaves. Null when no
  /// engine exists or no channel is joined.
  VideoViewController? buildRemoteVideoController(int uid) {
    final engine = _engine;
    final channel = _channel;
    if (engine == null || channel == null || uid == 0) return null;
    return VideoViewController.remote(
      rtcEngine: engine,
      canvas: VideoCanvas(uid: uid),
      connection: RtcConnection(channelId: channel),
    );
  }
}
