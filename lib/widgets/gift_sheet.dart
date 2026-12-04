import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../theme/app_theme.dart';
import '../data/app_config.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import 'common.dart';
import 'remote_media.dart';

/// One designed gift badge (Batch 8, H-19): every gift — built-in
/// or admin-uploaded — renders in the SAME style: a soft gradient
/// ring, a gradient disc with a shadow, and a white glyph. The old
/// tiles showed a bare flat Material icon in a circle; the style
/// is now one consistent designed badge everywhere it appears
/// (grid, summary row, preview). Admin artwork (imageUrl) still
/// wins over the built-in icon when the admin set one.
class GiftArtwork extends StatelessWidget {
  final GiftItem gift;
  final double size;
  const GiftArtwork({super.key, required this.gift, required this.size});

  @override
  Widget build(BuildContext context) {
    final inner = size * 0.82;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: gift.colors.first.withValues(alpha: 0.35), width: size * 0.05),
      ),
      alignment: Alignment.center,
      child: Container(
        width: inner,
        height: inner,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: gift.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: gift.colors.first.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        alignment: Alignment.center,
        // Animated gift art (WebP) shows FULL square art, never
        // an oval crop that cuts the animation's edges.
        child: gift.imageUrl != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(inner * 0.28),
                child: RemoteMedia(url: gift.imageUrl!, size: inner, borderRadius: inner * 0.28),
              )
            : Icon(gift.icon, color: Colors.white, size: inner * 0.52),
      ),
    );
  }
}

/// Gift catalogue bottom sheet. Used by the live room and chat
/// screens. The sheet only collects the selection — the actual
/// send goes through ApiService.sendGift and is confirmed by the
/// server. There is NO local coin deduction: balances change only
/// from the server's response.
class GiftSheet extends StatefulWidget {
  final void Function(GiftItem gift, int qty) onSend;
  final VoidCallback onRecharge;
  const GiftSheet({super.key, required this.onSend, required this.onRecharge});

