import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../data/live_goal.dart';
import '../state/app_state.dart';
import '../services/agora_service.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../data/app_config.dart';
import '../widgets/camera_effects.dart';
import '../widgets/common.dart';
import '../widgets/gift_sheet.dart';
import '../widgets/gift_animation.dart';
import '../widgets/hearts.dart';
import '../widgets/live_goal_bar.dart';
import '../widgets/local_camera.dart';
import '../widgets/payment_flow.dart';
import '../widgets/seat_widgets.dart';
import '../widgets/share_sheet.dart';
import '../state/room_controller.dart';
import 'wallet_screen.dart';

/// Live room (video). Honest by design:
///  • chat starts EMPTY — the only messages are ones people in
///    this session actually send (no simulated audience),
///  • viewers = the room's real count (host rooms start at 0,
///    no random drift), likes start at 0 and count real taps,
///  • PK scores start 0 / 0,
///  • gifts are sent ONLY through the gift API — the celebration
///    animation plays after the server confirms, never before,
///  • end-live summary reports the real duration, peak viewers
///    and likes of THIS session. No diamonds are invented.
///
/// Video fixes applied here (VIDEO-ISSUES.md):
///  #13 guest seats moved from the top row to a side rail,
///  #14 tap anywhere on the screen to send hearts (heart button
///      removed), #15 Send button in chat, #16 pin a message,
///  #17 edit your own message, #18 host cannot gift themselves,
///  #19 host filters + moderator management, #32 End Live asks
///      for confirmation first.
class LiveRoomScreen extends StatefulWidget {
  final LiveRoom room;
  final bool hostMode;

  /// Guest-seat state (injectable for tests; a fresh controller is
  /// created per room otherwise).
  final RoomGuestController? guests;
  const LiveRoomScreen({
    super.key,
    required this.room,
    this.hostMode = false,
    this.guests,
  });

  @override
  State<LiveRoomScreen> createState() => _LiveRoomScreenState();
}

class _LiveRoomScreenState extends State<LiveRoomScreen> {
  final List<ChatMsg> _chat = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _heartsBurst = ValueNotifier<int>(0);
  Timer? _clock;
  int _elapsed = 0;
  int _likes = 0;
  int _pkLeft = 0;
  int _pkRight = 0;

  /// PK countdown (Batch 7, F-01): a PK round lasts 2 minutes.
  Timer? _pkTimer;
  int _pkSecondsLeft = 120;
  ChatMsg? _pinnedMsg;
  // Batch 8 (H-05/H-07): the shared working-effects pipeline.
  int _effectIndex = 0;
  double _effectIntensity = 1.0;
  // Batch 8 (H-09): host can turn the camera off — the room then
  // shows the host's DP instead of video.
  bool _cameraOff = false;
  // Batch 6 (V1-F5/F6/F7): host camera flip + mic mute + PK
  // challenge + Fans Club.
  final ValueNotifier<bool> _useFront = ValueNotifier<bool>(true);
  bool _micMuted = false;
  String? _pkOpponentName;
  // Proper PK (server-driven): the room's battle is polled from
  // GET /pk/room/:id — challenge prompts, scores, the countdown
  // and the winner all come from the server. RTC uids are
  // user_id * 1000 + slot, matched via the *_uid_base fields.
  Timer? _pkPollTimer;
  String? _pkBattleId;
  String? _pkPromptedId;
  String? _pkFinishedId;
  int? _pkHostUidBase;
  int? _pkOpponentUidBase;
  bool _pkCoHost = false;
  bool _ended = false;
  // Batch 13 — Agora RTC. [_agoraLive] = the engine confirmed the
  // join and the room is REALLY streaming; false = the honest
  // local-preview fallback (demo mode, or the join failed). The
  // local video controller is created once per live join and
  // disposed when the room closes; remote controllers are owned
  // one-per-uid and disposed when the uid leaves.
  bool _agoraLive = false;
  String? _agoraError;
  VideoViewController? _localVideo;
  final Map<int, VideoViewController> _remoteVideos = {};
  GiftItem? _animGift;
  String? _animSender;
  GiftItem? _comboGift;
  int _comboCount = 0;
  Timer? _comboTimer;

  // Live goal bar (2026-11-29): the server's goal for this room
  // (null = no goal set). Polled every 10 s — the bar moves ONLY
  // when the server says a verified gift landed. [_goal] is
  // replaced wholesale on every poll; the celebration fires
  // exactly on the active -> completed transition.
  LiveGoal? _goal;
  Timer? _goalTimer;
  bool _showGoalCelebration = false;
  Timer? _goalCelebrationTimer;
  late final RoomGuestController _guests =
      widget.guests ?? RoomGuestController(3);

  Host get _host => widget.room.host;
  bool get _iAmHost => widget.hostMode;
  int get _viewers => widget.room.viewers;

  /// The signed-in user as a room participant (seat requests).
  Host get _me {
    final s = AppState.instance;
    return Host(
      id: 'me',
      name: s.userName,
      username: s.userHandle,
      level: s.userLevel,
      followers: s.followers,
      seed: s.userSeed,
      country: 'PK',
      tagline: '',
      verified: s.isVerified,
    );
  }

