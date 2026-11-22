import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/app_config.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../services/notification_service.dart';
import '../widgets/common.dart';
import '../widgets/share_sheet.dart';
import 'wallet_screen.dart';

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
                // Batch 7 (F-25/F-24 — Hamza video): Wallet &
                // payouts moved here from the Profile menu, and
                // the referral entry lives here too.
                const FadeSlideIn(index: 6, child: SectionHeader(title: 'Wallet & referral')),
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
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Container(width: 38, height: 38, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)), child: Icon(Icons.person_add_alt_1, size: 19, color: AppColors.primaryText)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Referral code', style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                                    Text('Invite friends — you both earn the admin-set reward', style: ts(11, FontWeight.w600, AppColors.textMuted, height: 1.35)),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(9)),
                                child: Text(s.myReferralCode, style: ts(13, FontWeight.w900, AppColors.primaryText)),
                              ),
                              const SizedBox(width: 7),
                              Pressable(
                                onTap: () async {
                                  await Clipboard.setData(ClipboardData(text: AppConfig.referralLink(s.myReferralCode)));
                                  if (context.mounted) showAppSnack(context, 'Referral link copied.');
                                },
                                child: Container(width: 32, height: 32, decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.copy_rounded, size: 15, color: Colors.white)),
                              ),
                              const SizedBox(width: 7),
                              Pressable(
                                onTap: () => ShareSheet.show(context, title: 'Share your referral link', link: AppConfig.referralLink(s.myReferralCode)),
                                child: Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(10)), child: Icon(Icons.share_outlined, size: 16, color: AppColors.primaryText)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
