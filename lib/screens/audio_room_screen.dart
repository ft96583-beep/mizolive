import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../state/room_controller.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../widgets/common.dart';
import '../widgets/gift_sheet.dart';
import '../widgets/gift_animation.dart';
import '../widgets/payment_flow.dart';
import '../widgets/seat_widgets.dart';
import 'wallet_screen.dart';

/// Audio room: host seat with a speaking pulse ring and a
/// multi-guest seat grid (TT Live style). Viewers tap a seat to
/// request it; the host accepts or declines, and the seat fills
/// with a pop-in animation and a live-mic ring. No sample guests
/// and no simulated chat — seats fill only through the real
/// request flow, and chat shows only what people actually type.
/// Gifts go through the gift API and are confirmed by the server
/// before anything plays.
///
/// Video fixes applied here (VIDEO-ISSUES.md):
///  #12 seat count comes from Go Live (2/4/6/8, level-capped),
///  #15 Send button in chat, #16 pin a message, #17 edit your
///      own message, #18 host cannot gift themselves, #19 host
///      filters + moderator management, #30 the empty red
///      background now shows the host, room info and decor,
///  #32 End Live (host) asks for confirmation first.
class AudioRoomScreen extends StatefulWidget {
  final LiveRoom room;
  final bool hostMode;

  /// Guest-seat state (injectable for tests).
  final RoomGuestController? guests;

  /// Guest seats for this room (from Go Live's seat picker).
  final int seatCount;
  const AudioRoomScreen({super.key, required this.room, this.hostMode = false, this.guests, this.seatCount = 8});

  @override
  State<AudioRoomScreen> createState() => _AudioRoomScreenState();
}

/// Beauty-filter tints for the host (same set as Go Live).
const _audioFilters = [
  (name: 'Natural', tint: Colors.transparent),
  (name: 'Warm', tint: Color(0x26FF9E57)),
  (name: 'Golden', tint: Color(0x33F5B301)),
  (name: 'Fresh', tint: Color(0x2200B34D)),
  (name: 'Cool', tint: Color(0x220EA5C6)),
];

