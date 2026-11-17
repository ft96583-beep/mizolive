import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/app_config.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'remote_media.dart';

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
              height: 264,
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.82),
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
                          AnimatedScale(
                            scale: sel ? 1.12 : 1,
                            duration: AppMotion.fast,
                            child: g.imageUrl != null
                                // Batch 3: admin-set artwork (PNG/JPG/SVG).
                                ? RemoteMedia(url: g.imageUrl!, size: 42, borderRadius: 21)
                                : Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: g.colors)),
                                    child: Icon(g.icon, color: Colors.white, size: 22),
                                  ),
                          ),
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
                        ],
                      ),
                    ),
                    ),
                  );
                },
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
