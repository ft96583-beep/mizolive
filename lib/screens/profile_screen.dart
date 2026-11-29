import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/post_video_thumb.dart';
import 'package:image_picker/image_picker.dart';
import 'package:simple_icons/simple_icons.dart';
import '../services/api_service.dart';
import '../services/local_files.dart';
import '../services/post_service.dart';
import '../services/security.dart';
import '../data/app_config.dart';
import '../data/catalog.dart';
import '../widgets/share_sheet.dart';
import 'agency_screen.dart';
import 'crop_photo_screen.dart';
import 'my_posts_screen.dart';
import 'verification_screen.dart';
import 'host_center_screen.dart';
import 'wallet_screen.dart';
import 'rewards_screen.dart';
import 'visitors_screen.dart';
import 'shop_screen.dart';
import 'market_screen.dart';
import 'id_transfer_screen.dart';

/// Own profile — all numbers are the real session counters from
/// AppState (followers/following, lives hosted, gifts sent, wallet
/// balances, level XP). Nothing is hard-coded or rounded for show.
class ProfileScreen extends StatelessWidget {
  final VoidCallback onLogout;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenNotifications;
  final VoidCallback onGoLive;
  const ProfileScreen({super.key, required this.onLogout, required this.onOpenSettings, required this.onOpenNotifications, required this.onGoLive});

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        return SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            // Batch 4: 112 was not enough — the floating nav +
            // system bar are ~128px on Boss's phone, so Sign out
            // hid behind the nav. 170 clears it with margin.
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 170),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- Top row (Batch 6, V1-F1/F3/F15): "Profile"
                // title + Share icon + Settings. Batch 8 (H-33):
                // the trophy (Rankings) is OUT of the top row —
                // Rankings now lives on Home (H-01).
                FadeSlideIn(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Text('Profile', style: ts(22, FontWeight.w900, AppColors.textPrimary)),
                        const Spacer(),
                        _topIconButton(context, Icons.share_rounded, () => ShareSheet.show(context, title: 'Share your profile', link: AppConfig.profileLink(s.userId))),
                        const SizedBox(width: 9),
                        _topIconButton(context, Icons.settings_outlined, onOpenSettings),
                      ],
                    ),
                  ),
                ),
                // ---- Identity card ----
                FadeSlideIn(
                  child: SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            // Batch 3 — VidLive: the equipped shop
                            // frame shows as a ring on the avatar.
                            Builder(
                              builder: (context) {
                                final frame = s.equippedFrameId == null ? null : AppConfig.shopItemById(s.equippedFrameId!);
                                if (frame == null) {
                                  return Container(
                                    decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: AppShadows.card),
                                    child: const UserAvatar(size: 64),
                                  );
                                }
                                return Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: frame.gradientColors, begin: Alignment.topLeft, end: Alignment.bottomRight), boxShadow: AppShadows.card),
                                  child: Container(
                                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                                    padding: const EdgeInsets.all(1.5),
                                    child: const UserAvatar(size: 64),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(child: Text(s.userName, style: ts(18.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                      if (s.isVerified) ...[const SizedBox(width: 5), const VerifiedTick(size: 17)],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text('${s.userHandle} • ID ${s.userId}', style: ts(12, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  if (s.bio.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    _ExpandableBio(bio: s.bio),
                                  ],
                                  const SizedBox(height: 7),
                                  Wrap(
                                    spacing: 7,
                                    runSpacing: 6,
                                    children: [
                                      // (Video issue #23: Wealth and
                                      // Charm level chips removed.)
                                      LevelChip(level: s.userLevel, fontSize: 10.5),
                                      // Batch 4 (video): gender shows
                                      // on the profile once set. Age
                                      // is not asked anymore.
                                      if (s.gender != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(999)),
                                          child: Text(
                                            s.gender!,
                                            style: ts(10.5, FontWeight.w800, AppColors.textSecondary),
                                          ),
                                        ),
                                    ],
                                  ),
                                  // Batch 7 (F-15): social links the
                                  // user set in Edit Profile — tap
                                  // opens them in the browser.
                                  if (s.whatsappNumber.isNotEmpty || s.facebookUrl.isNotEmpty || s.instagramUrl.isNotEmpty || s.youtubeUrl.isNotEmpty) ...[
                                    const SizedBox(height: 9),
                                    Row(
                                      children: [
                                        // Batch 8 (H-17): the real WhatsApp
                                        // brand mark, not the old PNG.
                                        if (s.whatsappNumber.isNotEmpty) _socialBtn(null, Icons.chat_bubble_rounded, () => _openLink(context, 'https://wa.me/${s.whatsappNumber.replaceAll(RegExp(r'[^0-9]'), '')}'), brandIcon: Icon(SimpleIcons.whatsapp, size: 15, color: SimpleIconColors.whatsapp)),
                                        if (s.facebookUrl.isNotEmpty) _socialBtn(null, Icons.facebook, () => _openLink(context, s.facebookUrl)),
                                        if (s.instagramUrl.isNotEmpty) _socialBtn(null, Icons.camera_alt_outlined, () => _openLink(context, s.instagramUrl)),
                                        if (s.youtubeUrl.isNotEmpty) _socialBtn(null, Icons.play_circle_fill_rounded, () => _openLink(context, s.youtubeUrl)),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Pressable(
                              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EditProfileScreen())),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                                decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(18)),
                                child: Text(tr('profile.edit'), style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _stat('${s.following}', tr('profile.following')),
                            _vline(),
                            _stat('${s.followers}', tr('profile.followers')),
                            _vline(),
                            _stat('${s.livesHosted}', tr('profile.lives')),
                            _vline(),
                            _stat('${s.giftsSentCount}', tr('profile.giftsSent')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // ---- Shop + Market (Batch 6, V1-F11/F15): small
                // logos at the TOP of Profile. Their menu rows
                // below are gone.
                FadeSlideIn(
                  index: 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ShopScreen())),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                            child: Row(
                              children: [
                                Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(11)), child: Icon(Icons.storefront_outlined, size: 19, color: AppColors.primaryText)),
                                const SizedBox(width: 10),
                                Expanded(child: Text(tr('profile.shop'), style: ts(13.5, FontWeight.w800, AppColors.textPrimary))),
                                Icon(Icons.arrow_forward_ios_rounded, size: 13, color: AppColors.textMuted),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MarketScreen())),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                            child: Row(
                              children: [
                                Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(11)), child: Icon(Icons.store_outlined, size: 19, color: AppColors.goldText)),
                                const SizedBox(width: 10),
                                Expanded(child: Text(tr('profile.market'), style: ts(13.5, FontWeight.w800, AppColors.textPrimary))),
                                Icon(Icons.arrow_forward_ios_rounded, size: 13, color: AppColors.textMuted),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // ---- Wallet cards ----
                FadeSlideIn(
                  index: 1,
                  child: Row(
                    children: [
                      Expanded(child: _walletCard(context, Icons.monetization_on, '${s.coins}', 'Coins', AppColors.goldText, AppColors.goldTint)),
                      const SizedBox(width: 11),
                      Expanded(child: _walletCard(context, Icons.diamond, '${s.diamonds}', 'Diamonds', AppColors.sky, const Color(0xFFE0F2FE))),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // ---- Host Center + Agency (video issue #23) ----
                // (Batch 4, video: the second VIP card below the
                // Join Premium banner was removed — one Premium
                // entry is enough.)
                // Sits in the middle of the profile, like the Join
                // Premium banner — host tools live here now that
                // the Wealth/Charm levels are gone.
                FadeSlideIn(
                  index: 3,
                  child: Row(
                    children: [
                      Expanded(
                        child: Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HostCenterScreen())),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                            decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(20), boxShadow: AppShadows.card),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(13)),
                                  child: const Icon(Icons.mic_rounded, size: 23, color: Colors.white),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(tr('profile.hostCenter'), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: Colors.white)),
                                      Text('Live stats & tools', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.white70)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Pressable(
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AgencyScreen())),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                            decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(20), boxShadow: AppShadows.card),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(13)),
                                  child: const Icon(Icons.groups_rounded, size: 23, color: AppColors.premiumInk),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(tr('profile.agency'), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: AppColors.premiumInk)),
                                      Text('Join or manage', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xCC5A3800))),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // ---- Referral code (video issue #33) ----
                // Batch 7 (F-24 — Hamza video): the card is COMPACT
                // now — one row: icon + label + code + copy. The
                // detail sheet still opens on tap, and the full
                // referral entry also lives in Host Center.
                FadeSlideIn(
                  index: 4,
                  child: Pressable(
                    onTap: () => _showReferralSheet(context, s),
                    child: SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                            child: Icon(Icons.person_add_alt_1, size: 17, color: AppColors.primaryText),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text('Referral code', style: ts(13, FontWeight.w800, AppColors.textPrimary))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(9)),
                            child: Text(s.myReferralCode, style: ts(13, FontWeight.w900, AppColors.primaryText)),
                          ),
                          const SizedBox(width: 7),
                          Pressable(
                            onTap: () async {
                              await Clipboard.setData(ClipboardData(text: s.myReferralCode));
                              if (context.mounted) showAppSnack(context, 'Referral code copied.');
                            },
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(10)),
                              child: const Icon(Icons.copy_rounded, size: 15, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // ---- Menu ----
                FadeSlideIn(
                  index: 5,
                  child: SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        // Batch 8 (H-30 — REVERSAL, Boss-approved
                        // 2026-11-23): "Wallet & payouts" is BACK
                        // in the Profile menu AND in Host Center —
                        // both open the same page.
                        _menuRow(context, Icons.account_balance_wallet_outlined, 'Wallet & payouts', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.card_giftcard, tr('profile.rewards'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RewardsScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.emoji_events_outlined, tr('profile.achievements'), () => showAppSnack(context, 'Achievements will appear here as you use Mizo Live.')),
                        const Divider(height: 1),
                        // Batch 6 (V1-F15): Rankings is OUT of the menu
                        // — it lives on Home now (Batch 8, H-01).
                        _menuRow(context, Icons.groups_outlined, tr('profile.agency'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AgencyScreen()))),
                        const Divider(height: 1),
                        // Batch 7 (F-28): Notifications is OUT of
                        // the menu — it lives in the top row (bell).
                        // Batch 6 (V1-F17): KYC is OUT of the menu
                        // — it now lives in the withdrawal flow
                        // (Wallet → Cash out asks for KYC first).
                        _menuRow(context, Icons.verified_outlined, tr('profile.blueTick'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VerificationScreen()))),
                        const Divider(height: 1),
                        // Batch 3 — VidLive: visitors.
                        _menuRow(context, Icons.visibility_outlined, s.canViewVisitors ? '${tr('profile.visitors')} • ${s.visitorCount}' : '${tr('profile.visitors')} • Premium', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VisitorsScreen()))),
                        // Batch 6 (V1-F11/F16): Shop, Market,
                        // Settings and My Posts rows are GONE from
                        // the menu — Shop/Market live at the top
                        // of this page, Settings in the top row,
                        // and My Posts as a feed below.
                        // Batch 6 (V1-F12): ID Transfer shows ONLY
                        // for agency holders / official sellers —
                        // and only while the admin keeps it ON.
                        if (AppConfig.idTransferEnabled && s.canUseIdTransfer) ...[
                          const Divider(height: 1),
                          _menuRow(context, Icons.swap_horiz_rounded, tr('profile.idTransfer'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const IdTransferScreen()))),
                        ],
                        // Batch 6 (V1-F13): coin sellers get a
                        // Coin transfer option (same flow, their
                        // own label).
                        if (s.isApprovedCoinSeller) ...[
                          const Divider(height: 1),
                          _menuRow(context, Icons.monetization_on_outlined, 'Coin transfer', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const IdTransferScreen(title: 'Coin transfer')))),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // ---- My Posts ON the Profile page (Batch 6,
                // V1-F16): the menu row is gone — the user's own
                // posts show here, under the menu.
                FadeSlideIn(
                  index: 6,
                  child: _MyPostsSection(onOpenFeed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyPostsScreen()))),
                ),
                const SizedBox(height: 14),
                // ---- My recent lives (Batch 7, P0-3) ----
                // Hamza: the hardcoded "No lives yet" card goes
                // (its subtitle was garbled, and it contradicted
                // the "1 Lives" stat). Hosted lives list here;
                // with none hosted, nothing shows at all.
                if (s.hostedLives.isNotEmpty)
                  FadeSlideIn(
                    index: 4,
                    child: SurfaceCard(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Your recent lives', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                          const SizedBox(height: 10),
                          for (final live in s.hostedLives.take(5)) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(11)),
                                    child: Icon(Icons.live_tv_rounded, size: 19, color: AppColors.primaryText),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(live.title, style: ts(13, FontWeight.w700, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                  Text(
                                    '${DateTime.fromMillisecondsSinceEpoch(live.startedAtMs).day}/${DateTime.fromMillisecondsSinceEpoch(live.startedAtMs).month}/${DateTime.fromMillisecondsSinceEpoch(live.startedAtMs).year}',
                                    style: ts(11.5, FontWeight.w600, AppColors.textMuted),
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
        );
      },
    );
  }

  /// Batch 4 (video): the referral detail sheet — what the code
  /// is, what the reward is, and copy/share actions. Boss said
  /// the code on its own meant nothing to him ("is ki mujhe
  /// kuch nahi samajh").
  void _showReferralSheet(BuildContext context, AppState s) {
    final code = s.myReferralCode;
    final reward = AppConfig.referralRewardCoins;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your referral code', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
            const SizedBox(height: 6),
            Text(
              'Share this code with friends. When they create an account with it, they join through your invite${reward > 0 ? ' and you earn $reward coins' : ''}. Your link: ${AppConfig.referralLink(code)}',
              style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.45),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Expanded(child: Text(code, style: ts(20, FontWeight.w900, AppColors.primaryText))),
                  Pressable(
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (ctx.mounted) showAppSnack(ctx, 'Referral code copied.');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(10)),
                      child: Text('Copy code', style: ts(12.5, FontWeight.w800, Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              reward > 0 ? 'Referral reward: $reward coins per friend (set by the admin).' : 'The admin has not set a referral reward yet — the code still tracks your invites.',
              style: ts(12, FontWeight.w600, AppColors.textMuted, height: 1.4),
            ),
            const SizedBox(height: 12),
            FutureBuilder<ApiResult<ReferralStats?>>(
              future: ApiService.getMyReferrals(),
              builder: (ctx2, snap) {
                final stats = (snap.data?.isSuccess == true) ? snap.data!.data : null;
                if (stats == null) return const SizedBox.shrink();
                Widget stat(String v, String l) => Expanded(
                      child: Column(
                        children: [
                          Text(v, style: ts(17, FontWeight.w900, AppColors.primaryText)),
                          const SizedBox(height: 2),
                          Text(l, style: ts(11, FontWeight.w600, AppColors.textMuted)),
                        ],
                      ),
                    );
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                  child: Row(
                    children: [
                      stat('${stats.total}', 'Joined'),
                      stat('${stats.counted}', 'Counted'),
                      stat('${stats.rewardTotal}', 'Coins earned'),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            GradientButton(
              label: 'Copy share message',
              icon: Icons.share_rounded,
              onTap: () async {
                final link = AppConfig.referralLink(code);
                await Clipboard.setData(ClipboardData(text: 'Join me on Mizo Live! Sign up here: $link — use my referral code $code when you create your account.'));
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  showAppSnack(context, 'Share message copied — paste it anywhere.');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: ts(16.5, FontWeight.w900, AppColors.textPrimary)),
          const SizedBox(height: 2),
          Text(label, style: ts(11, FontWeight.w600, AppColors.textMuted)),
        ],
      ),
    );
  }

  Widget _vline() => Container(width: 1, height: 28, color: AppColors.border);

  Widget _walletCard(BuildContext context, IconData icon, String value, String label, Color fg, Color bg) {
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen())),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: fg),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: ts(16, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(label, style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Small round icon button for the Profile top row (Batch 6).
  Widget _topIconButton(BuildContext context, IconData icon, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
        child: Icon(icon, size: 19, color: AppColors.textPrimary),
      ),
    );
  }

  Widget _menuRow(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      scaleTo: 0.98,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 21, color: AppColors.primaryText),
            const SizedBox(width: 13),
            Expanded(child: Text(label, style: ts(14, FontWeight.w700, AppColors.textPrimary))),
            Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Bio that expands to the full 120 characters on tap (Batch 6,
/// V2-F7) — long bios are cut at 2 lines until tapped.
class _ExpandableBio extends StatefulWidget {
  final String bio;
  const _ExpandableBio({required this.bio});

  @override
  State<_ExpandableBio> createState() => _ExpandableBioState();
}

class _ExpandableBioState extends State<_ExpandableBio> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => setState(() => _expanded = !_expanded),
      child: Text(
        widget.bio,
        style: ts(12, FontWeight.w500, AppColors.textSecondary, height: 1.35),
        maxLines: _expanded ? null : 2,
        overflow: _expanded ? null : TextOverflow.ellipsis,
      ),
    );
  }
}