class _AudioRoomScreenState extends State<AudioRoomScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  final List<ChatMsg> _chat = [];
  final _input = TextEditingController();
  bool _muted = false;
  GiftItem? _animGift;
  String? _animSender;
  ChatMsg? _pinnedMsg;
  int _filterIndex = 0;
  Timer? _clock;
  int _elapsed = 0;
  late final RoomGuestController _guests = widget.guests ?? RoomGuestController(widget.seatCount);

  Host get _host => widget.room.host;
  bool get _iAmHost => widget.hostMode;

  /// The signed-in user as a room participant (seat requests).
  Host get _me {
    final s = AppState.instance;
    return Host(id: 'me', name: s.userName, username: s.userHandle, level: s.userLevel, followers: s.followers, seed: s.userSeed, country: 'PK', tagline: '', verified: s.isVerified);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.hostMode) AppState.instance.recordRoomWatched();
    _guests.addListener(_onGuestsChanged);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed++);
    });
    if (_iAmHost) {
      // Deferred past the first frame: adding synchronously here
      // notifies listeners while the tree is still building, and
      // any AnimatedBuilder listening to NotificationService that
      // is mid-build throws "setState() called during build".
      // (Found by the Batch 15 test run — the tour's audio room.)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        NotificationService.instance.add(
          title: 'You are live',
          body: 'Your audio room "${widget.room.title}" is live now.',
          icon: Icons.mic_rounded,
          color: AppColors.primary,
        );
      });
    }
  }

  void _onGuestsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _guests.removeListener(_onGuestsChanged);
    _clock?.cancel();
    _pulse.dispose();
    _input.dispose();
    super.dispose();
  }

  String get _elapsedLabel {
    final m = (_elapsed ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsed % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _sendChat() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    setState(() {
      _chat.add(ChatMsg(user: AppState.instance.userName, text: text, seed: AppState.instance.userSeed, level: AppState.instance.userLevel));
    });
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
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              _sheetRow(Icons.push_pin_outlined, _pinnedMsg == m ? 'Unpin message' : 'Pin message', () {
                Navigator.of(sctx).pop();
                setState(() => _pinnedMsg = _pinnedMsg == m ? null : m);
              }),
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
        title: Text('Edit message', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Edit your message…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Cancel', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) return;
              final updated = ChatMsg(user: m.user, text: text, seed: m.seed, level: m.level);
              setState(() {
                _chat[index] = updated;
                if (_pinnedMsg == m) _pinnedMsg = updated;
              });
              Navigator.of(dctx).pop();
            },
            child: Text('Save', style: ts(13.5, FontWeight.w800, AppColors.primary)),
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
    final r = await ApiService.sendGift(roomId: widget.room.id, giftId: gift.id, qty: qty);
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
    AppState.instance.recordGiftSent(qty);
    NotificationService.instance.add(
      title: 'Gift sent',
      body: 'You sent ${gift.name} × $qty to ${_host.name}.',
      icon: Icons.card_giftcard,
      color: AppColors.goldText,
    );
    if (!mounted) return;
    setState(() {
      _chat.add(ChatMsg(user: AppState.instance.userName, text: '${gift.name} × $qty', seed: AppState.instance.userSeed, giftName: gift.name));
      _animGift = gift;
      _animSender = AppState.instance.userName;
    });
  }

  Future<void> _endLive() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text('End this audio room?', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
        content: Text('Your audience will see that the room has ended.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: Text('Keep going', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(onPressed: () => Navigator.of(dctx).pop(true), child: Text('End room', style: ts(13.5, FontWeight.w800, AppColors.rose))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await ApiService.leaveRoom(widget.room.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    showAppSnack(context, 'Audio room ended after $_elapsedLabel.');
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
    final r = await ApiService.acceptSeat(widget.room.id, req.user.id, req.seatIndex);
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
      showAppSnack(context, 'Guest invitations will be available when the service is connected.');
      return;
    }
    _requestSeat(i);
  }

  void _micTap() {
    if (_iAmHost) {
      setState(() => _muted = !_muted);
      HapticFeedback.selectionClick();
      return;
    }
    final mySeat = _guests.mySeat;
    if (mySeat != null) {
      final seat = _guests.seatAt(mySeat);
      _guests.setSeatMic(mySeat, !seat.micLive);
      HapticFeedback.selectionClick();
      return;
    }
    showAppSnack(context, 'Tap a seat to request the mic from the host.');
  }

  bool get _myMicLive {
    if (_iAmHost) return !_muted;
    final mySeat = _guests.mySeat;
    return mySeat != null && _guests.seatAt(mySeat).micLive;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.paletteFor(widget.room.seed);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [colors[0], colors[1]], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Stack(
          children: [
            // Soft decorative orbs so the room never reads as a
            // flat empty colour (video issue #30).
            Positioned(top: -70, right: -50, child: Container(width: 210, height: 210, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.07)))),
            Positioned(bottom: 150, left: -80, child: Container(width: 230, height: 230, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.05)))),
            // Host beauty-filter tint (#19).
            Positioned.fill(child: IgnorePointer(child: AnimatedContainer(duration: AppMotion.med, color: _audioFilters[_filterIndex].tint))),
            SafeArea(
              child: Stack(
                children: [
                  Column(
                    children: [
                      _header(),
                      if (_iAmHost && _guests.pendingRequests.isNotEmpty)
                        SeatRequestBanner(
                          request: _guests.pendingRequests.first,
                          onAccept: () => _acceptRequest(_guests.pendingRequests.first),
                          onDecline: () => _declineRequest(_guests.pendingRequests.first),
                        ),
                      const SizedBox(height: 8),
                      _seats(),
                      const SizedBox(height: 10),
                      _roomInfoStrip(),
                      const SizedBox(height: 6),
                      if (_pinnedMsg != null) _pinnedPill(),
                      Expanded(child: _chatArea()),
                      _bottomBar(),
                    ],
                  ),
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final state = AppState.instance;
    final following = state.isFollowingHost(_host.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 0),
      child: Row(
        children: [
          IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28), onPressed: () => Navigator.of(context).pop()),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.room.title, style: ts(15.5, FontWeight.w900, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('${_host.name} • Audio room', style: ts(11.5, FontWeight.w600, AppColors.onMediaMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (_iAmHost)
            Pressable(
              onTap: _endLive,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(color: AppColors.rose, borderRadius: BorderRadius.circular(18)),
                child: Text('End', style: ts(12, FontWeight.w900, Colors.white)),
              ),
            )
          else
            Pressable(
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
                setState(() {});
              },
              child: AnimatedContainer(
                duration: AppMotion.fast,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(gradient: following ? null : AppColors.liveGradient, color: following ? Colors.black.withValues(alpha: 0.30) : null, borderRadius: BorderRadius.circular(16)),
                child: Text(following ? 'Following' : 'Follow', style: ts(11.5, FontWeight.w800, Colors.white)),
              ),
            ),
          GlassPill(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.visibility, size: 13, color: Colors.white),
                const SizedBox(width: 4),
                Text(AppData.formatCount(widget.room.viewers), style: ts(11.5, FontWeight.w800, Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Room info strip (video issue #30): the room never looks
  /// empty — title, category, viewers and running time stay
  /// visible under the seats.
  Widget _roomInfoStrip() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: GlassPill(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LiveBadge(fontSize: 8.5),
            const SizedBox(width: 8),
            Flexible(child: Text('${widget.room.category} • ${_elapsedLabel} • ${AppData.formatCount(widget.room.viewers)} watching', style: ts(11, FontWeight.w700, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }

  Widget _pinnedPill() {
    final msg = _pinnedMsg!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: GlassPill(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.push_pin, size: 13, color: AppColors.goldSoft),
              const SizedBox(width: 6),
              Flexible(
                child: RichText(
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  text: TextSpan(
                    children: [
                      TextSpan(text: '${msg.user}: ', style: ts(11.5, FontWeight.w800, AppColors.goldSoft)),
                      TextSpan(text: msg.text, style: ts(11.5, FontWeight.w600, Colors.white)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Pressable(
                onTap: () => setState(() => _pinnedMsg = null),
                child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Split view (Batch 7, F-21 — Hamza video): when a guest
  /// occupies a seat, the top of the room becomes a split panel —
  /// host on one side, the guest on the other — instead of the
  /// host circle alone.
  Widget _splitPanel(Host guest, bool guestMicLive) {
    Widget side({required Widget avatar, required String name, required String role, required bool micLive}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withValues(alpha: 0.18))),
          child: Column(
            children: [
              SpeakingRing(
                active: micLive,
                child: avatar,
              ),
              const SizedBox(height: 8),
              Text(name, style: ts(13.5, FontWeight.w800, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(role, style: ts(11, FontWeight.w600, AppColors.onMediaMuted)),
                  const SizedBox(width: 5),
                  Icon(micLive ? Icons.mic_rounded : Icons.mic_off_rounded, size: 13, color: micLive ? AppColors.pakGreen : AppColors.onMediaMuted),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        side(
          avatar: _iAmHost ? const UserAvatar(size: 64, ring: true) : AvatarCircle(host: _host, size: 64, ring: true),
          name: _iAmHost ? 'You (Host)' : _host.name,
          role: 'Host • Lv.${_host.level}',
          micLive: _iAmHost ? !_muted : true,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text('×', style: ts(15, FontWeight.w900, Colors.white)),
          ),
        ),
        side(
          avatar: AvatarCircle(host: guest, size: 64, ring: true),
          name: guest.name,
          role: 'Guest • Lv.${guest.level}',
          micLive: guestMicLive,
        ),
      ],
    );
  }

  Widget _seats() {
    // Seats render in rows of 4 (2, 4, 6 or 8 per the Go Live
    // picker — video issue #12).
    final rows = <Widget>[];
    for (var start = 0; start < _guests.seats.length; start += 4) {
      final count = (_guests.seats.length - start).clamp(0, 4);
      rows.add(
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(count, (k) => _seatTile(start + k)),
        ),
      );
      if (start + 4 < _guests.seats.length) rows.add(const SizedBox(height: 12));
    }
    // Batch 7 (F-21): a seated guest turns the top into the
    // split panel; with no guest the host circle shows as before.
    GuestSeat? occupied;
    for (final st in _guests.seats) {
      if (!st.isEmpty) {
        occupied = st;
        break;
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(
        children: [
          if (occupied != null && occupied.guest != null)
            _splitPanel(occupied.guest!, occupied.micLive)
          else ...[
            // Host seat with speaking pulse
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final ring = 1 + math.sin(_pulse.value * math.pi) * 0.06;
                return Transform.scale(scale: ring, child: child);
              },
              child: SpeakingRing(
                active: _iAmHost ? !_muted : true,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2)),
                    ),
                    if (_iAmHost) const UserAvatar(size: 82, ring: true) else AvatarCircle(host: _host, size: 82, ring: true),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(child: Text(_iAmHost ? 'You (Host)' : _host.name, style: ts(14, FontWeight.w800, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (_host.verified && !_iAmHost) ...[const SizedBox(width: 5), const VerifiedTick(size: 15)],
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const LiveBadge(fontSize: 8.5),
                const SizedBox(width: 6),
                Text('Host • Lv.${_host.level}', style: ts(11, FontWeight.w600, AppColors.onMediaMuted)),
              ],
            ),
          ],
          const SizedBox(height: 16),
          // Guest seats — request/invite tiles until real guests join
          ...rows,
        ],
      ),
    );
  }

  Widget _seatTile(int i) {
    return GuestSeatTile(
      seat: _guests.seatAt(i),
      requestedByMe: _guests.myRequestedSeat == i,
      isMySeat: _guests.mySeat == i,
      size: 56,
      onTap: () => _tapSeat(i),
    );
  }

  Widget _chatArea() {
    if (_chat.isEmpty) {
      return Center(
        child: GlassPill(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text('Be the first to say something', style: ts(12, FontWeight.w700, Colors.white)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      itemCount: _chat.length,
      itemBuilder: (context, i) {
        final m = _chat[i];
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.med,
          curve: AppMotion.enter,
          builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child)),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onLongPress: () => _showMessageActions(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    gradient: m.isGift ? AppColors.giftGradient : null,
                    color: m.isGift ? null : Colors.black.withValues(alpha: 0.30),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(text: '${m.user}  ', style: ts(12, FontWeight.w800, AppColors.goldSoft)),
                        TextSpan(text: m.text, style: ts(12.5, FontWeight.w500, Colors.white)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _bottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 46,
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.30), borderRadius: BorderRadius.circular(23), border: Border.all(color: AppColors.glassBorder)),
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
                  contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          // Send button (video issue #15) — the chat had none.
          Pressable(
            onTap: _sendChat,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
              child: const Icon(Icons.send_rounded, size: 20, color: Colors.white),
            ),
          ),
          const SizedBox(width: 9),
          _roundBtn(
            _myMicLive ? Icons.mic_rounded : Icons.mic_off_rounded,
            _micTap,
            active: _myMicLive,
          ),
          const SizedBox(width: 9),
          _roundBtn(Icons.card_giftcard, () {
            GiftSheet.show(
              context,
              onSend: _sendGift,
              onRecharge: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen())),
            );
          }, active: false, gift: true),
          if (_iAmHost) ...[
            const SizedBox(width: 9),
            _roundBtn(Icons.more_horiz_rounded, _openHostSheet, active: false),
          ],
        ],
      ),
    );
  }

  /// Host controls sheet: filters + moderators (video issue #19).
  void _openHostSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              _sheetRow(Icons.auto_fix_high_outlined, 'Filters', () {
                Navigator.of(sctx).pop();
                _showFiltersSheet();
              }),
              _sheetRow(Icons.shield_outlined, 'Moderators', () {
                Navigator.of(sctx).pop();
                _showModeratorsSheet();
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showFiltersSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sctx) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              Text('Filters', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(_audioFilters.length, (i) {
                  final f = _audioFilters[i];
                  final sel = i == _filterIndex;
                  return Pressable(
                    onTap: () {
                      setState(() => _filterIndex = i);
                      Navigator.of(sctx).pop();
                    },
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: AppMotion.fast,
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: AppColors.paletteFor(i + 2)),
                            border: Border.all(color: sel ? AppColors.primary : Colors.white, width: sel ? 2.6 : 1.4),
                            boxShadow: AppShadows.card,
                          ),
                          child: Container(decoration: BoxDecoration(shape: BoxShape.circle, color: f.tint)),
                        ),
                        const SizedBox(height: 5),
                        Text(f.name, style: ts(10.5, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textMuted)),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showModeratorsSheet() {
    final controller = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sctx) => StatefulBuilder(
        builder: (sctx, setSheetState) {
          final mods = AppState.instance.moderators.toList();
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(sctx).viewInsets.bottom),
            child: Container(
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(height: 14),
                    Text('Moderators', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
                    const SizedBox(height: 4),
                    Text('Moderators help you manage the room chat. Add them by username.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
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
                            decoration: const InputDecoration(labelText: 'Username', hintText: 'e.g. ayesha_live', prefixIcon: Icon(Icons.person_add_alt_1, size: 20)),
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
                            decoration: const BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.all(Radius.circular(24))),
                            child: Center(child: Text('Add', style: ts(13.5, FontWeight.w800, Colors.white))),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (mods.isEmpty)
                      Text('No moderators yet.', style: ts(12.5, FontWeight.w600, AppColors.textMuted))
                    else
                      for (final m in mods)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Icon(Icons.shield_outlined, size: 18, color: AppColors.primaryText),
                              const SizedBox(width: 9),
                              Expanded(child: Text(m, style: ts(13.5, FontWeight.w700, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              Pressable(
                                onTap: () {
                                  AppState.instance.removeModerator(m);
                                  setSheetState(() {});
                                },
                                child: const Icon(Icons.remove_circle_outline, size: 20, color: AppColors.rose),
                              ),
                            ],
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
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 19, color: AppColors.primaryText),
            ),
            const SizedBox(width: 12),
            Text(label, style: ts(14, FontWeight.w700, AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap, {required bool active, bool gift = false}) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          gradient: gift ? AppColors.giftGradient : null,
          color: gift ? null : (active ? AppColors.pakGreen : Colors.black.withValues(alpha: 0.30)),
          shape: BoxShape.circle,
          border: gift ? null : Border.all(color: AppColors.glassBorder),
        ),
        child: Icon(icon, size: 21, color: Colors.white),
      ),
    );
  }
}
