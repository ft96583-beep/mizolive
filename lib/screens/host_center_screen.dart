import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/app_config.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../services/notification_service.dart';
import '../widgets/common.dart';
import 'wallet_screen.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';

/// Host Center (video issue #23): the host's own dashboard —
/// real session counters, level & seat rules, earnings overview
/// and host tips. Salary / payout rules are admin-managed and
/// arrive with the backend; nothing here invents earnings.
class HostCenterScreen extends StatelessWidget {
  const HostCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Host Center', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 17, 18, 16),
                    decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(24), boxShadow: AppShadows.raised),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const UserAvatar(size: 52),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.userName, style: ts(17, FontWeight.w900, Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Text('${s.userHandle} • Host Level ${s.userLevel}', style: ts(12, FontWeight.w600, AppColors.onMediaMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            LevelChip(level: s.userLevel, fontSize: 11, onMedia: true),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text('Go live, grow your audience and earn diamonds from gifts. Your salary band and payouts are managed by the admin.', style: ts(12.5, FontWeight.w500, Colors.white.withValues(alpha: 0.88), height: 1.45)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FadeSlideIn(
                  index: 1,
                  child: Row(
                    children: [
                      Expanded(child: _statCard(Icons.live_tv_outlined, '${s.livesHosted}', 'Lives hosted')),
                      const SizedBox(width: 11),
                      Expanded(child: _statCard(Icons.visibility_outlined, '${s.roomsWatched}', 'Rooms watched')),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                FadeSlideIn(
                  index: 2,
                  child: Row(
                    children: [
                      Expanded(child: _statCard(Icons.card_giftcard, '${s.giftsSentCount}', 'Gifts sent')),
                      const SizedBox(width: 11),
                      Expanded(child: _statCard(Icons.group_outlined, '${s.followers}', 'Followers')),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                FadeSlideIn(
                  index: 3,
                  child: Row(
                    children: [
                      Expanded(child: _statCard(Icons.monetization_on, '${s.coins}', 'Coins')),
                      const SizedBox(width: 11),
                      Expanded(child: _statCard(Icons.diamond_outlined, '${s.diamonds}', 'Diamonds')),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 4, child: SectionHeader(title: 'Host level & seats')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 5,
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Audio rooms open more guest seats as your host level grows.', style: ts(13, FontWeight.w600, AppColors.textSecondary, height: 1.45)),
                        const SizedBox(height: 10),
                        // Batch 7 (F-26): the bands match Go Live
                        // and AppConfig.seatsForLevel — Level 30+
                        // is 16 seats, 40+ is 32.
                        _seatRow('Level 1–9', '2 seats'),
                        _seatRow('Level 10–19', '4 seats'),
                        _seatRow('Level 20–29', '8 seats'),
                        _seatRow('Level 30–39', '16 seats'),
                        _seatRow('Level 40+', '32 seats'),
                        const SizedBox(height: 6),
                        Text('Your level ${s.userLevel} opens up to ${_seatsFor(s.userLevel)} guest seats. Seat bands are managed by the admin.', style: ts(11.5, FontWeight.w600, AppColors.textMuted, height: 1.4)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // Batch 7 (F-25 — Hamza video): Wallet & payouts
                // lives here. Batch 8 (H-31): the referral entry
                // is OUT of Host Center — referral lives in
                // exactly ONE place, the compact card on Profile.
                const FadeSlideIn(index: 6, child: SectionHeader(title: 'Wallet & payouts')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 7,
                  child: SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen())),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                Container(width: 38, height: 38, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)), child: Icon(Icons.account_balance_wallet_outlined, size: 19, color: AppColors.primaryText)),
                                const SizedBox(width: 12),
                                Expanded(child: Text('Wallet & payouts', style: ts(14, FontWeight.w800, AppColors.textPrimary))),
                                Text('${s.coins} coins • ${s.diamonds} diamonds', style: ts(12, FontWeight.w700, AppColors.textMuted)),
                                const SizedBox(width: 8),
                                Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 8, child: SectionHeader(title: 'Gifts received')),
                const SizedBox(height: 10),
                const FadeSlideIn(index: 9, child: _GiftsReceivedCard()),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 8, child: SectionHeader(title: 'Host tips')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 7,
                  child: SurfaceCard(
                    child: Column(
                      children: [
                        _tipRow(Icons.schedule_rounded, 'Go live at the same time every day — regular viewers come back for regular hosts.'),
                        const Divider(height: 18),
                        _tipRow(Icons.mic_rounded, 'Keep your mic clear and greet new viewers by name in the first minute.'),
                        const Divider(height: 18),
                        _tipRow(Icons.group_add_outlined, 'Invite guests to seats — multi-guest rooms keep people watching longer.'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                FadeSlideIn(
                  index: 8,
                  child: GradientButton(
                    label: 'Go live now',
                    icon: Icons.videocam_rounded,
                    onTap: () {
                      Navigator.of(context).pop();
                      NotificationService.instance.add(
                        title: 'Host Center',
                        body: 'Open the centre button below to start your live.',
                        icon: Icons.live_tv_outlined,
                        color: AppColors.primary,
                      );
                      showAppSnack(context, 'Tap the round green button below to go live.');
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  int _seatsFor(int level) => AppConfig.seatsForLevel(level);

  Widget _statCard(IconData icon, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primaryText),
          const SizedBox(height: 9),
          Text(value, style: ts(18, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(label, style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _seatRow(String level, String seats) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(level, style: ts(13, FontWeight.w700, AppColors.textPrimary)),
          const Spacer(),
          Text(seats, style: ts(13, FontWeight.w800, AppColors.primaryText)),
        ],
      ),
    );
  }

  Widget _tipRow(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 18, color: AppColors.primaryText),
        ),
        const SizedBox(width: 11),
        Expanded(child: Text(text, style: ts(12.5, FontWeight.w600, AppColors.textSecondary, height: 1.45))),
      ],
    );
  }
}

/// Gifts received as a host (GET /gifts/received) — the host's own
/// gift earnings, server data only. Nothing is invented here.
class _GiftsReceivedCard extends StatefulWidget {
  const _GiftsReceivedCard();

  @override
  State<_GiftsReceivedCard> createState() => _GiftsReceivedCardState();
}

class _GiftsReceivedCardState extends State<_GiftsReceivedCard> {
  late final Future<ApiResult<GiftHistory?>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.getGiftsReceived();
  }

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: FutureBuilder<ApiResult<GiftHistory?>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
            );
          }
          final history = (snap.data?.isSuccess == true) ? snap.data!.data : null;
          if (history == null) {
            return Text('Gift history is not available yet.', style: ts(13, FontWeight.w600, AppColors.textMuted, height: 1.4));
          }
          if (history.items.isEmpty) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No gifts received yet.', style: ts(13, FontWeight.w700, AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text('Gifts your viewers send will show here with the sender and coins.', style: ts(12, FontWeight.w500, AppColors.textMuted, height: 1.4)),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Total earned', style: ts(13, FontWeight.w700, AppColors.textSecondary))),
                  Text('${history.totalCoins} coins', style: ts(15, FontWeight.w900, AppColors.primaryText)),
                ],
              ),
              const SizedBox(height: 10),
              ...history.items.take(5).map((g) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(child: Text('${g.giftName} ×${g.qty}', style: ts(13, FontWeight.w700, AppColors.textPrimary))),
                        if (g.senderName.isNotEmpty) Text('from ${g.senderName}', style: ts(12, FontWeight.w600, AppColors.textMuted)),
                        const SizedBox(width: 8),
                        Text('+${g.totalCoins}', style: ts(13, FontWeight.w800, AppColors.primaryText)),
                      ],
                    ),
                  )),
            ],
          );
        },
      ),
    );
  }
}