  @override
  void initState() {
    super.initState();
    ApiService.joinRoom(widget.room.id);
    if (!_iAmHost) AppState.instance.recordRoomWatched();
    _guests.addListener(_onGuestsChanged);
    AgoraService.instance.status.addListener(_onAgoraStatus);
    AgoraService.instance.remoteUids.addListener(_onAgoraRemoteUids);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed++);
    });
    // Batch 7 (F-01): PK rooms open with the countdown running.
    if (widget.room.isPk) _startPkTimer();
    // Live goal bar: first read now, then every 10 s. Cheap on
    // the server (one small query) and the only way the bar can
    // move — a gift the server never saw cannot move it.
    unawaited(_refreshGoal());
    _goalTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _refreshGoal(),
    );
    // Batch 13 — Agora: join the room's channel when live
    // streaming is available (backend + App ID). Otherwise the
    // room keeps its honest local preview — nothing here blocks
    // on the join, and a failed join never crashes the room.
    unawaited(_tryAgoraJoin());
    // Proper PK: poll the room's battle from the server — the
    // challenged opponent gets the accept prompt here, scores
    // and the winner always come from the server.
    unawaited(_refreshPk());
    _pkPollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_refreshPk()),
    );
  }

  /// One PK poll: GET /pk/room/:id drives the whole PK UI.
  Future<void> _refreshPk() async {
    if (!mounted || !ApiConfig.isConfigured) return;
    final r = await ApiService.getRoomPk(widget.room.id);
    if (!mounted || !r.isSuccess || r.data == null) return;
    final b = r.data!;
    final status = '${b['status'] ?? ''}';
    final id = '${b['id'] ?? ''}';
    final host = (b['host'] as Map?)?.cast<String, dynamic>() ?? const {};
    final opp = (b['opponent'] as Map?)?.cast<String, dynamic>() ?? const {};
    final hostScore = (b['host_score'] as num?)?.toInt() ?? 0;
    final oppScore = (b['opponent_score'] as num?)?.toInt() ?? 0;
    _pkBattleId = id;
    _pkHostUidBase = (b['host_uid_base'] as num?)?.toInt();
    _pkOpponentUidBase = (b['opponent_uid_base'] as num?)?.toInt();
    final iAmOpponent = '${opp['id'] ?? ''}' == AppState.instance.userId;
    final otherName = _iAmHost
        ? '${opp['name'] ?? 'Opponent'}'
        : '${host['name'] ?? 'Host'}';

    if (status == 'challenged') {
      if (iAmOpponent && _pkPromptedId != id) {
        _pkPromptedId = id;
        unawaited(_showPkChallengePrompt(id, otherName));
      }
      if (_iAmHost) {
        setState(() => _pkOpponentName = otherName);
      }
      return;
    }
    if (status == 'declined') {
      if (_iAmHost && _pkOpponentName != null) {
        setState(() {
          _pkOpponentName = null;
          _pkLeft = 0;
          _pkRight = 0;
        });
        _stopPkTimer();
        showAppSnack(context, '$otherName declined the PK challenge.');
      }
      return;
    }
    if (status == 'active') {
      final endsAt = DateTime.tryParse('${b['ends_at'] ?? ''}');
      final left = endsAt == null
          ? _pkSecondsLeft
          : endsAt.difference(DateTime.now().toUtc()).inSeconds;
      setState(() {
        _pkOpponentName = otherName;
        _pkLeft = hostScore;
        _pkRight = oppScore;
        _pkSecondsLeft = left.clamp(0, 120);
      });
      if (_pkTimer == null) _startPkTimer();
      // The accepted opponent publishes in the SAME channel:
      // rejoin as broadcaster once (join() leaves + rejoins on
      // a role change).
      if (iAmOpponent && !_pkCoHost) {
        _pkCoHost = true;
        unawaited(
          AgoraService.instance.join(
            channel: AgoraService.channelFor(widget.room),
            asHost: true,
          ),
        );
      }
      return;
    }
    if (status == 'finished') {
      _stopPkTimer();
      setState(() {
        _pkLeft = hostScore;
        _pkRight = oppScore;
        _pkSecondsLeft = 0;
      });
      if (_pkFinishedId != id) {
        _pkFinishedId = id;
        final winnerId = '${b['winner'] ?? ''}';
        final String msg;
        if (winnerId.isEmpty) {
          msg = 'PK ended — it is a draw.';
        } else if (winnerId == AppState.instance.userId) {
          msg = 'PK ended — you won!';
        } else {
          msg = 'PK ended — $otherName won.';
        }
        showAppSnack(context, msg);
        Future<void>.delayed(const Duration(seconds: 4), () {
          if (!mounted) return;
          setState(() {
            _pkOpponentName = null;
            _pkLeft = 0;
            _pkRight = 0;
          });
        });
      }
    }
  }

  /// The challenged opponent accepts/declines in the room.
  Future<void> _showPkChallengePrompt(String id, String hostName) async {
    if (!mounted) return;
    final accept = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(
          'PK challenge',
          style: ts(16.5, FontWeight.w800, AppColors.textPrimary),
        ),
        content: Text(
          '$hostName challenged you to a 2-minute PK battle. Gifts decide the winner.',
          style: ts(13.5, FontWeight.w500, AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(false),
            child: Text(
              'Decline',
              style: ts(13.5, FontWeight.w700, AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(true),
            child: Text(
              'Accept PK',
              style: ts(13.5, FontWeight.w800, AppColors.primary),
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (accept == true) {
      final r = await ApiService.acceptPk(id);
      if (!mounted) return;
      if (!r.isSuccess) showAppSnack(context, r.message);
      unawaited(_refreshPk());
    } else {
      await ApiService.declinePk(id);
    }
  }

  /// Join the room's Agora channel (host = broadcaster, viewer =
  /// audience). Returns silently in demo mode — there is nothing
  /// to join. A failed join leaves the local preview in place and
  /// records the reason for the DEMO label.
  Future<void> _tryAgoraJoin() async {
    if (!AgoraService.isAvailable) return;
    final ok = await AgoraService.instance.join(
      channel: AgoraService.channelFor(widget.room),
      asHost: _iAmHost,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _agoraError = AgoraService.instance.lastError);
      if (AgoraService.instance.lastError != null) {
        showAppSnack(
          context,
          'Live streaming could not start — showing local preview. ${AgoraService.instance.lastError!}',
        );
      }
    }
  }

  /// Engine state -> screen state. A live join swaps the local
  /// preview for the RTC stream; a drop mid-room falls back to
  /// the preview instead of a frozen frame.
  void _onAgoraStatus() {
    if (!mounted) return;
    // Create the local controller as soon as the engine exists
    // (join in flight), so the host's main video is the Agora
    // stream from the start and the camera plugin never opens
    // the camera a second time alongside the RTC publish.
    if (_iAmHost && _localVideo == null) {
      final c = AgoraService.instance.buildLocalVideoController();
      if (c != null) setState(() => _localVideo = c);
    }
    final live = AgoraService.instance.isLive;
    if (live == _agoraLive) return;
    setState(() {
      _agoraLive = live;
      if (live && _iAmHost) {
        _localVideo ??= AgoraService.instance.buildLocalVideoController();
      } else if (!live) {
        _localVideo?.dispose();
        _localVideo = null;
        for (final c in _remoteVideos.values) {
          c.dispose();
        }
        _remoteVideos.clear();
      }
    });
  }

  /// Remote uids -> one video controller each (created once,
  /// disposed when the uid leaves). The first remote uid is the
  /// opponent's video during a PK, and the host's video for a
  /// viewer in a normal room.
  void _onAgoraRemoteUids() {
    if (!mounted) return;
    final engine = AgoraService.instance.engine;
    final channel = AgoraService.instance.channel;
    if (engine == null || channel == null) return;
    final live = AgoraService.instance.remoteUids.value;
    setState(() {
      final gone = _remoteVideos.keys.where((u) => !live.contains(u)).toList();
      for (final u in gone) {
        _remoteVideos.remove(u)?.dispose();
      }
      for (final uid in live) {
        _remoteVideos.putIfAbsent(
          uid,
          () =>
              AgoraService.instance.buildRemoteVideoController(uid) ??
              VideoViewController(
                rtcEngine: engine,
                canvas: VideoCanvas(uid: uid),
              ),
        );
      }
    });
  }

  void _onGuestsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _guests.removeListener(_onGuestsChanged);
    AgoraService.instance.status.removeListener(_onAgoraStatus);
    AgoraService.instance.remoteUids.removeListener(_onAgoraRemoteUids);
    _localVideo?.dispose();
    for (final c in _remoteVideos.values) {
      c.dispose();
    }
    _remoteVideos.clear();
    unawaited(AgoraService.instance.leave());
    // Host leaving without the End button (back gesture, app
    // switch teardown) still ends the room server-side so Home
    // stops showing it as live.
    if (_iAmHost && !_ended) {
      unawaited(ApiService.endRoom(widget.room.id));
    }
    _pkPollTimer?.cancel();
    _clock?.cancel();
    _comboTimer?.cancel();
    _pkTimer?.cancel();
    _goalTimer?.cancel();
    _goalCelebrationTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    _heartsBurst.dispose();
    _useFront.dispose();
    super.dispose();
  }

  // --- Multi-guest seats -------------------------------------------

  Future<void> _requestSeat(int i) async {
    final r = await ApiService.requestSeat(widget.room.id, i);
    if (!mounted) return;
    if (!r.isSuccess) {
      showAppSnack(context, r.message);
      return;
    }
    if (_guests.requestSeat(i, _me)) {
      showAppSnack(context, 'Seat requested — the host can bring you on.');
    }
  }

  Future<void> _acceptRequest(SeatRequest req) async {
    final r = await ApiService.acceptSeat(
      widget.room.id,
      req.user.id,
      req.seatIndex,
    );
    if (!mounted) return;
    if (!r.isSuccess) {
      showAppSnack(context, r.message);
      return;
    }
    _guests.accept(req);
  }

  Future<void> _declineRequest(SeatRequest req) async {
    await ApiService.declineSeat(widget.room.id, req.user.id, req.seatIndex);
    if (!mounted) return;
    _guests.decline(req);
  }

  void _tapSeat(int i) {
    // Batch 8 (H-16): seats are closed during a PK — no one can
    // be picked on call while the PK is live.
    if (_pkActive) {
      showAppSnack(
        context,
        'Seats are closed during a PK — no one can be picked on call while the PK is live.',
      );
      return;
    }
    final seat = _guests.seatAt(i);
    if (!seat.isEmpty) {
      if (_iAmHost) {
        _guests.clearSeat(i);
        showAppSnack(context, 'Guest removed from the seat.');
      } else if (_guests.mySeat == i) {
        _guests.clearSeat(i);
        showAppSnack(context, 'You left the seat.');
      }
      return;
    }
    if (_guests.myRequestedSeat == i) {
      _guests.cancelMyRequest();
      showAppSnack(context, 'Request cancelled.');
      return;
    }
    if (_iAmHost) {
      showAppSnack(
        context,
        'Guest invitations will be available when the service is connected.',
      );
      return;
    }
    _requestSeat(i);
  }

  String get _elapsedLabel {
    final m = (_elapsed ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsed % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// People actually in this room right now (host + seated
  /// guests + me, watching). Batch 8 (H-14): the Viewers button
  /// shows this live count, and the sheet lists the same people
  /// in real time — not a static empty state.
  int get _occupantCount {
    var n = 1; // the host
    n += _guests.seats.where((s) => s.guest != null).length;
    if (!_iAmHost && _guests.mySeat == null) n += 1; // me, watching
    return n;
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients)
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: AppMotion.med,
          curve: AppMotion.enter,
        );
    });
  }

  void _sendChat() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    // Dismiss the keyboard but keep the composer usable — the
    // input keeps focus so the next message is one tap away.
    setState(() {
      _chat.add(
        ChatMsg(
          user: AppState.instance.userName,
          text: text,
          seed: AppState.instance.userSeed,
          level: AppState.instance.userLevel,
        ),
      );
    });
    _scrollDown();
  }

  void _like() {
    HapticFeedback.lightImpact();
    setState(() => _likes++);
    _heartsBurst.value++;
  }

  // --- Chat message actions: pin / edit / delete (#16, #17) ------

  void _showMessageActions(int index) {
    final m = _chat[index];
    final mine = m.user == AppState.instance.userName;
    final canDelete = mine || _iAmHost;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              _sheetRow(
                Icons.push_pin_outlined,
                _pinnedMsg == m ? 'Unpin message' : 'Pin message',
                () {
                  Navigator.of(sctx).pop();
                  setState(() => _pinnedMsg = _pinnedMsg == m ? null : m);
                },
              ),
              if (mine && !m.isGift)
                _sheetRow(Icons.edit_outlined, 'Edit message', () {
                  Navigator.of(sctx).pop();
                  _editMessage(index);
                }),
              if (canDelete)
                _sheetRow(Icons.delete_outline_rounded, 'Delete message', () {
                  Navigator.of(sctx).pop();
                  _deleteMessage(index);
                }),
            ],
          ),
        ),
      ),
    );
  }

  void _editMessage(int index) {
    final m = _chat[index];
    final controller = TextEditingController(text: m.text);
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(
          'Edit message',
          style: ts(16.5, FontWeight.w800, AppColors.textPrimary),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Edit your message…'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(),
            child: Text(
              'Cancel',
              style: ts(13.5, FontWeight.w700, AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              final updated = ChatMsg(
                user: m.user,
                text: text,
                seed: m.seed,
                level: m.level,
              );
              setState(() {
                _chat[index] = updated;
                if (_pinnedMsg == m) _pinnedMsg = updated;
              });
              Navigator.of(dctx).pop();
            },
            child: Text(
              'Save',
              style: ts(13.5, FontWeight.w800, AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  void _deleteMessage(int index) {
    final m = _chat[index];
    setState(() {
      _chat.removeAt(index);
      if (_pinnedMsg == m) _pinnedMsg = null;
    });
  }

  Future<void> _sendGift(GiftItem gift, int qty) async {
    // Video issue #18: a host cannot send gifts to themselves.
    if (_iAmHost) {
      showAppSnack(context, 'Hosts can\'t send gifts to themselves.');
      return;
    }
    final r = await ApiService.sendGift(
      roomId: widget.room.id,
      giftId: gift.id,
      qty: qty,
    );
    if (!mounted) return;
    if (r.isUnavailable) {
      await showServiceUnavailableSheet(
        context,
        title: 'Gifting is not live yet',
        message: 'Gifts will be available as soon as the service is connected. No coins were spent.',
        summaryLabel: '${gift.name} × $qty',
        summaryValue: '${gift.coins * qty} coins',
      );
      return;
    }
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    // Server confirmed — now the celebration is real.
    AppState.instance.recordGiftSent(qty);
    NotificationService.instance.add(
      title: 'Gift sent',
      body: 'You sent ${gift.name} × $qty to ${_host.name}.',
      icon: Icons.card_giftcard,
      color: AppColors.goldText,
    );
    if (!mounted) return;
    setState(() {
      _chat.add(
        ChatMsg(
          user: AppState.instance.userName,
          text: '${gift.name} × $qty',
          seed: AppState.instance.userSeed,
          giftName: gift.name,
        ),
      );
      _animGift = gift;
      _animSender = AppState.instance.userName;
      if (_comboGift?.id == gift.id) {
        _comboCount += qty;
      } else {
        _comboGift = gift;
        _comboCount = qty;
      }
    });
    _comboTimer?.cancel();
    _comboTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _comboCount = 0);
    });
    _scrollDown();
  }

  void _openGiftSheet() {
    GiftSheet.show(
      context,
      onSend: _sendGift,
      onRecharge: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const WalletScreen())),
    );
  }

  // --- Live goal bar ---------------------------------------------

  /// Poll GET /live/goal and show exactly what the server
  /// returns. A failed read leaves the last known goal in place
  /// (no flicker); a null goal hides the bar.
  Future<void> _refreshGoal() async {
    final r = await ApiService.getLiveGoal(widget.room.id);
    if (!mounted) return;
    if (!r.isSuccess) return;
    final next = r.data;
    if (next == null) {
      if (_goal != null) setState(() => _goal = null);
      return;
    }
    final celebrate = LiveGoal.newlyCompleted(_goal, next);
    setState(() => _goal = next);
    if (celebrate) _celebrateGoal();
  }

  /// Goal-complete celebration: a banner over the video for a
  /// few seconds (host + viewers both see it). The host can
  /// then set a new goal from the bar itself.
  void _celebrateGoal() {
    _goalCelebrationTimer?.cancel();
    setState(() => _showGoalCelebration = true);
    _goalCelebrationTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _showGoalCelebration = false);
    });
  }

  Widget _goalBar() {
    final goal = _goal;
    if (goal == null || !goal.showBar) return const SizedBox.shrink();
    return LiveGoalBar(
      goal: goal,
      isHost: _iAmHost,
      onSetNewGoal: _iAmHost ? _showSetGoalDialog : null,
      onCancelGoal: _iAmHost ? _cancelGoal : null,
    );
  }

  Future<void> _cancelGoal() async {
    final r = await ApiService.cancelLiveGoal(widget.room.id);
    if (!mounted) return;
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    await _refreshGoal();
  }

  /// Host sets a new goal after the previous one completed.
  /// Presets are admin-managed; a custom value is clamped to
  /// the admin max — never sent raw.
  Future<void> _showSetGoalDialog() async {
    int? picked;
    final custom = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setDState) => AlertDialog(
          title: Text(
            'Set a new goal',
            style: ts(16.5, FontWeight.w800, AppColors.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'How many diamonds should the room aim for?',
                style: ts(13.5, FontWeight.w500, AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppConfig.liveGoalDefaultTargets.map((n) {
                  final sel = picked == n;
                  return Pressable(
                    onTap: () => setDState(() {
                      picked = n;
                      custom.clear();
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: sel
                            ? AppColors.primarySoft
                            : AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: sel ? AppColors.primary : Colors.transparent,
                          width: 1.4,
                        ),
                      ),
                      child: Text(
                        '$n',
                        style: ts(
                          12.5,
                          FontWeight.w800,
                          sel ? AppColors.primaryText : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: custom,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Custom goal (diamonds)',
                  hintText: 'Max ${AppConfig.liveGoalMaxDiamonds}',
                  prefixIcon: const Icon(Icons.diamond_rounded, size: 20),
                ),
                onChanged: (v) {
                  final n = int.tryParse(v.trim());
                  setDState(
                    () => picked = n == null
                        ? null
                        : n.clamp(1, AppConfig.liveGoalMaxDiamonds),
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dctx).pop(false),
              child: Text(
                'Cancel',
                style: ts(13.5, FontWeight.w700, AppColors.textSecondary),
              ),
            ),
            TextButton(
              onPressed: picked == null
                  ? null
                  : () => Navigator.of(dctx).pop(true),
              child: Text(
                'Set goal',
                style: ts(13.5, FontWeight.w800, AppColors.primaryText),
              ),
            ),
          ],
        ),
      ),
    );
    custom.dispose();
    if (ok != true || picked == null || !mounted) return;
    final r = await ApiService.setLiveGoal(
      roomId: widget.room.id,
      targetDiamonds: picked!,
    );
    if (!mounted) return;
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    await _refreshGoal();
  }

  /// Goal-complete celebration banner over the video (host +
  /// viewers). Tapping it dismisses it early.
  Widget _goalCelebrationBanner() {
    final goal = _goal;
    return Positioned(
      left: 16,
      right: 16,
      top: 120,
      child: Pressable(
        onTap: () {
          _goalCelebrationTimer?.cancel();
          setState(() => _showGoalCelebration = false);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: AppColors.liveGradient,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(
                Icons.celebration_rounded,
                size: 26,
                color: Colors.white,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Goal complete!',
                      style: ts(15, FontWeight.w900, Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      goal == null
                          ? 'The room smashed the goal!'
                          : 'The room smashed the ${goal.targetDiamonds}-diamond goal!',
                      style: ts(
                        12,
                        FontWeight.w600,
                        Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _endLive() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(
          'End this live?',
          style: ts(16.5, FontWeight.w800, AppColors.textPrimary),
        ),
        content: Text(
          'Your audience will see that the show has ended.',
          style: ts(13.5, FontWeight.w500, AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(false),
            child: Text(
              'Keep going',
              style: ts(13.5, FontWeight.w700, AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(true),
            child: Text(
              'End live',
              style: ts(13.5, FontWeight.w800, AppColors.rose),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    _ended = true;
    // The HOST ends the room on the server (POST /rooms/:id/end)
    // — leaveRoom only decrements viewers and left the room
    // 'live' on Home forever.
    await ApiService.endRoom(widget.room.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.primaryGradient,
              ),
              child: const Icon(Icons.check, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 11),
            Text(
              'Live ended',
              style: ts(17, FontWeight.w900, AppColors.textPrimary),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _summaryRow(Icons.schedule_rounded, 'Duration', _elapsedLabel),
            _summaryRow(Icons.visibility_outlined, 'Peak viewers', '$_viewers'),
            _summaryRow(
              Icons.favorite_border_rounded,
              'Total likes',
              '$_likes',
            ),
            const SizedBox(height: 6),
            Text(
              'Earnings from gifts are calculated by the server and appear in your wallet history.',
              style: ts(
                11.5,
                FontWeight.w500,
                AppColors.textMuted,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dctx).pop();
              Navigator.of(context).pop();
            },
            child: Text(
              'Done',
              style: ts(14, FontWeight.w800, AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Text(
            label,
            style: ts(13.5, FontWeight.w600, AppColors.textSecondary),
          ),
          const Spacer(),
          Text(value, style: ts(14, FontWeight.w900, AppColors.textPrimary)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bgDeep,
      body: Stack(
        children: [
          // Background: tapping anywhere on it sends a heart
          // (video issue #14 — TikTok style; buttons, chat and
          // the composer sit above and keep their own taps).
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _like,
              // Batch 7 (F-01): PK shows both hosts. Batch 8
              // (H-16): side by side, not top-bottom.
              // Batch 13: the RTC stream replaces the on-device
              // preview when live — the camera is never opened
              // twice (see [_mainVideo]).
              child: _pkActive ? _pkSplitView() : _mainVideo(),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.42),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.55),
                    ],
                    stops: const [0, 0.22, 0.62, 1],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _topBar(state),
                // Batch 13 — honest preview label: the host's camera
                // is local-only until the Agora engine is live.
                // Outside a PK only (the Batch 10 PK layout is
                // pixel-fixed and the bar already shows LIVE).
                if (_iAmHost && !_agoraLive && !_pkActive) _demoPreviewPill(),
                if (widget.room.isPk || _pkOpponentName != null) _pkBar(),
                // Live goal bar (host + viewers): server totals
                // only, polled every 10 s (see _refreshGoal).
                if (_goal != null && _goal!.showBar) _goalBar(),
                // Batch 10 (design picture): green LIVE pill at
                // the top-left of the video, just under the score
                // bar, during a PK.
                if (_pkActive)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          gradient: AppColors.liveGradient,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'LIVE',
                              style: ts(11, FontWeight.w900, Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (!_iAmHost) _fansClubPill(),
                if (_iAmHost && _guests.pendingRequests.isNotEmpty)
                  SeatRequestBanner(
                    request: _guests.pendingRequests.first,
                    onAccept: () =>
                        _acceptRequest(_guests.pendingRequests.first),
                    onDecline: () =>
                        _declineRequest(_guests.pendingRequests.first),
                  ),
                if (_pinnedMsg != null) _pinnedPill(),
                // Batch 15: the chat area flexes instead of holding
                // a fixed height — on a short screen (360x640 PK:
                // header + 96px score bar + LIVE pill + fans pill
                // + 300px chat + gift bar + composer) the fixed
                // heights summed past the viewport and the whole
                // body Column overflowed 29px at the bottom. The
                // chat now takes whatever space is left (its
                // content stays bottom-anchored inside, see
                // _chatArea) and the composer stays pinned to the
                // bottom edge; the old Spacer is gone because the
                // Expanded already absorbs the free space.
                Expanded(child: _chatArea()),
                if (!_iAmHost && _pkActive) _pkGiftBar(),
                _composer(),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(child: HeartsOverlay(burst: _heartsBurst)),
          ),
          if (_comboCount > 1) _comboOverlay(),
          if (_showGoalCelebration) _goalCelebrationBanner(),
          // Multi-guest side rail (video issue #13): seats live on
          // the right edge now, with the live like count. Batch 8
          // (H-16): the rail HIDES during a PK — no one can be
          // picked on call while the PK is live.
          if (!_pkActive) _guestRail(),
          // Batch 6 (V1-F5): host controls on the LEFT edge —
          // camera flip + mic mute.
          if (_iAmHost) _hostControlRail(),
          if (_animGift != null)
            Positioned.fill(
              child: GiftAnimationOverlay(
                gift: _animGift!,
                senderName: _animSender ?? 'You',
                hostName: _host.name,
                onDone: () => setState(() => _animGift = null),
              ),
            ),
        ],
      ),
    );
  }

  /// Fans Club pill (Batch 6, V1-F7 — TikTok-style): guests join
  /// the host's Fans Club for 10 coins.
  Widget _fansClubPill() {
    final state = AppState.instance;
    final joined = state.isFansClubMember(_host.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Pressable(
          onTap: () {
            if (joined) {
              showAppSnack(
                context,
                'You are a Fans Club member of ${_host.name}.',
              );
              return;
            }
            final ok = state.joinFansClub(_host.id);
            if (!mounted) return;
            if (ok) {
              NotificationService.instance.add(
                title: 'Fans Club joined',
                body: 'You joined ${_host.name}\'s Fans Club for 10 coins.',
                icon: Icons.emoji_events_outlined,
                color: AppColors.goldText,
              );
              setState(() {});
              showAppSnack(context, 'Welcome to ${_host.name}\'s Fans Club!');
            } else {
              showAppSnack(
                context,
                'Fans Club joining is not connected to a verified server service yet. No coins were deducted.',
              );
            }
          },
          child: GlassPill(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  joined ? Icons.verified_rounded : Icons.emoji_events_outlined,
                  size: 15,
                  color: AppColors.goldSoft,
                ),
                const SizedBox(width: 6),
                // Batch 15: the label used to size to its natural
                // width and overflowed 15px on a 360px screen —
                // it now flexes and ellipsizes inside the pill.
                Flexible(
                  child: Text(
                    joined ? 'Fans Club member' : 'Join Fans Club • 10 coins',
                    style: ts(12, FontWeight.w800, Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The room's main video (Batch 13). When the Agora engine is
  /// live the RTC stream replaces the on-device preview — the
  /// camera is never opened twice. Otherwise the honest local
  /// preview stays (host) / the host's cover stays (viewer).
  Widget _mainVideo() {
    if (_iAmHost) {
      if (_cameraOff) return _cameraOffView();
      // When Agora is available the RTC stream owns the camera:
      // never open the camera plugin preview alongside it (two
      // owners = the publish silently gets no frames and the
      // other side sees nothing). The plugin preview is only
      // for true no-backend preview mode.
      final Widget child;
      if (AgoraService.isAvailable) {
        child = _localVideo != null
            ? AgoraVideoView(controller: _localVideo!)
            : AnimatedCover(
                seed: widget.room.seed,
                watermark: _host.initials,
              );
      } else {
        child = LocalCameraView(
          useFront: _useFront,
          fallback: AnimatedCover(
            seed: widget.room.seed,
            watermark: _host.initials,
          ),
        );
      }
      return CameraEffects.apply(
        effect: CameraEffects.all[_effectIndex],
        intensity: _effectIntensity,
        child: child,
      );
    }
    // Viewer: the host's RTC stream when live, else the cover —
    // never a fake video. During a PK the host is matched by
    // uid base (user_id * 1000 + slot), not join order.
    if (_agoraLive && _remoteVideos.isNotEmpty) {
      VideoViewController? hostVideo;
      if (_pkHostUidBase != null) {
        for (final e in _remoteVideos.entries) {
          if (e.key ~/ 1000 == _pkHostUidBase) {
            hostVideo = e.value;
            break;
          }
        }
      }
      return AgoraVideoView(
        controller: hostVideo ?? _remoteVideos.values.first,
      );
    }
    return AnimatedCover(seed: widget.room.seed, watermark: _host.initials);
  }

  /// Batch 13 — honest label: the host's camera is local-only
  /// until the Agora engine is live (demo mode, or the join
  /// failed — the reason is in [_agoraError]).
  Widget _demoPreviewPill() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GlassPill(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            _agoraError == null
                ? 'Preview — local camera only'
                : 'Live streaming unavailable',
            style: ts(11, FontWeight.w800, Colors.white),
          ),
        ),
      ),
    );
  }

  /// The PK opponent's video (Batch 13). In a live PK the
  /// opponent is a broadcaster in the SAME channel, so their
  /// video arrives as a remote uid: for the host that is the only
  /// remote uid; for a viewer the host joined first and the
  /// opponent second, so the opponent is the last remote uid.
  /// Anything else (not live yet, opponent not joined) keeps the
  /// labelled placeholder — never a fake video.
  Widget? _pkOpponentVideo() {
    // The accepted opponent IS the right panel: show their own
    // local stream there (the left panel already shows the host
    // via _mainVideo).
    if (_pkCoHost) {
      final local = _localVideo ??= AgoraService.instance
          .buildLocalVideoController();
      if (local == null) return null;
      return AgoraVideoView(controller: local);
    }
    if (!_agoraLive || _remoteVideos.isEmpty) return null;
    // RTC uids are user_id * 1000 + slot: match the other side
    // by its uid base from the battle. The old join-order guess
    // is only a fallback before the first battle poll lands.
    final otherBase = _pkCoHost ? _pkHostUidBase : _pkOpponentUidBase;
    int? opponentUid;
    if (otherBase != null) {
      for (final uid in _remoteVideos.keys) {
        if (uid ~/ 1000 == otherBase) {
          opponentUid = uid;
          break;
        }
      }
    }
    opponentUid ??= _iAmHost
        ? _remoteVideos.keys.first
        : (_remoteVideos.length > 1 ? _remoteVideos.keys.last : null);
    if (opponentUid == null) return null;
    final controller = _remoteVideos[opponentUid];
    if (controller == null) return null;
    return AgoraVideoView(controller: controller);
  }

  /// What the room shows when the host turns the camera off
  /// (Batch 8, H-09): the host's DP, big and centred, with a
  /// "Camera off" pill — never a black video box.
  Widget _cameraOffView() {
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedCover(seed: widget.room.seed, watermark: _host.initials),
        Container(color: Colors.black.withValues(alpha: 0.45)),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const UserAvatar(size: 84),
              const SizedBox(height: 10),
              Text(
                _host.name,
                style: ts(16, FontWeight.w900, Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              GlassPill(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: Text(
                  'Camera off',
                  style: ts(11.5, FontWeight.w800, Colors.white),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// "Mic muted" indicator (Batch 6, V1-F5). Demo: the preview
  /// is local-only, so this mutes the host's mic indicator — the
  /// real mute rides with the Agora stream once connected.
  ///
  /// Batch 8 (H-10): the big pill is gone — the muted state now
  /// shows as a small crossed-mic badge on the host's DP in the
  /// top bar (see [_topBar]).
  Widget _mutedBadge() {
    return Container(
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        color: AppColors.rose,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: const Icon(Icons.mic_off_rounded, size: 9, color: Colors.white),
    );
  }

  /// True while a PK is live (score bar on screen).
  bool get _pkActive => widget.room.isPk || _pkOpponentName != null;

  /// Host control rail (Batch 6, V1-F5): camera flip + mic mute.
  /// Batch 7 (P0-4): the rail sits BELOW the PK bar while a PK
  /// is active — at top 132 it covered the host's name box.
  /// Batch 13 — the rail drives the RTC stream when live (the
  /// local camera preview is not mounted then), otherwise the
  /// local preview controls. The mute badge + camera-off view
  /// always follow the local flags.
  Future<void> _flipCamera() async {
    if (_agoraLive) {
      final ok = await AgoraService.instance.switchCamera();
      if (!mounted) return;
      if (!ok) {
        showAppSnack(context, 'Could not switch camera.');
        return;
      }
      // The RTC engine owns the lens now — keep the local flag in
      // sync so a later fallback shows the same lens.
      _useFront.value = !_useFront.value;
      showAppSnack(context, _useFront.value ? 'Front camera' : 'Back camera');
      return;
    }
    _useFront.value = !_useFront.value;
    showAppSnack(context, _useFront.value ? 'Front camera' : 'Back camera');
  }

  Future<void> _toggleMic() async {
    final muted = !_micMuted;
    setState(() => _micMuted = muted);
    if (_agoraLive) {
      await AgoraService.instance.setMicrophoneMuted(muted);
    }
  }

  Future<void> _toggleCameraOff() async {
    final off = !_cameraOff;
    setState(() => _cameraOff = off);
    if (_agoraLive) {
      await AgoraService.instance.setVideoEnabled(!off);
    }
  }

  Widget _hostControlRail() {
    return Positioned(
      left: 12,
      top: _pkActive ? 216 : 132,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _roundBtn(
            Icons.flip_camera_ios_rounded,
            () => unawaited(_flipCamera()),
          ),
          const SizedBox(height: 10),
          _roundBtn(
            _micMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            () => unawaited(_toggleMic()),
          ),
          const SizedBox(height: 10),
          // Batch 8 (H-09): camera on/off — when off the room
          // shows the host's DP instead of video.
          _roundBtn(
            _cameraOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
            () => unawaited(_toggleCameraOff()),
          ),
        ],
      ),
    );
  }

  /// Edit the pinned welcome message (Batch 6, V1-F6).
  void _editPinnedMessage() {
    final msg = _pinnedMsg;
    if (msg == null) return;
    final controller = TextEditingController(text: msg.text);
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(
          'Edit pinned message',
          style: ts(16.5, FontWeight.w800, AppColors.textPrimary),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Pinned welcome message…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(),
            child: Text(
              'Cancel',
              style: ts(13.5, FontWeight.w700, AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              final updated = ChatMsg(
                user: msg.user,
                text: text,
                seed: msg.seed,
                level: msg.level,
              );
              setState(() {
                final idx = _chat.indexWhere((m) => identical(m, msg));
                if (idx >= 0) _chat[idx] = updated;
                _pinnedMsg = updated;
              });
              Navigator.of(dctx).pop();
            },
            child: Text(
              'Save',
              style: ts(13.5, FontWeight.w800, AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  /// Send a PK challenge (Batch 6, V1-F5): pick another host to
  /// battle. The opponents are the hosts who are LIVE right now
  /// (GET /rooms/live) — a real challenge goes through
  /// POST /pk/challenge.
  Future<void> _showPkSheet() async {
    var opponents = <Host>[];
    var emptyLive = !ApiConfig.isConfigured;
    if (ApiConfig.isConfigured) {
      // 'Popular' = every live room, viewers desc. An empty
      // category would hit the backend's exact-match branch
      // (rooms.category = '') and always come back empty.
      final r = await ApiService.getLiveRooms('Popular');
      if (!mounted) return;
      if (!r.isSuccess) {
        showAppSnack(context, r.message);
        return;
      }
      // Only real, other hosts can be challenged — never myself
      // and never this room's own host.
      final seen = <String>{};
      final live = <Host>[];
      for (final room in r.data ?? const <LiveRoom>[]) {
        final h = room.host;
        if (h.id.isEmpty) continue;
        if (h.id == AppState.instance.userId) continue;
        if (h.id == widget.room.host.id) continue;
        if (!seen.add(h.id)) continue;
        live.add(h);
      }
      opponents = live;
      emptyLive = live.isEmpty;
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Send a PK challenge',
                style: ts(16, FontWeight.w900, AppColors.textPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                'Live hosts — a real PK challenge goes through the server.',
                style: ts(
                  12.5,
                  FontWeight.w500,
                  AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              if (emptyLive)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'No hosts live right now — try again later.',
                    style: ts(13.5, FontWeight.w600, AppColors.textSecondary),
                  ),
                )
              else
                for (final h in opponents)
                  _sheetRow(Icons.person_outline_rounded, h.name, () {
                    unawaited(_challengePk(h, sctx));
                  }),
            ],
          ),
        ),
      ),
    );
  }

  /// Batch 12 — PK challenge with admin-block check. Host ya
  /// opponent block ho to PK shuru hi na ho (snack ke saath).
  /// Mid-PK block ki asal waqt par enforcement ko Agora RTC +
  /// server push chahiye — ye check PK shuru hone se pehle hota
  /// hai.
  Future<void> _challengePk(Host h, BuildContext sctx) async {
    final blocked = await ApiService.checkPkBlocked(
      roomId: widget.room.id,
      opponentId: h.id,
    );
    if (!mounted) return;
    Navigator.of(sctx).pop();
    if (blocked.isSuccess && blocked.data == true) {
      showAppSnack(
        context,
        'PK nahi ho sakta — ${h.name} ko admin ne block kar diya hai.',
      );
      return;
    }
    if (blocked.isError) {
      showAppSnack(context, blocked.message);
      return;
    }
    // A real opponent gets a real server challenge
    // (POST /pk/challenge). The battle runs in THIS room's
    // channel: when the opponent accepts on their side they join
    // the same channel as a broadcaster and their video arrives
    // as a remote uid (see [_pkOpponentVideo]).
    const isRealOpponent = true;
    if (!ApiConfig.isConfigured) {
      showAppSnack(context, 'Live streaming is not connected yet.');
      return;
    }
    if (isRealOpponent) {
      final challenge = await ApiService.challengePk(
        roomId: widget.room.id,
        opponentId: h.id,
      );
      if (!mounted) return;
      if (!challenge.isSuccess) {
        showAppSnack(context, challenge.message);
        return;
      }
    }
    setState(() {
      _pkOpponentName = h.name;
      _pkLeft = 0;
      _pkRight = 0;
    });
    // The countdown starts when the server says 'active'
    // (opponent accepted) — the poll drives it from ends_at.
    unawaited(_refreshPk());
    showAppSnack(
      context,
      'PK challenge sent to ${h.name}.',
    );
  }

  Widget _topBar(AppState state) {
    // Batch 10 (FINAL PK design — Boss's picture): during a PK
    // the header is the brand header — green M mark with crown +
    // "MIZO LIVE" + watching count on the left, green-outline
    // Viewers / Fans / End pills on the right. Outside a PK the
    // old header below is unchanged.
    if (_pkActive) return _pkHeader();

    final following = state.isFollowingHost(_host.id);

    Widget hostPill() => GlassPill(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Batch 8 (H-10): mic-mute shows as a small badge
          // on the host's DP — no big "Mic muted" pill.
          Stack(
            clipBehavior: Clip.none,
            children: [
              if (_iAmHost)
                const UserAvatar(size: 30)
              else
                AvatarCircle(host: _host, size: 30),
              if (_iAmHost && _micMuted)
                Positioned(right: -3, bottom: -3, child: _mutedBadge()),
            ],
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 92),
                    child: Text(
                      _host.name,
                      style: ts(12.5, FontWeight.w800, Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_host.verified) ...[
                    const SizedBox(width: 4),
                    const VerifiedTick(size: 13),
                  ],
                ],
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 92),
                child: Text(
                  '${AppData.formatCount(_viewers)} watching',
                  style: ts(10.5, FontWeight.w600, AppColors.onMediaMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    Widget followBtn() => Pressable(
      onTap: () {
        state.toggleFollow(_host.id);
        ApiService.toggleFollow(_host.id, state.isFollowingHost(_host.id));
        if (state.isFollowingHost(_host.id)) {
          NotificationService.instance.add(
            title: 'Following ${_host.name}',
            body: 'You will be notified when ${_host.name} goes live.',
            icon: Icons.person_add_alt_1,
            color: AppColors.primary,
          );
        }
      },
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          gradient: following ? null : AppColors.liveGradient,
          color: following ? Colors.black.withValues(alpha: 0.38) : null,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          following ? 'Following' : 'Follow',
          style: ts(12, FontWeight.w800, Colors.white),
        ),
      ),
    );

    Widget livePill(bool withTimer) => GlassPill(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LiveBadge(fontSize: 9),
          if (withTimer) ...[
            const SizedBox(width: 6),
            Text(_elapsedLabel, style: ts(11, FontWeight.w800, Colors.white)),
          ],
        ],
      ),
    );

    Widget viewersBtn() => Pressable(
      onTap: _showViewersSheet,
      child: GlassPill(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.visibility_outlined,
              size: 14,
              color: Colors.white,
            ),
            const SizedBox(width: 5),
            Text(
              AppData.formatCount(_occupantCount),
              style: ts(11.5, FontWeight.w800, Colors.white),
            ),
          ],
        ),
      ),
    );

    // Batch 9 (FINAL PK design): plain fans list — the
    // top-gifters leaderboard is gone (Boss, 2026-11-24).
    Widget fansBtn() => Pressable(
      onTap: _showFansSheet,
      child: GlassPill(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 14,
              color: AppColors.goldText,
            ),
            const SizedBox(width: 5),
            Text('Fans', style: ts(11.5, FontWeight.w800, Colors.white)),
          ],
        ),
      ),
    );

    Widget endOrClose() => _iAmHost
        ? Pressable(
            onTap: _endLive,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.rose,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text('End', style: ts(12, FontWeight.w900, Colors.white)),
            ),
          )
        : Pressable(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.38),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 19,
                color: Colors.white,
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 430) {
            // Wide: everything on one row.
            return Row(
              children: [
                hostPill(),
                const SizedBox(width: 8),
                if (!_iAmHost) followBtn(),
                const Spacer(),
                livePill(true),
                const SizedBox(width: 8),
                viewersBtn(),
                const SizedBox(width: 8),
                fansBtn(),
                const SizedBox(width: 8),
                endOrClose(),
              ],
            );
          }
          // Compact: identity + close on row one; follow + fans
          // + LIVE pill on row two (stacked media header,
          // TikTok-style). Batch 15: the Fans pill used to sit on
          // row one, and host pill + viewers + fans + End summed
          // past 336px on a 360px screen (45px overflow in host
          // mode, 17px as a viewer) — row one now holds only the
          // identity, the viewers count and the close/end button.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  hostPill(),
                  const Spacer(),
                  viewersBtn(),
                  const SizedBox(width: 8),
                  endOrClose(),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (!_iAmHost) ...[followBtn(), const SizedBox(width: 8)],
                  fansBtn(),
                  const SizedBox(width: 8),
                  livePill(constraints.maxWidth >= 380),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  /// Batch 10 — PK header from Boss's final design picture:
  /// left = crown + green "M" mark, "MIZO LIVE", eye + watching
  /// count; right = green-outline pills — Viewers (gold trophy),
  /// Fans (eye), End (red square, host) / close (viewer).
  Widget _pkHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final brand = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _brandMark(),
              const SizedBox(width: 7),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'MIZO',
                        style: ts(15, FontWeight.w900, Colors.white),
                      ),
                      Text(
                        ' LIVE',
                        style: ts(15, FontWeight.w900, AppColors.pakGreen),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.visibility_outlined,
                        size: 12,
                        color: AppColors.onMediaMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${AppData.formatCount(_viewers)} Watching',
                        style: ts(
                          10.5,
                          FontWeight.w600,
                          AppColors.onMediaMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
          final viewersPill = _pkHeaderPill(
            icon: Icons.emoji_events_outlined,
            iconColor: AppColors.goldSoft,
            label: 'Viewers',
            onTap: _showViewersSheet,
          );
          final fansPill = _pkHeaderPill(
            icon: Icons.visibility_outlined,
            iconColor: Colors.white,
            label: 'Fans',
            onTap: _showFansSheet,
          );
          final endPill = _iAmHost
              ? _pkHeaderPill(
                  icon: Icons.stop_rounded,
                  iconColor: AppColors.rose,
                  label: 'End',
                  onTap: _endLive,
                )
              : _pkHeaderPill(
                  icon: Icons.close_rounded,
                  iconColor: Colors.white,
                  label: '',
                  onTap: () => Navigator.of(context).pop(),
                );
          // Batch 15: the picture layout (brand + 3 pills on one
          // row) is ~426px wide and overflowed 90/60/20px on
          // 360/390/430px screens — below 430px of width the
          // pills wrap to a second row instead of clipping.
          if (constraints.maxWidth >= 430) {
            return Row(
              children: [
                brand,
                const Spacer(),
                viewersPill,
                const SizedBox(width: 5),
                fansPill,
                const SizedBox(width: 5),
                endPill,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [brand, const Spacer(), endPill]),
              const SizedBox(height: 8),
              Row(children: [viewersPill, const SizedBox(width: 5), fansPill]),
            ],
          );
        },
      ),
    );
  }

  /// Green-outline pill button in the PK header (picture style).
  Widget _pkHeaderPill({
    required IconData icon,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: label.isEmpty ? 8 : 9,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.pakGreen, width: 1.4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: iconColor),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 4),
              Text(label, style: ts(11.5, FontWeight.w800, Colors.white)),
            ],
          ],
        ),
      ),
    );
  }

  /// Brand mark from the design picture: gold crown over a bold
  /// green "M". (The bundled `assets/logo.png` is a white app
  /// icon — it would render as a white square here, not the
  /// picture's bare green M mark — so the mark is drawn.)
  Widget _brandMark() {
    return SizedBox(
      width: 30,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _CrownIcon(size: 13),
          Text('M', style: ts(23, FontWeight.w900, AppColors.pakGreen)),
        ],
      ),
    );
  }

  /// Starts (or restarts) the 2-minute PK countdown. At zero the
  /// demo PK ends; a PK room starts the next round.
  void _startPkTimer() {
    _pkTimer?.cancel();
    _pkSecondsLeft = 120;
    _pkTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_pkSecondsLeft <= 1) {
        t.cancel();
        _pkTimer = null;
        // Round over: the host asks the server to finish (the
        // server also auto-finishes on read); the next poll
        // brings the winner. No local winner guessing.
        if (_iAmHost && _pkBattleId != null) {
          unawaited(ApiService.finishPk(_pkBattleId!));
        }
        unawaited(_refreshPk());
        return;
      }
      setState(() => _pkSecondsLeft--);
    });
  }

  void _stopPkTimer() {
    _pkTimer?.cancel();
    _pkTimer = null;
  }

  String get _pkClockLabel {
    final m = _pkSecondsLeft ~/ 60;
    final sec = _pkSecondsLeft % 60;
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  /// PK split screen (Batch 7, F-01 — Hamza video): BOTH hosts
  /// side by side, like the reference app's PK room — the
  /// opponent's panel on top, your video below, with the
  /// countdown. The opponent's video is a labelled panel until
  /// Agora connects (no fake video is shown).
  ///
  /// Batch 8 (H-16 — Hamza video #6, P0-3): TikTok-style
  /// LEFT-RIGHT split — host on the left, opponent on the right
  /// — with a VS badge in the middle. The old top-bottom split
  /// was wrong; the guest seats are hidden during a PK (see
  /// [build] and [_tapSeat]).
  Widget _pkSplitView() {
    final opponent = _pkOpponentName ?? 'Opponent';
    return Stack(
      fit: StackFit.expand,
      children: [
        Row(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Batch 13: same video as the normal room —
                  // RTC stream when live, local preview otherwise.
                  _mainVideo(),
                  // Batch 9 (visual check, web test): the
                  // "You • X pts" corner pill used to sit at the
                  // very bottom of the panel, half-hidden behind
                  // the composer — the score already shows in the
                  // PK BATTLE score row above, so no pill here.
                ],
              ),
            ),
            Expanded(
              // Batch 13: the opponent's RTC video when live
              // (same channel, second broadcaster); otherwise the
              // labelled placeholder — never a fake video.
              child:
                  _pkOpponentVideo() ??
                  Container(
                    decoration: const BoxDecoration(
                      // Batch 10 (design picture): dark green panel,
                      // not maroon/navy.
                      gradient: LinearGradient(
                        colors: [Color(0xFF0C2E26), Color(0xFF071814)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Batch 10 (design picture): the opponent side
                        // is a plain dark-green panel — no seed cover
                        // art (its orange/brown gradient read wrong
                        // against the picture). The placeholder avatar
                        // + name + "connects with Agora" text stay on
                        // top; no fake video is shown. The content is
                        // centred on the VISIBLE video strip (above
                        // the pinned pill), not on the whole screen —
                        // centred at 50% it collided with the pill.
                        Align(
                          alignment: const Alignment(0, -0.3),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: AppColors.giftGradient,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  opponent.isNotEmpty
                                      ? opponent.characters.first.toUpperCase()
                                      : 'P',
                                  style: ts(26, FontWeight.w900, Colors.white),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  opponent,
                                  style: ts(15, FontWeight.w900, Colors.white),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  'Opponent video connects with Agora',
                                  style: ts(
                                    11,
                                    FontWeight.w600,
                                    Colors.white70,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              // Batch 9 (FINAL PK design, Boss
                              // 2026-11-24): the "PK ends in" box is
                              // gone — the countdown lives at the top
                              // under the PK BATTLE badge (see [_pkBar]).
                            ],
                          ),
                        ),
                        // Batch 9 (visual check, web test): the
                        // "X pts" corner pill used to sit at the very
                        // top of the opponent panel, clipped behind
                        // the close button — the score already shows
                        // in the PK BATTLE score row above.
                      ],
                    ),
                  ),
            ),
          ],
        ),
        // VS badge, TikTok-style. Batch 10 (design picture):
        // bigger, with a gold glow — and centred on the VISIBLE
        // video strip (below the score bar, above the pinned
        // pill), not on the whole screen.
        Positioned(
          top: MediaQuery.of(context).size.height * 0.36 - 24,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.goldGradient,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: 0.5),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                'VS',
                style: ts(15, FontWeight.w900, AppColors.premiumInk),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Batch 10 (FINAL PK design, Boss 2026-11-25 — "PIC JASA UI
  /// BANA"): the header, score bar, badge, timer, pinned pill,
  /// chat rows and composer now match Boss's final design picture
  /// pixel-for-pixel as far as Flutter allows. PK LOGIC is
  /// untouched — 2-min countdown, scores, winner, no "PK ends in"
  /// box, no top gifters, host never sees a gift-send button.
  Widget _pkBar() {
    return Padding(
      // Batch 10 (design picture): the score bar is full-bleed,
      // edge to edge — the avatar circles sit on its far ends.
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
      child: SizedBox(
        height: 96,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Score bar: blue gradient (host) vs pink/red gradient
            // (opponent), avatars at the far ends.
            Positioned(top: 14, left: 0, right: 0, child: _pkScoreBar()),
            // Gold PK BATTLE badge + crown, centred, overlapping
            // the bar — like the picture.
            const Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(child: _PkBattleBadge()),
            ),
            // Timer pill under the badge (gold clock + time).
            Positioned(
              top: 64,
              left: 0,
              right: 0,
              child: Center(child: _pkTimerPill()),
            ),
          ],
        ),
      ),
    );
  }

  /// Picture score bar: one rounded bar, blue left half (host
  /// score) and pink/red right half (opponent score), avatar
  /// circles sitting on the far ends.
  Widget _pkScoreBar() {
    Widget half({required bool left}) {
      final score = left ? _pkLeft : _pkRight;
      return Expanded(
        child: Container(
          height: 38,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: left
                  ? const [Color(0xFF0B84FF), Color(0xFF00BFFF)]
                  : const [Color(0xFFFF2E63), Color(0xFFFF6B9D)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.horizontal(
              left: left ? const Radius.circular(19) : Radius.zero,
              right: left ? Radius.zero : const Radius.circular(19),
            ),
          ),
          padding: EdgeInsets.only(left: left ? 42 : 10, right: left ? 10 : 42),
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          child: Text(
            AppData.formatCount(score),
            style: ts(15, FontWeight.w900, Colors.white),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Row(children: [half(left: true), half(left: false)]),
        // Host avatar on the far left end.
        Positioned(
          left: 2,
          top: 2,
          child: _pkAvatar(_host.seed, _host.initials),
        ),
        // Opponent avatar on the far right end.
        Positioned(
          right: 2,
          top: 2,
          child: _pkAvatar(
            (_pkOpponentName ?? 'Opponent').codeUnits.fold<int>(
                  0,
                  (a, b) => a + b,
                ) %
                12,
            (_pkOpponentName ?? 'O').isNotEmpty
                ? (_pkOpponentName ?? 'O').characters.first.toUpperCase()
                : 'P',
          ),
        ),
      ],
    );
  }

  /// Avatar circle used on the PK score bar ends (picture: white
  /// ring, gradient initials).
  Widget _pkAvatar(int seed, String initial) {
    final colors = AppColors.paletteFor(seed);
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(initial, style: ts(13, FontWeight.w900, Colors.white)),
    );
  }

  /// Gold countdown pill under the PK BATTLE badge (picture:
  /// black pill, gold clock + gold time).
  Widget _pkTimerPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule_rounded,
            size: 14,
            color: AppColors.goldSoft,
          ),
          const SizedBox(width: 5),
          Text(
            _pkClockLabel,
            style: ts(13, FontWeight.w900, AppColors.goldSoft),
          ),
        ],
      ),
    );
  }

  /// Multi-guest side rail (video issue #13): the three seats
  /// moved off the top bar to the right edge, with the live like
  /// count underneath (the heart button is gone — #14).
  Widget _guestRail() {
    return Positioned(
      right: 12,
      // Batch 7 (P0-4): same as the host rail — the PK bar's
      // right name box sits at this height too.
      top: _pkActive ? 216 : 132,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _guests.seats.length; i++) ...[
            GuestSeatTile(
              seat: _guests.seatAt(i),
              requestedByMe: _guests.myRequestedSeat == i,
              isMySeat: _guests.mySeat == i,
              size: 40,
              onTap: () => _tapSeat(i),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 2),
          GlassPill(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.favorite, size: 13, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  AppData.formatCount(_likes),
                  style: ts(11, FontWeight.w800, Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Batch 10 (design picture): gold-bordered pill, gold pin +
  /// gold message text (the room's real pinned message — never
  /// hardcoded). During a PK the guest rail is hidden, so the
  /// pill spans the full width.
  Widget _pinnedPill() {
    final msg = _pinnedMsg!;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 10, _pkActive ? 14 : 90, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.75),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.push_pin, size: 13, color: AppColors.goldSoft),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  msg.text,
                  style: ts(12, FontWeight.w800, AppColors.goldSoft),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              if (_iAmHost)
                Pressable(
                  onTap: _editPinnedMessage,
                  child: const Icon(
                    Icons.edit_outlined,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              if (_iAmHost) const SizedBox(width: 4),
              Pressable(
                onTap: () => setState(() => _pinnedMsg = null),
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chatArea() {
    // Batch 15: bottom-anchored inside the Expanded the body
    // gives it — the box keeps its designed height (300 in a PK,
    // 168 otherwise) while there is room, and shrinks to the
    // space that is left on a short screen instead of pushing
    // the body Column past the viewport.
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        // Batch 10 (design picture): during a PK the chat section
        // is tall — the pinned pill sits just above it at about
        // half the screen, with room for several rows, like the
        // picture. Outside a PK the old height stays.
        height: _pkActive ? 300 : 168,
        // Batch 10: during a PK the guest rail is hidden, so chat
        // spans the full width like the picture.
        padding: EdgeInsets.fromLTRB(14, 8, _pkActive ? 14 : 88, 4),
        child: _chat.isEmpty
            ? Align(
                alignment: Alignment.bottomLeft,
                child: GlassPill(
                  child: Text(
                    'Be the first to say something',
                    style: ts(12, FontWeight.w700, Colors.white),
                  ),
                ),
              )
            : ListView.builder(
                controller: _scroll,
                itemCount: _chat.length,
                itemBuilder: (context, i) {
                  final m = _chat[i];
                  return TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: AppMotion.med,
                    curve: AppMotion.enter,
                    builder: (context, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 8 * (1 - t)),
                        child: child,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          onLongPress: () => _showMessageActions(i),
                          // Batch 10 (design picture): during a PK
                          // chat rows are avatar + name + message,
                          // no bubble. Outside a PK the old bubble
                          // stays.
                          child: _pkActive ? _pkChatRow(m) : _chatBubble(m),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  /// Chat bubble (non-PK rooms — unchanged).
  Widget _chatBubble(ChatMsg m) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: m.isGift ? AppColors.giftGradient : null,
        color: m.isGift ? null : Colors.black.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(13),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '${m.user}  ',
              style: ts(
                11.5,
                FontWeight.w800,
                m.isGift ? Colors.white : AppColors.goldSoft,
              ),
            ),
            TextSpan(
              text: m.text,
              style: ts(12, FontWeight.w500, Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  /// Chat row from Boss's design picture (PK only): avatar circle
  /// on the left, name (grey) + reaction icon + level badge on
  /// the first line, message (white, bold) on the second. The
  /// reaction icon is picked deterministically from the sender's
  /// seed — it is decoration from the mockup, not a live count.
  Widget _pkChatRow(ChatMsg m) {
    const reactions = <({IconData icon, Color color})>[
      (icon: Icons.favorite, color: Color(0xFFEC4899)),
      (icon: Icons.diamond, color: Color(0xFF38BDF8)),
      (icon: Icons.favorite, color: AppColors.pakGreen),
      (icon: Icons.favorite, color: AppColors.rose),
    ];
    final reaction = m.isGift
        ? (icon: Icons.card_giftcard, color: AppColors.goldSoft)
        : reactions[m.seed % reactions.length];
    final colors = AppColors.paletteFor(m.seed);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            m.user.isNotEmpty ? m.user.characters.first.toUpperCase() : 'P',
            style: ts(13, FontWeight.w900, Colors.white),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      m.user,
                      style: ts(11.5, FontWeight.w700, AppColors.onMediaMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Icon(reaction.icon, size: 12, color: reaction.color),
                  if (m.level >= 10) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8B5CF6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Lv.${m.level}',
                        style: ts(9, FontWeight.w800, Colors.white),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 1),
              Text(
                m.text,
                style: ts(13, FontWeight.w700, Colors.white),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _composer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.38),
                borderRadius: BorderRadius.circular(23),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: TextField(
                controller: _input,
                style: ts(13.5, FontWeight.w500, Colors.white),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendChat(),
                decoration: InputDecoration(
                  hintText: 'Say something…',
                  hintStyle: ts(13, FontWeight.w500, AppColors.onMediaMuted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  // Batch 10 (design picture): smiley inside the
                  // input, on the left.
                  prefixIcon: const Icon(
                    Icons.emoji_emotions_outlined,
                    size: 21,
                    color: AppColors.onMediaMuted,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 12,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Send button (video issue #15) — the chat had none.
          Pressable(
            onTap: _sendChat,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.send_rounded,
                size: 20,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Batch 9 (FINAL PK design): share sits in the bottom
          // row for everyone, like the design.
          _roundBtn(Icons.share_outlined, _shareLive),
          const SizedBox(width: 8),
          // Batch 9 (FINAL PK design): the host gets a VERTICAL
          // three-dots button in the gift slot — it opens the
          // same more sheet (old settings). Viewers keep the
          // gift button; their more button lives in the PK gift
          // bar during a PK, and in this row outside a PK.
          // Batch 10 (design picture): the host's three-dots sit
          // in a GREEN-outlined circle.
          if (_iAmHost)
            _roundBtn(
              Icons.more_vert_rounded,
              _openMoreSheet,
              outlineGreen: true,
            )
          else ...[
            _roundBtn(
              Icons.redeem,
              _openGiftSheet,
              gradient: AppColors.giftGradient,
            ),
            if (!_pkActive) ...[
              const SizedBox(width: 8),
              _roundBtn(Icons.more_horiz_rounded, _openMoreSheet),
            ],
          ],
        ],
      ),
    );
  }

  /// Share this live (Batch 9): the share button in the bottom
  /// row opens the same full-page share sheet as the more
  /// menu's "Share this live" row.
  void _shareLive() {
    ShareSheet.showAsPage(
      context,
      title: 'Share this live',
      link: AppConfig.profileLink(_host.id),
    );
  }

  /// Viewer quick-gift bar (Batch 9, FINAL PK design — Boss's
  /// screenshot): the four quick gifts + Gift + More, shown to
  /// viewers only, during a PK. A tap sends that gift through
  /// the same real send path as the gift sheet ([_sendGift]) —
  /// server confirms first, then the animation plays. Prices
  /// come from the admin catalogue
  /// ([AppConfig.effectiveGifts]) — Boss picked the screenshot's
  /// prices (Rose 1 / Car 10 / Crown 100 / Heart 5) as the live
  /// catalogue defaults on 2026-11-24; the admin can still change
  /// them later via /config.
  Widget _pkGiftBar() {
    final gifts = AppConfig.effectiveGifts();
    GiftItem? byName(String name) {
      for (final g in gifts) {
        if (g.name.toLowerCase() == name.toLowerCase()) return g;
      }
      return null;
    }

    final quick = <GiftItem>[
      if (byName('Rose') != null) byName('Rose')!,
      if (byName('Sports Car') != null) byName('Sports Car')!,
      if (byName('Crown') != null) byName('Crown')!,
      if (byName('Heart') != null) byName('Heart')!,
    ];
    // Admin catalogue changed shape — fall back to its first
    // four gifts rather than showing an empty bar.
    final shown = quick.isEmpty ? gifts.take(4).toList() : quick;
    String label(GiftItem g) => g.name == 'Sports Car' ? 'Car' : g.name;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      child: Row(
        children: [
          _giftChip(
            icon: Icons.card_giftcard,
            name: 'Gift',
            sub: ' ',
            onTap: _openGiftSheet,
          ),
          for (final g in shown)
            _giftChip(
              icon: g.icon,
              name: label(g),
              sub: '${AppData.formatCount(g.coins)} Coins',
              onTap: () => _sendGift(g, 1),
              tint: g.colors.first,
            ),
          _giftChip(
            icon: Icons.more_horiz_rounded,
            name: 'More',
            sub: ' ',
            onTap: _openMoreSheet,
          ),
        ],
      ),
    );
  }

  Widget _giftChip({
    required IconData icon,
    required String name,
    required String sub,
    required VoidCallback onTap,
    Color? tint,
  }) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.38),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: tint ?? Colors.white),
            ),
            const SizedBox(height: 3),
            Text(
              name,
              style: ts(10.5, FontWeight.w800, Colors.white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              sub,
              style: ts(9, FontWeight.w600, AppColors.onMediaMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundBtn(
    IconData icon,
    VoidCallback onTap, {
    Gradient? gradient,
    Color? color,
    String? badge,
    bool outlineGreen = false,
  }) {
    return Pressable(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              gradient: gradient,
              color: gradient == null
                  ? (color ?? Colors.black.withValues(alpha: 0.38))
                  : null,
              shape: BoxShape.circle,
              // Batch 10 (design picture): dark round buttons
              // carry a thin light rim; the host's three-dots
              // get the green outline instead.
              border: Border.all(
                color: outlineGreen
                    ? AppColors.pakGreen
                    : Colors.white.withValues(alpha: 0.22),
                width: outlineGreen ? 1.5 : 1,
              ),
            ),
            child: Icon(icon, size: 21, color: Colors.white),
          ),
          if (badge != null)
            Positioned(
              top: -5,
              right: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: ts(9.5, FontWeight.w900, AppColors.rose),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _comboOverlay() {
    final g = _comboGift!;
    return Positioned(
      right: 16,
      bottom: 190,
      child: TweenAnimationBuilder<double>(
        key: ValueKey('combo-$_comboCount'),
        tween: Tween(begin: 0.6, end: 1),
        duration: const Duration(milliseconds: 300),
        curve: Curves.elasticOut,
        builder: (context, t, child) => Transform.scale(scale: t, child: child),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            gradient: AppColors.giftGradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppShadows.raised,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(g.icon, size: 20, color: Colors.white),
              const SizedBox(width: 7),
              Text('${g.name} ', style: ts(13, FontWeight.w800, Colors.white)),
              Text(
                'x$_comboCount',
                style: ts(16, FontWeight.w900, Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openMoreSheet() {
    // Batch 8 (H-11): the sheet drags up to 82% of the screen and
    // scrolls — nothing is cut off — and "Share this live" opens
    // as a full page, not another cramped sheet.
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => Container(
        height: MediaQuery.of(sctx).size.height * 0.82,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 14),
                if (_iAmHost) ...[
                  _sheetRow(Icons.auto_fix_high_outlined, 'Filters', () {
                    Navigator.of(sctx).pop();
                    _showFiltersSheet();
                  }),
                  _sheetRow(Icons.shield_outlined, 'Moderators', () {
                    Navigator.of(sctx).pop();
                    _showModeratorsSheet();
                  }),
                  _sheetRow(
                    Icons.push_pin_outlined,
                    _pinnedMsg != null
                        ? 'Unpin message'
                        : 'Pin welcome message',
                    () {
                      Navigator.of(sctx).pop();
                      setState(() {
                        _pinnedMsg = _pinnedMsg != null
                            ? null
                            : ChatMsg(
                                user: _host.name,
                                text: 'Welcome to the live! Be kind and enjoy the show.',
                                seed: _host.seed,
                                level: _host.level,
                              );
                      });
                    },
                  ),
                ],
                // Batch 8 (H-11): Viewers and Fans live next to
                // the End button now, not inside this menu.
                if (_iAmHost)
                  _sheetRow(
                    Icons.sports_kabaddi_rounded,
                    _pkOpponentName != null
                        ? 'End PK challenge'
                        : 'Send PK challenge',
                    () {
                      Navigator.of(sctx).pop();
                      if (_pkOpponentName != null) {
                        _stopPkTimer();
                        setState(() => _pkOpponentName = null);
                      } else {
                        _showPkSheet();
                      }
                    },
                  ),
                _sheetRow(Icons.share_outlined, 'Share this live', () {
                  Navigator.of(sctx).pop();
                  ShareSheet.showAsPage(
                    context,
                    title: 'Share this live',
                    link: AppConfig.profileLink(_host.id),
                  );
                }),
                if (!_iAmHost)
                  _sheetRow(Icons.flag_outlined, 'Report', () {
                    Navigator.of(sctx).pop();
                    showAppSnack(
                      context,
                      'Thanks — our team will review this live.',
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Host beauty filters (video issue #19).
  ///
  /// Batch 8 (H-07): the old sheet only offered 5 colour tints.
  /// It now opens the shared working-effects pipeline — Smooth
  /// beauty + brightness/warmth/vivid looks with a 0–100%
  /// intensity slider — and the choice applies live to the
  /// camera preview. What it is (and is not) is documented in
  /// [CameraEffects].
  void _showFiltersSheet() {
    CameraEffects.showSheet(
      context,
      selected: _effectIndex,
      intensity: _effectIntensity,
      onChanged: (i, v) => setState(() {
        _effectIndex = i;
        _effectIntensity = v;
      }),
    );
  }

  /// Host moderator management (video issue #19).
  ///
  /// Batch 8 (H-12): every moderator now has per-person
  /// permissions — kick users, block users, pick guests on call.
  /// Tap a moderator to expand their permission switches; the
  /// switches persist on the device (AppState) and the room uses
  /// them when a moderator acts. Permissions are host-set only.
  void _showModeratorsSheet() {
    final controller = TextEditingController();
    // Captured by the StatefulBuilder closure — survives its
    // setSheetState rebuilds.
    String? expandedMod;
    const permLabels = {
      'kick': 'Can kick users',
      'block': 'Can block users',
      'pick': 'Can pick guests on call',
    };
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => StatefulBuilder(
        builder: (sctx, setSheetState) {
          final mods = AppState.instance.moderators.toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sctx).viewInsets.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Moderators',
                      style: ts(16, FontWeight.w900, AppColors.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Moderators help you manage the room chat. Add them by username.',
                      style: ts(
                        12.5,
                        FontWeight.w500,
                        AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) {
                              AppState.instance.addModerator(controller.text);
                              controller.clear();
                              setSheetState(() {});
                            },
                            decoration: const InputDecoration(
                              labelText: 'Username',
                              hintText: 'e.g. ayesha_live',
                              prefixIcon: Icon(
                                Icons.person_add_alt_1,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Pressable(
                          onTap: () {
                            AppState.instance.addModerator(controller.text);
                            controller.clear();
                            setSheetState(() {});
                          },
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: const BoxDecoration(
                              gradient: AppColors.primaryGradient,
                              borderRadius: BorderRadius.all(
                                Radius.circular(24),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                'Add',
                                style: ts(13.5, FontWeight.w800, Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (mods.isEmpty)
                      Text(
                        'No moderators yet.',
                        style: ts(12.5, FontWeight.w600, AppColors.textMuted),
                      )
                    else
                      for (final m in mods)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              children: [
                                Pressable(
                                  onTap: () => setSheetState(
                                    () => expandedMod = expandedMod == m
                                        ? null
                                        : m,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.shield_outlined,
                                          size: 18,
                                          color: AppColors.primaryText,
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Text(
                                            m,
                                            style: ts(
                                              13.5,
                                              FontWeight.w700,
                                              AppColors.textPrimary,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Icon(
                                          expandedMod == m
                                              ? Icons.keyboard_arrow_up_rounded
                                              : Icons
                                                    .keyboard_arrow_down_rounded,
                                          size: 20,
                                          color: AppColors.textMuted,
                                        ),
                                        const SizedBox(width: 6),
                                        Pressable(
                                          onTap: () {
                                            AppState.instance.removeModerator(
                                              m,
                                            );
                                            setSheetState(() {});
                                          },
                                          child: const Icon(
                                            Icons.remove_circle_outline,
                                            size: 20,
                                            color: AppColors.rose,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (expandedMod == m) ...[
                                  const Divider(height: 1),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      4,
                                      4,
                                      6,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            'Permissions for @$m',
                                            style: ts(
                                              11.5,
                                              FontWeight.w800,
                                              AppColors.textMuted,
                                            ),
                                          ),
                                        ),
                                        for (final key
                                            in AppState.moderatorPermissionKeys)
                                          SwitchListTile(
                                            value: AppState.instance
                                                .moderatorCan(m, key),
                                            onChanged: (v) {
                                              AppState.instance
                                                  .setModeratorPermission(
                                                    m,
                                                    key,
                                                    v,
                                                  );
                                              setSheetState(() {});
                                            },
                                            title: Text(
                                              permLabels[key]!,
                                              style: ts(
                                                13,
                                                FontWeight.w700,
                                                AppColors.textPrimary,
                                              ),
                                            ),
                                            dense: true,
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                ),
                                            activeThumbColor: AppColors.primary,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sheetRow(IconData icon, String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      scaleTo: 0.98,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 19, color: AppColors.primaryText),
            ),
            const SizedBox(width: 12),
            Text(label, style: ts(14, FontWeight.w700, AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }

  /// Viewers sheet (Batch 8, H-14): a REAL-TIME list of the
  /// people in this room — host, seated guests, and me — rebuilt
  /// from [RoomGuestController] whenever a seat changes. No more
  /// static "Viewer list is empty".
  /// People in this room right now (host + seated guests + me,
  /// watching) — shared by the Viewers and Fans sheets. Batch 9
  /// (FINAL PK design, Boss 2026-11-24): the Fans sheet lists
  /// these same people with NO gift ranking — the top-gifters
  /// leaderboard is gone.
  List<({Host? host, bool isMe, String name, String sub})> _roomPeople() {
    return [
      (host: _host, isMe: false, name: _host.name, sub: 'Host'),
      for (final seat in _guests.seats)
        if (seat.guest != null)
          (
            host: seat.guest,
            isMe: false,
            name: seat.guest!.name,
            sub: 'Guest • Seat ${seat.index + 1}',
          ),
      if (!_iAmHost && _guests.mySeat == null)
        (host: null, isMe: true, name: 'You', sub: 'Watching'),
    ];
  }

  void _showViewersSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
        child: AnimatedBuilder(
          animation: _guests,
          builder: (context, _) {
            final entries = _roomPeople();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SectionHeader(title: 'People in this room • ${entries.length}'),
                const SizedBox(height: 4),
                Text(
                  'Live — updates as people join and take seats.',
                  style: ts(12, FontWeight.w600, AppColors.textMuted),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            if (e.isMe)
                              const UserAvatar(size: 38)
                            else
                              AvatarCircle(host: e.host!, size: 38),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.name,
                                    style: ts(
                                      13.5,
                                      FontWeight.w800,
                                      AppColors.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    e.sub,
                                    style: ts(
                                      11.5,
                                      FontWeight.w600,
                                      AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Fans sheet (Batch 9, FINAL PK design — Boss 2026-11-24):
  /// a PLAIN list of the fans in this live — no ranks, no coin
  /// amounts, no leaderboard. The Batch 8 top-gifters
  /// leaderboard is removed entirely.
  void _showFansSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        height: 340,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const SectionHeader(title: 'Fans in this live'),
            const SizedBox(height: 4),
            Text(
              'People in this live.',
              style: ts(12, FontWeight.w600, AppColors.textMuted),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _roomPeople().length,
                itemBuilder: (context, i) {
                  final e = _roomPeople()[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        if (e.isMe)
                          const UserAvatar(size: 38)
                        else
                          AvatarCircle(host: e.host!, size: 38),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.name,
                                style: ts(
                                  13.5,
                                  FontWeight.w800,
                                  AppColors.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                e.sub,
                                style: ts(
                                  11.5,
                                  FontWeight.w600,
                                  AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gold PK BATTLE badge with a crown on top (Batch 10 — matches
/// Boss's final design picture: big gold circle, "PK" over
/// "BATTLE", crown overlapping the top edge, gold glow).
class _PkBattleBadge extends StatelessWidget {
  const _PkBattleBadge();

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.goldGradient,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.gold.withValues(alpha: 0.55),
                blurRadius: 14,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('PK', style: ts(18, FontWeight.w900, AppColors.premiumInk)),
              Text(
                'BATTLE',
                style: ts(8, FontWeight.w900, AppColors.premiumInk),
              ),
            ],
          ),
        ),
        const Positioned(top: -8, child: _CrownIcon(size: 22)),
      ],
    );
  }
}

/// Small gold crown (Batch 10): drawn with a [CustomPainter] —
/// there is no crown icon in the Material icon set. Used on the
/// PK BATTLE badge and on the "M" brand mark in the PK header.
class _CrownIcon extends StatelessWidget {
  final double size;
  const _CrownIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(size, size * 0.62), painter: _CrownPainter());
  }
}

class _CrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = AppColors.gold
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(0, h * 0.74)
      ..lineTo(0, h * 0.4)
      ..lineTo(w * 0.24, h * 0.6)
      ..lineTo(w * 0.5, h * 0.08)
      ..lineTo(w * 0.76, h * 0.6)
      ..lineTo(w, h * 0.4)
      ..lineTo(w, h * 0.74)
      ..close();
    canvas.drawPath(path, paint);
    // Jewels on the three spike tips + one red jewel centre.
    canvas.drawCircle(Offset(0, h * 0.32), w * 0.07, paint);
    canvas.drawCircle(Offset(w * 0.5, 0), w * 0.07, paint);
    canvas.drawCircle(Offset(w, h * 0.32), w * 0.07, paint);
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.58),
      w * 0.06,
      Paint()..color = const Color(0xFFE5484D),
    );
  }

  @override
  bool shouldRepaint(covariant _CrownPainter old) => false;
}