  static Future<void> show(BuildContext context, {required void Function(GiftItem, int) onSend, required VoidCallback onRecharge}) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => GiftSheet(onSend: onSend, onRecharge: onRecharge),
    );
  }

  @override
  State<GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<GiftSheet> {
  GiftItem? _selected;
  int _qty = 1;
  static const _qtyOptions = [1, 5, 10, 99];
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    // The coins chip + affordability check must use the SERVER
    // balance, not a stale local number — refresh on open.
    unawaited(
      ApiService.getWallet().then((_) {
        if (mounted) setState(() {});
      }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Batch 7 (Boss, gifts rules): EVERY gift asset loads IN
    // ADVANCE when the sheet opens — the animation can never
    // play from a half-loaded or bypassed asset.
    if (_precached) return;
    _precached = true;
    for (final g in AppConfig.effectiveGifts()) {
      final url = g.imageUrl;
      if (url == null || url.isEmpty) continue;
      try {
        if (url.toLowerCase().endsWith('.svg')) {
          // flutter_svg 2.x: warming the loader's bytes warms the
          // SVG cache — the picture renders instantly later.
          unawaited(SvgPicture.network(url).bytesLoader.loadBytes(context));
        } else {
          precacheImage(NetworkImage(url), context);
        }
      } catch (_) {}
    }
  }

  /// Per-gift preview (Batch 7, Boss): big art + name + coins +
  /// a Send button — the "View" button on every gift tile.
  void _previewGift(GiftItem g) {
    final state = AppState.instance;
    final total = g.coins * _qty;
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(g.name, style: ts(16.5, FontWeight.w900, AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GiftArtwork(gift: g, size: 110),
            const SizedBox(height: 14),
            Text('${g.coins} coins each  •  x$_qty  •  $total total', style: ts(13, FontWeight.w800, AppColors.primaryText)),
            const SizedBox(height: 6),
            Text('The animation plays only after the coins are spent and the host earns them.', style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4), textAlign: TextAlign.center),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Close', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
          TextButton(
            onPressed: () {
              if (state.coins < total) {
                Navigator.of(dctx).pop();
                showAppSnack(context, 'Not enough coins — recharge first.');
                return;
              }
              Navigator.of(dctx).pop();
              Navigator.of(context).pop();
              widget.onSend(g, _qty);
            },
            child: Text('Send • $total', style: ts(13.5, FontWeight.w800, AppColors.primary)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    // Batch 3: the admin's gift catalog (from GET /config) replaces
    // the built-in gifts when the server sent one.
    final gifts = AppConfig.effectiveGifts();
    final total = (_selected?.coins ?? 0) * _qty;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: AppShadows.raised,
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('Send a Gift', style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    children: [
                      Icon(Icons.monetization_on, size: 15, color: AppColors.goldText),
                      const SizedBox(width: 5),
                      Text('${state.coins}', style: ts(13, FontWeight.w800, AppColors.goldText)),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onRecharge();
                  },
                  child: Text('Recharge', style: ts(13, FontWeight.w800, AppColors.primary)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 320,
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.68),
                itemCount: gifts.length,
                itemBuilder: (context, i) {
                  final g = gifts[i];
                  final sel = _selected?.id == g.id;
                  return FadeSlideIn(
                    index: i % 8,
                    rise: 10,
                    child: Pressable(
                    onTap: () => setState(() => _selected = g),
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      curve: AppMotion.enter,
                      decoration: BoxDecoration(
                        color: sel ? AppColors.primarySoft : AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: sel ? AppColors.primary : Colors.transparent, width: sel ? 1.8 : 1),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Batch 8 (H-19): NO scale on select —
                          // the artwork stays a fixed 42×42, so the
                          // tile never jumps. Selection shows only
                          // through the border + background.
                          GiftArtwork(gift: g, size: 52),
                          const SizedBox(height: 6),
                          Text(g.name, style: ts(11, FontWeight.w700, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.monetization_on, size: 11, color: AppColors.goldText),
                              const SizedBox(width: 3),
                              Text('${g.coins}', style: ts(11, FontWeight.w700, AppColors.textSecondary)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          // Batch 7 (Boss): View button on every
                          // gift — opens the big preview.
                          Pressable(
                            onTap: () => _previewGift(g),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(999)),
                              child: Text('View', style: ts(10, FontWeight.w900, AppColors.primaryText)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                  );
                },
              ),
            ),
            // Batch 7 (Boss): the selected gift's summary — title
            // + coins + quantity, always visible before sending.
            // Batch 8 (H-19): the row is a FIXED height and always
            // reserved — selecting a gift no longer pushes the
            // quantity chips and Send button down.
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: _selected != null
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        children: [
                          GiftArtwork(gift: _selected!, size: 30),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_selected!.name, style: ts(13.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                          Text('${_selected!.coins} coins × $_qty = $total', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                        ],
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                      alignment: Alignment.centerLeft,
                      child: Text('Select a gift — its price shows here', style: ts(12.5, FontWeight.w600, AppColors.textMuted)),
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ..._qtyOptions.map((q) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Pressable(
                        onTap: () => setState(() => _qty = q),
                        child: AnimatedContainer(
                          duration: AppMotion.fast,
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                          decoration: BoxDecoration(
                            color: _qty == q ? AppColors.primary : AppColors.surfaceAlt,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('x$q', style: ts(12, FontWeight.w800, _qty == q ? Colors.white : AppColors.textSecondary)),
                        ),
                      ),
                    )),
                const Spacer(),
                SizedBox(
                  width: 168,
                  child: GradientButton(
                    label: _selected == null ? 'Select gift' : 'Send • $total',
                    height: 44,
                    gradient: AppColors.giftGradient,
                    onTap: _selected == null
                        ? null
                        : () {
                            if (state.coins < total) {
                              showDialog<void>(
                                context: context,
                                builder: (dctx) => AlertDialog(
                                  title: Text('Not enough coins', style: ts(16, FontWeight.w800, AppColors.textPrimary)),
                                  content: Text('You need $total coins for this gift. Recharge your wallet to continue.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Cancel', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
                                    TextButton(
                                      onPressed: () {
                                        Navigator.of(dctx).pop();
                                        Navigator.of(context).pop();
                                        widget.onRecharge();
                                      },
                                      child: Text('Recharge', style: ts(13.5, FontWeight.w800, AppColors.primary)),
                                    ),
                                  ],
                                ),
                              );
                              return;
                            }
                            final g = _selected!;
                            final q = _qty;
                            Navigator.of(context).pop();
                            widget.onSend(g, q);
                          },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