/// The user's own posts, shown ON the Profile page (Batch 6,
/// V1-F16). Tapping a post opens the full feed.
class _MyPostsSection extends StatefulWidget {
  final VoidCallback onOpenFeed;
  const _MyPostsSection({required this.onOpenFeed});

  @override
  State<_MyPostsSection> createState() => _MyPostsSectionState();
}

class _MyPostsSectionState extends State<_MyPostsSection> {
  @override
  void initState() {
    super.initState();
    PostService.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return AnimatedBuilder(
      animation: PostService.instance,
      builder: (context, _) {
        final mine = PostService.instance.posts.where((p) => p.authorId == s.userId).toList();
        return SurfaceCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(tr('profile.myPosts'), style: ts(15, FontWeight.w900, AppColors.textPrimary))),
                  Pressable(
                    onTap: widget.onOpenFeed,
                    child: Text('See all', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (mine.isEmpty)
                Text('You have not posted anything yet — your posts will show here.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45))
              else
                // Batch 8 (H-36/P1-15): TikTok-style 3-column
                // grid — square-ish portrait tiles, video badge +
                // like count on each. Tap a tile to open the feed.
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                    childAspectRatio: 3 / 4,
                  ),
                  itemCount: mine.length > 6 ? 6 : mine.length,
                  itemBuilder: (context, i) {
                    final post = mine[i];
                    return Pressable(
                      onTap: widget.onOpenFeed,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            post.path.isEmpty
                                ? AnimatedCover(seed: post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: post.isVideo ? '▶' : 'P')
                                : post.isVideo
                                    ? PostVideoThumb(post: post, compact: true, onTogglePlay: widget.onOpenFeed)
                                    : post.isRemoteMedia
                                        ? Image.network(post.path, fit: BoxFit.cover, errorBuilder: (_, __, ___) => AnimatedCover(seed: post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: 'P'))
                                        : Image.file(File(post.path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => AnimatedCover(seed: post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: 'P')),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(6, 10, 6, 5),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                                ),
                                child: Row(
                                  children: [
                                    if (post.isVideo) ...[
                                      const Icon(Icons.play_arrow_rounded, size: 14, color: Colors.white),
                                      const SizedBox(width: 2),
                                    ],
                                    Text(AppData.formatCount(post.likesCount), style: ts(11, FontWeight.w800, Colors.white)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

  Widget _socialBtn(String? asset, IconData icon, VoidCallback onTap, {Widget? brandIcon}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(10)),
          alignment: Alignment.center,
          child: brandIcon ??
              (asset != null
                  ? ClipRRect(borderRadius: BorderRadius.circular(7), child: Image.asset(asset, width: 20, height: 20, errorBuilder: (_, __, ___) => Icon(icon, size: 16, color: AppColors.primaryText)))
                  : Icon(icon, size: 17, color: AppColors.primaryText)),
        ),
      ),
    );
  }

  Future<void> _openLink(BuildContext context, String url) async {
    // Batch 11: only https links on allowlisted hosts open.
    // A crafted profile URL (e.g. intent:/file: or a lookalike
    // host) is blocked instead of handed to the OS.
    await SafeLinks.openSafeLink(context, url);
  }

/// Edit profile: photo (from the gallery, cropped square),
/// display name, gender and bio. The username is locked
/// (video issue #21) and email is not shown here at all. The photo
/// is the user's own device picture — it applies instantly
/// everywhere (Home, Profile, rooms) and its path persists on the
/// device. Name/bio/age/gender also go through
/// ApiService.updateProfile so the backend stores them once
/// connected. (Batch 4 — video: only the name is changeable;
/// male/female shown on the profile; age is not asked.)
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _name = TextEditingController(text: AppState.instance.userName);
  late final TextEditingController _handle = TextEditingController(text: AppState.instance.userHandle);
  late final TextEditingController _bio = TextEditingController(text: AppState.instance.bio);
  // Batch 7 (F-15 — Hamza video): WhatsApp is REQUIRED, the
  // social URLs are optional and show on the profile.
  late final TextEditingController _whatsapp = TextEditingController(text: AppState.instance.whatsappNumber);
  late final TextEditingController _facebook = TextEditingController(text: AppState.instance.facebookUrl);
  late final TextEditingController _instagram = TextEditingController(text: AppState.instance.instagramUrl);
  late final TextEditingController _youtube = TextEditingController(text: AppState.instance.youtubeUrl);
  // Batch 4 (video): Boss said "ye age bhi na pooche" — the age
  // field is gone. Gender stays (he did not ask to remove it).
  String? _gender = AppState.instance.gender;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _bio.dispose();
    _whatsapp.dispose();
    _facebook.dispose();
    _instagram.dispose();
    _youtube.dispose();
    super.dispose();
  }

  /// Photo pick + square crop (Batch 5 — Boss's video: the app
  /// CLOSED when adding a photo). The old image_cropper launched
  /// an external UCrop activity and Android killed our app while
  /// it was in front. Now the crop happens IN-APP on the crop page
  /// — no external activity, so the app cannot be killed mid-crop.
  /// The pending-avatar recovery in main() stays as a safety net.
  Future<void> _pickPhoto() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 88);
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final stored = await CropPhotoScreen.show(context, imageBytes: bytes, fileName: LocalFiles.avatarFileName());
      if (stored == null || stored.isEmpty || !mounted) return;
      AppState.instance.clearPendingAvatar();
      await AppState.instance.setAvatar(stored);
      if (!mounted) return;
      setState(() {});
      showAppSnack(context, 'Profile photo updated.');
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not update the photo. Please allow photo access and try again.');
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    // Video issue #21: username is locked — it cannot be changed
    // from here, so the stored handle is always sent back.
    final handle = AppState.instance.userHandle;
    if (name.length < 3) {
      showAppSnack(context, 'Please enter a name of at least 3 characters.');
      return;
    }
    // Batch 8 (H-22 — REVERSAL, Boss-approved 2026-11-23):
    // WhatsApp number is OPTIONAL now — saving is never blocked
    // for a missing or short number.
    final whatsapp = _whatsapp.text.trim();
    // Batch 11: social links must be https + Facebook / Instagram
    // / YouTube only — anything else is rejected at save time so
    // it can never be opened from someone else's profile.
    final facebook = _facebook.text.trim();
    final instagram = _instagram.text.trim();
    final youtube = _youtube.text.trim();
    if (!SafeLinks.isValidSocialUrl(facebook) || !SafeLinks.isValidSocialUrl(instagram) || !SafeLinks.isValidSocialUrl(youtube)) {
      showAppSnack(context, 'Social links must be https Facebook, Instagram or YouTube links.');
      return;
    }
    setState(() => _saving = true);
    AppState.instance.updateProfile(name, handle, bio: _bio.text.trim(), gender: _gender, whatsappNumber: whatsapp, facebookUrl: facebook, instagramUrl: instagram, youtubeUrl: youtube);
    final r = await ApiService.updateProfile(name: name, handle: handle, bio: _bio.text.trim(), gender: _gender, whatsappNumber: whatsapp, facebookUrl: facebook, instagramUrl: instagram, youtubeUrl: youtube);
    if (!mounted) return;
    setState(() => _saving = false);
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    Navigator.of(context).pop();
    showAppSnack(context, 'Profile updated.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Edit profile', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 26),
        child: Column(
          children: [
            FadeSlideIn(
              child: Center(
                child: Pressable(
                  onTap: _pickPhoto,
                  child: Stack(
                    children: [
                      Container(
                        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: AppShadows.card),
                        child: UserAvatar(size: 92, key: ValueKey('avatar-${s.avatarPath}')),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle, border: Border.all(color: AppColors.surface, width: 2)),
                          child: const Icon(Icons.camera_alt, size: 15, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            FadeSlideIn(
              index: 1,
              child: Text('Tap the photo to choose and crop it', style: ts(12, FontWeight.w600, AppColors.textMuted)),
            ),
            const SizedBox(height: 18),
            FadeSlideIn(
              index: 2,
              child: SurfaceCard(
                child: Column(
                  children: [
                    TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Display name', prefixIcon: Icon(Icons.person_outline, size: 20))),
                    const SizedBox(height: 14),
                    // Batch 3 (video): gender shown on the profile.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Gender', style: ts(12, FontWeight.w700, AppColors.textMuted)),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final g in const ['Male', 'Female', 'Other'])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Pressable(
                              onTap: () => setState(() => _gender = g),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  color: _gender == g ? AppColors.primary : AppColors.surface,
                                  border: Border.all(color: _gender == g ? AppColors.primary : AppColors.border),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(g, style: ts(13, FontWeight.w800, _gender == g ? Colors.white : AppColors.textSecondary)),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Video issue #21: username is locked — shown
                    // but not editable. Only the display name, bio
                    // and photo can change.
                    TextField(
                      controller: _handle,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        helperText: 'Username can\'t be changed once set.',
                        prefixIcon: Icon(Icons.alternate_email, size: 20),
                        suffixIcon: Icon(Icons.lock_outline_rounded, size: 17),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _bio,
                      maxLines: 3,
                      minLines: 2,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Bio', hintText: 'A short line about you…', prefixIcon: Icon(Icons.notes_rounded, size: 20), alignLabelWithHint: true),
                    ),
                    const SizedBox(height: 14),
                    // Batch 7 (F-15): WhatsApp required; social
                    // links optional — they show on the profile.
                    TextField(
                      controller: _whatsapp,
                      keyboardType: TextInputType.phone,
                      // Batch 11: digits only, max 15 (E.164).
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)],
                      decoration: const InputDecoration(labelText: 'WhatsApp number', hintText: 'e.g. 03001234567', helperText: 'Optional — friends can reach you on WhatsApp.', prefixIcon: Icon(Icons.chat_bubble_outline_rounded, size: 20)),
                    ),
                    const SizedBox(height: 14),
                    TextField(controller: _facebook, keyboardType: TextInputType.url, autocorrect: false, enableSuggestions: false, inputFormatters: [LengthLimitingTextInputFormatter(200)], decoration: const InputDecoration(labelText: 'Facebook URL (optional)', hintText: 'https://facebook.com/yourname', prefixIcon: Icon(Icons.facebook, size: 20))),
                    const SizedBox(height: 14),
                    TextField(controller: _instagram, keyboardType: TextInputType.url, autocorrect: false, enableSuggestions: false, inputFormatters: [LengthLimitingTextInputFormatter(200)], decoration: const InputDecoration(labelText: 'Instagram URL (optional)', hintText: 'https://instagram.com/yourname', prefixIcon: Icon(Icons.camera_alt_outlined, size: 20))),
                    const SizedBox(height: 14),
                    TextField(controller: _youtube, keyboardType: TextInputType.url, autocorrect: false, enableSuggestions: false, inputFormatters: [LengthLimitingTextInputFormatter(200)], decoration: const InputDecoration(labelText: 'YouTube URL (optional)', hintText: 'https://youtube.com/@yourname', prefixIcon: Icon(Icons.play_circle_fill_rounded, size: 20))),
                    const SizedBox(height: 18),
                    GradientButton(label: 'Save changes', loading: _saving, onTap: _saving ? null : _save),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
