import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import '../data/app_config.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../data/chat_request.dart';
import '../services/api_service.dart';
import '../services/local_files.dart';
import '../state/app_state.dart';
import '../services/notification_service.dart';
import '../widgets/common.dart';
import '../widgets/gift_sheet.dart';
import '../widgets/gift_animation.dart';
import '../widgets/payment_flow.dart';
import 'wallet_screen.dart';

/// One-to-one chat. Starts empty — messages exist only when the
/// messaging service delivers them. Sending goes through
/// ApiService.sendChatMessage: while messaging is not connected,
/// the professional unavailable sheet appears and nothing is
/// faked as "sent". Gifts follow the same rule via the gift API.
class ChatScreen extends StatefulWidget {
  final Host peer;
  const ChatScreen({super.key, required this.peer});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _Msg {
  final String text;
  final bool mine;
  final bool isGift;
  final String? giftName;
  // Batch 7 (F-02): voice messages — text is empty, the audio
  // lives at voicePath for voiceDurationSec seconds.
  final bool isVoice;
  final String? voicePath;
  final int voiceDurationSec;
  const _Msg(this.text, {this.mine = false, this.isGift = false, this.giftName, this.isVoice = false, this.voicePath, this.voiceDurationSec = 0});
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _msgs = [];
  bool _sending = false;
  GiftItem? _animGift;
  ChatRequest? _request;
  // Batch 7 (F-02): voice messages — one recorder, one player.
  AudioRecorder? _recorder;
  bool _recording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  final AudioPlayer _player = AudioPlayer();
  String? _playingPath;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _request = AppState.instance.requestForPeer(widget.peer.id);
    // Device-local messages of an accepted conversation.
    for (final m in AppState.instance.localMessagesFor(widget.peer.id)) {
      _msgs.add(_Msg(m.text, mine: m.mine, isVoice: m.isVoice, voicePath: m.voicePath, voiceDurationSec: m.voiceDurationSec));
    }
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
    // The request message itself shows in the conversation.
    final r = _request;
    if (r != null && r.status == ChatRequestStatus.pending) {
      _msgs.add(_Msg(r.message, mine: r.outgoing));
    }
    // API integration A13: load the server thread (fresh installs
    // used to see an empty conversation).
    _loadServerHistory();
  }

  /// Load server history (GET /chats/:id/messages). The server is
  /// the source of truth for text; local voice clips stay (voice is
  /// device-local — the server never receives them). Server voice
  /// messages render as a text row: their voice_url is remote, but
  /// the player only plays local files.
  Future<void> _loadServerHistory() async {
    if (!ApiConfig.isConfigured) return;
    final r = await ApiService.getChatMessages(widget.peer.id);
    if (!mounted || !r.isSuccess) return;
    final myId = AppState.instance.userId;
    final server = r.data!.reversed.map((m) {
      final isVoice = m['is_voice'] == true || m['is_voice'] == 1;
      final text = '${m['text'] ?? ''}';
      if (isVoice) return _Msg(text.isNotEmpty ? text : '[Voice message]');
      return _Msg(text, mine: '${m['from_id'] ?? ''}' == myId);
    }).toList();
    setState(() {
      final localVoice = _msgs.where((m) => m.isVoice).toList();
      _msgs
        ..clear()
        ..addAll(server)
        ..addAll(localVoice);
      // Keep the pending-request row at the end if it was there.
      final req = _request;
      if (req != null && req.status == ChatRequestStatus.pending) {
        _msgs.add(_Msg(req.message, mine: req.outgoing));
      }
    });
    _scrollDown();
  }

  /// The composer is locked while a request waits or was declined;
  /// a stranger gets exactly ONE message (the request itself).
  bool get _composerLocked {
    final req = _request;
    if (req == null) return false;
    if (req.status == ChatRequestStatus.rejected) return true;
    if (req.status == ChatRequestStatus.pending) return true;
    return false;
  }

