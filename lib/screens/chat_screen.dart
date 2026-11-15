import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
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
  const _Msg(this.text, {this.mine = false, this.isGift = false, this.giftName});
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _msgs = [];
  bool _sending = false;
  GiftItem? _animGift;

  @override
  void dispose() {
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
    setState(() => _sending = true);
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
    _input.clear();
    setState(() => _msgs.add(_Msg(text, mine: true)));
    NotificationService.instance.add(
      title: 'Message sent',
      body: 'You messaged ${widget.peer.name}.',
      icon: Icons.chat_bubble_outline,
      color: AppColors.primary,
    );
    _scrollDown();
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
          IconButton(icon: const Icon(Icons.call_outlined, size: 22), onPressed: () => showAppSnack(context, 'Calls will be available when the service is connected.')),
          IconButton(icon: const Icon(Icons.videocam_outlined, size: 24), onPressed: () => showAppSnack(context, 'Calls will be available when the service is connected.')),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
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
          child: Row(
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
            Expanded(
              child: TextField(
                controller: _input,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Type a message…',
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
              onTap: _sending ? null : _send,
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