  String get _composerHint {
    final req = _request;
    if (req != null && !req.outgoing && req.status == ChatRequestStatus.pending) return 'Accept or reject the request first…';
    if (req != null && req.outgoing && req.status == ChatRequestStatus.pending) return 'Request sent — waiting for approval…';
    if (req != null && req.status == ChatRequestStatus.rejected) return 'Request declined…';
    if (req == null) return 'Your first message goes as a request…';
    return 'Type a message…';
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _recorder?.dispose();
    _player.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: AppMotion.med, curve: AppMotion.enter);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    final s = AppState.instance;
    final req = s.requestForPeer(widget.peer.id);
    // A pending incoming request must be answered first.
    if (req != null && !req.outgoing && req.status == ChatRequestStatus.pending) {
      showAppSnack(context, 'Accept or reject ${widget.peer.name}\'s request first.');
      return;
    }
    // Declined: no more messages.
    if (req != null && req.status == ChatRequestStatus.rejected) {
      showAppSnack(context, 'Your request was declined — you cannot message ${widget.peer.name}.');
      return;
    }
    // Waiting on an earlier request: only one message is allowed.
    if (req != null && req.outgoing && req.status == ChatRequestStatus.pending) {
      showAppSnack(context, 'Your request is waiting for approval — you can send one message.');
      return;
    }
    // Stranger: this first message IS the request (Batch 5).
    if (!s.isFriend(widget.peer.id)) {
      if (ApiConfig.isConfigured) {
        // Server first — the request must exist on the backend
        // before the local record claims it was sent.
        final res = await ApiService.sendMessageRequest(peerId: widget.peer.id, message: text);
        if (!mounted) return;
        if (!res.isSuccess) {
          showAppSnack(context, res.message);
          return;
        }
      }
      s.sendChatRequest(peerId: widget.peer.id, peerName: widget.peer.name, peerUsername: widget.peer.username, message: text);
      if (!mounted) return;
      _input.clear();
      setState(() {
        _request = s.requestForPeer(widget.peer.id);
        _msgs.add(_Msg(text, mine: true));
      });
      showAppSnack(context, 'Request sent — ${widget.peer.name} can accept or reject it.');
      _scrollDown();
      return;
    }
    // Friend: normal send. Connected → server; not connected →
    // the message is stored on this device (same rule as groups),
    // never faked as delivered.
    setState(() => _sending = true);
    if (ApiConfig.isConfigured) {
      final r = await ApiService.sendChatMessage(widget.peer.id, text);
      if (!mounted) return;
      setState(() => _sending = false);
      if (r.isUnavailable) {
        await showServiceUnavailableSheet(
          context,
          title: 'Messaging is not live yet',
          message: 'Chat will be available as soon as the messaging service is connected. Your message was not sent.',
        );
        return;
      }
      if (r.isError) {
        showAppSnack(context, r.message);
        return;
      }
    } else {
      if (mounted) setState(() => _sending = false);
    }
    _input.clear();
    s.addLocalChatMessage(widget.peer.id, LocalChatMessage(text: text, mine: true, createdAtMs: DateTime.now().millisecondsSinceEpoch));
    if (mounted) setState(() => _msgs.add(_Msg(text, mine: true)));
    NotificationService.instance.add(
      title: 'Message sent',
      body: 'You messaged ${widget.peer.name}.',
      icon: Icons.chat_bubble_outline,
      color: AppColors.primary,
    );
    _scrollDown();
  }

  /// Voice messages (Batch 7, F-02 — Hamza video; Batch 8, H-20):
  /// HOLD the mic to record, RELEASE to send — the tap-toggle
  /// was wrong (Hamza: "tap system" / the old pill text lied
  /// about it). While recording, tapping the mic (or the X in
  /// the pill) CANCELS and discards the clip. The audio is stored
  /// in the app documents dir and the message is persisted like a
  /// text message (LocalChatMessage isVoice fields).
  Future<void> _startRecord() async {
    if (_composerLocked || _recording) return;
    final recorder = _recorder ??= AudioRecorder();
    final ok = await recorder.hasPermission();
    if (!ok) {
      showAppSnack(context, 'Microphone permission is needed to record a voice message.');
      return;
    }
    final path = await LocalFiles.appDirPath(LocalFiles.voiceFileName());
    try {
      await recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, 'Could not start recording.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _recording = true;
      _recordSeconds = 0;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _recordSeconds++);
      // 2-minute cap — stop and send automatically.
      if (_recordSeconds >= 120) _stopRecord();
    });
  }

  /// Stop recording. [send] true (release) sends the clip;
  /// false (cancel) discards it.
  Future<void> _stopRecord({bool send = true}) async {
    if (!_recording) return;
    final path = await _recorder?.stop();
    _recordTimer?.cancel();
    final seconds = _recordSeconds;
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recordSeconds = 0;
    });
    if (send && path != null && path.isNotEmpty && seconds > 0) {
      _sendVoice(path, seconds);
    } else if (!send) {
      showAppSnack(context, 'Voice message discarded.');
    }
  }

  void _sendVoice(String path, int seconds) {
    final s = AppState.instance;
    s.addLocalChatMessage(widget.peer.id, LocalChatMessage(text: '', mine: true, createdAtMs: DateTime.now().millisecondsSinceEpoch, isVoice: true, voicePath: path, voiceDurationSec: seconds));
    setState(() => _msgs.add(_Msg('', mine: true, isVoice: true, voicePath: path, voiceDurationSec: seconds)));
    _scrollDown();
  }

  String _voiceLabel(int seconds) {
    final m = seconds ~/ 60;
    final sec = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  Future<void> _togglePlay(_Msg m) async {
    final path = m.voicePath;
    if (path == null || path.isEmpty) return;
    if (_playing && _playingPath == path) {
      await _player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    try {
      await _player.play(DeviceFileSource(path));
      if (!mounted) return;
      setState(() {
        _playing = true;
        _playingPath = path;
      });
    } catch (_) {
      showAppSnack(context, 'Could not play this voice message.');
    }
  }

  Future<void> _sendGift(GiftItem gift, int qty) async {
    final r = await ApiService.sendGift(roomId: 'chat-${widget.peer.id}', giftId: gift.id, qty: qty);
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
    if (!mounted) return;
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    // Server confirmed the gift.
    setState(() {
      _msgs.add(_Msg('Sent ${gift.name} × $qty', mine: true, isGift: true, giftName: gift.name));
      _animGift = gift;
    });
    _scrollDown();
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.peer;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: IconButton(icon: Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        titleSpacing: 0,
        title: Row(
          children: [
            AvatarCircle(host: peer, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: Text(peer.name, style: ts(15.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (peer.verified) ...[const SizedBox(width: 5), const VerifiedTick(size: 15)],
                    ],
                  ),
                  Text(peer.username, style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.call_outlined, size: 22), onPressed: () => _showCallSheet(false)),
          IconButton(icon: const Icon(Icons.videocam_outlined, size: 24), onPressed: () => _showCallSheet(true)),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Batch 5 — request states.
              if (_request != null && !_request!.outgoing && _request!.status == ChatRequestStatus.pending) _requestBanner(),
              if (_request != null && _request!.outgoing && _request!.status == ChatRequestStatus.pending)
                _statusNote('Request sent — waiting for ${widget.peer.name} to accept. You can send one message.', Icons.hourglass_top_rounded),
              if (_request != null && _request!.status == ChatRequestStatus.rejected)
                _statusNote('Your request was declined — you cannot message ${widget.peer.name}.', Icons.block_rounded),
              if (!ApiConfig.isConfigured && AppState.instance.isFriend(widget.peer.id))
                _statusNote('Messaging is not connected yet — messages are stored on this device.', Icons.info_outline_rounded),
              Expanded(
                child: _msgs.isEmpty
                    ? EmptyStateView(
                        icon: Icons.waving_hand_outlined,
                        title: 'Say hello to ${peer.name}',
                        subtitle: 'This is the start of your conversation. Messages you send will appear here.',
                        iconSize: 54,
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                        itemCount: _msgs.length,
                        itemBuilder: (context, i) => _bubble(_msgs[i]),
                      ),
              ),
              _composer(),
            ],
          ),
          if (_animGift != null)
            Positioned.fill(
              child: GiftAnimationOverlay(
                gift: _animGift!,
                senderName: 'You',
                hostName: peer.name,
                onDone: () => setState(() => _animGift = null),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusNote(String text, IconData icon) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.textMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: ts(12, FontWeight.w600, AppColors.textSecondary, height: 1.35))),
        ],
      ),
    );
  }

  Widget _requestBanner() {
    final r = _request!;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mark_email_unread_outlined, size: 19, color: AppColors.primaryText),
              const SizedBox(width: 8),
              Expanded(child: Text('${r.peerName} wants to message you', style: ts(13.5, FontWeight.w800, AppColors.textPrimary))),
            ],
          ),
          const SizedBox(height: 6),
          Text('Accept the request to start chatting, or reject it — until you accept, they cannot send another message.', style: ts(12, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: () async {
                    if (ApiConfig.isConfigured &&
                        AppState.instance.isServerChatRequest(r.id)) {
                      final res = await ApiService.acceptChatRequest(r.id);
                      if (!res.isSuccess) {
                        if (context.mounted) showAppSnack(context, res.message);
                        return;
                      }
                    }
                    AppState.instance.acceptChatRequest(r.id);
                    setState(() => _request = AppState.instance.requestForPeer(widget.peer.id));
                    showAppSnack(context, 'You accepted — you can now chat with ${r.peerName}.');
                  },
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(12)),
                    alignment: Alignment.center,
                    child: Text('Accept', style: ts(13, FontWeight.w800, Colors.white)),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Pressable(
                  onTap: () async {
                    if (ApiConfig.isConfigured &&
                        AppState.instance.isServerChatRequest(r.id)) {
                      final res = await ApiService.rejectChatRequest(r.id);
                      if (!res.isSuccess) {
                        if (context.mounted) showAppSnack(context, res.message);
                        return;
                      }
                    }
                    AppState.instance.rejectChatRequest(r.id);
                    setState(() => _request = AppState.instance.requestForPeer(widget.peer.id));
                    showAppSnack(context, 'Request declined.');
                  },
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
                    alignment: Alignment.center,
                    child: Text('Reject', style: ts(13, FontWeight.w800, AppColors.textSecondary)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bubble(_Msg m) {
    final align = m.mine ? Alignment.centerRight : Alignment.centerLeft;
    return Align(
      alignment: align,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: AppMotion.med,
        curve: AppMotion.enter,
        builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child)),
        child: Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
          decoration: BoxDecoration(
            gradient: m.isGift ? AppColors.giftGradient : (m.mine ? AppColors.primaryGradient : null),
            color: m.isGift || m.mine ? null : AppColors.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(m.mine ? 18 : 5),
              bottomRight: Radius.circular(m.mine ? 5 : 18),
            ),
            border: m.isGift || m.mine ? null : Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          child: m.isVoice
              ? _voiceBubble(m)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (m.isGift) ...[Icon(Icons.card_giftcard, size: 17, color: Colors.white), const SizedBox(width: 7)],
                    Flexible(child: Text(m.text, style: ts(13.5, FontWeight.w600, m.mine || m.isGift ? Colors.white : AppColors.textPrimary, height: 1.35))),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _voiceBubble(_Msg m) {
    final isThisPlaying = _playing && _playingPath == m.voicePath;
    final color = m.mine ? Colors.white : AppColors.primaryText;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Pressable(
          onTap: () => _togglePlay(m),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: m.mine ? Colors.white.withValues(alpha: 0.25) : AppColors.primarySoft, shape: BoxShape.circle),
            child: Icon(isThisPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 19, color: color),
          ),
        ),
        const SizedBox(width: 8),
        // Simple waveform bars (decorative — the real audio plays
        // through the player above).
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 12; i++)
              Container(
                width: 3,
                height: 6.0 + ((i * 7) % 12),
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(2)),
              ),
          ],
        ),
        const SizedBox(width: 8),
        Text(_voiceLabel(m.voiceDurationSec), style: ts(12, FontWeight.w800, color)),
      ],
    );
  }

  /// Paid voice/video calls (Batch 7, F-03 — Hamza video):
  /// the host sets the per-minute coin price, and the sheet never
  /// fakes a live call — starting one says plainly that calls
  /// begin when the backend connects (Agora).
  ///
  /// Batch 8 (H-18 — REVERSAL, Boss-approved 2026-11-23): the
  /// "Calls need a Premium plan" gate is REMOVED. Anyone can
  /// call; the host's own per-minute price applies, coins deduct
  /// per minute, and one full minute is charged even if the call
  /// ends early. Same for video calls.
  void _showCallSheet(bool isVideo) {
    final s = AppState.instance;
    final defaultPrice = AppConfig.defaultCallPricePerMinCoins;
    final pricePerMin = defaultPrice;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (bctx) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              Row(
                children: [
                  AvatarCircle(host: widget.peer, size: 46),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${isVideo ? 'Video' : 'Voice'} call — ${widget.peer.name}', style: ts(15.5, FontWeight.w900, AppColors.textPrimary)),
                        Text(pricePerMin > 0 ? '$pricePerMin coins / minute' : 'Call price is not set yet', style: ts(12, FontWeight.w600, AppColors.textMuted, height: 1.35)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Batch 8 (H-18): no Premium gate any more — the
              // price is the host's own per-minute rate.
              Text(pricePerMin > 0 ? 'You have ${s.coins} coins — 1 minute costs $pricePerMin coins.' : 'The admin has not set a call price yet, so calls cannot start.', style: ts(12.5, FontWeight.w600, AppColors.textSecondary)),
              Text('Coins deduct per minute — one full minute is charged even if the call ends early.', style: ts(12, FontWeight.w600, AppColors.textMuted, height: 1.35)),
              const SizedBox(height: 12),
              // Your rate — what others pay per minute to call you.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    Expanded(child: Text('Your rate per minute', style: ts(13, FontWeight.w800, AppColors.textPrimary))),
                    Pressable(
                      onTap: () => setState(() => s.setCallPricePerMin((s.myCallPricePerMinCoins - 5).clamp(0, 1000))),
                      child: Container(width: 30, height: 30, decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(9)), child: const Icon(Icons.remove_rounded, size: 17)),
                    ),
                    const SizedBox(width: 9),
                    Text('${s.myCallPricePerMinCoins} coins', style: ts(13, FontWeight.w900, AppColors.primaryText)),
                    const SizedBox(width: 9),
                    Pressable(
                      onTap: () => setState(() => s.setCallPricePerMin((s.myCallPricePerMinCoins + 5).clamp(0, 1000))),
                      child: Container(width: 30, height: 30, decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(9)), child: const Icon(Icons.add_rounded, size: 17)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GradientButton(
                label: 'Start ${isVideo ? 'video' : 'voice'} call',
                onTap: () {
                  Navigator.of(bctx).pop();
                  if (pricePerMin <= 0) {
                    showAppSnack(context, 'Call price is not set yet.');
                    return;
                  }
                  showDialog<void>(
                    context: context,
                    builder: (dctx) => AlertDialog(
                      title: Text('${isVideo ? 'Video' : 'Voice'} call', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
                      content: Text('Calls use Agora live calling. If calling is not enabled yet, no call starts and no coins are charged. When a call connects, $pricePerMin coins deduct per minute, and one full minute is charged even if the call ends early.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
                      actions: [TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('OK', style: ts(13.5, FontWeight.w800, AppColors.primary)))],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 12),
      decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.border))),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            _composerBtn(Icons.card_giftcard_outlined, AppColors.rose, () {
              GiftSheet.show(
                context,
                onSend: _sendGift,
                onRecharge: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen())),
              );
            }),
            _composerBtn(Icons.emoji_emotions_outlined, AppColors.goldText, () => showAppSnack(context, 'Stickers will be available when messaging is connected.')),
            // Batch 8 (H-20): HOLD the mic to record, RELEASE
            // to send. While recording, tapping the mic cancels
            // and discards the clip.
            GestureDetector(
              onLongPressStart: _composerLocked ? null : (_) => _startRecord(),
              onLongPressEnd: (_) => _stopRecord(),
              onTap: _recording ? () => _stopRecord(send: false) : null,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: _recording ? AppColors.rose : AppColors.surfaceAlt, shape: BoxShape.circle),
                child: Icon(_recording ? Icons.close_rounded : Icons.mic_none_rounded, size: 21, color: _recording ? Colors.white : AppColors.textPrimary),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _recording
                  ? Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: AppColors.rose.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(24), border: Border.all(color: AppColors.rose.withValues(alpha: 0.4))),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.rose, shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Expanded(child: Text('Recording ${_voiceLabel(_recordSeconds)} — release mic to send', style: ts(12.5, FontWeight.w700, AppColors.rose), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          Pressable(
                            onTap: () => _stopRecord(send: false),
                            child: const Icon(Icons.close_rounded, size: 18, color: AppColors.rose),
                          ),
                        ],
                      ),
                    )
                  : TextField(
                      controller: _input,
                      enabled: !_composerLocked,
                      textInputAction: TextInputAction.send,
                      // Batch 11: one message caps at 2000 chars.
                      inputFormatters: [LengthLimitingTextInputFormatter(2000)],
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: _composerHint,
                        filled: true,
                        fillColor: AppColors.surfaceAlt,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: AppColors.primary, width: 1.4)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Pressable(
              onTap: (_sending || _composerLocked) ? null : _send,
              child: Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
                child: _sending
                    ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : const Icon(Icons.send_rounded, size: 20, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _composerBtn(IconData icon, Color color, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.10), shape: BoxShape.circle),
          child: Icon(icon, size: 21, color: color),
        ),
      ),
    );
  }
}
