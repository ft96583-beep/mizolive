import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../services/local_files.dart';
import '../services/post_service.dart';
import '../data/app_config.dart';
import '../widgets/share_sheet.dart';
import 'agency_screen.dart';
import 'crop_photo_screen.dart';
import 'posts_feed_screen.dart';
import 'verification_screen.dart';
import 'host_center_screen.dart';
import 'wallet_screen.dart';
import 'premium_screen.dart';
import 'rewards_screen.dart';
import 'rankings_screen.dart';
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
                // title + Share icon + Ranking (trophy) + Settings.
                // Their menu rows below are gone — this is where
                // they live now.
                FadeSlideIn(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Text('Profile', style: ts(22, FontWeight.w900, AppColors.textPrimary)),
                        const Spacer(),
                        _topIconButton(context, Icons.share_rounded, () => ShareSheet.show(context, title: 'Share your profile', link: AppConfig.profileLink(s.userId))),
                        const SizedBox(width: 9),
                        _topIconButton(context, Icons.emoji_events_outlined, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RankingsScreen()))),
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
                // ---- Premium banner ----
                FadeSlideIn(
                  index: 2,
                  child: Pressable(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen())),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                      decoration: BoxDecoration(gradient: AppColors.premiumGradient, borderRadius: BorderRadius.circular(20), boxShadow: AppShadows.card),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(13)),
                            child: Icon(Icons.workspace_premium, size: 23, color: AppColors.premiumInk),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.isPremium ? 'Premium • ${s.premiumPlanName}' : tr('home.joinPremium'), style: ts(15, FontWeight.w900, Colors.white)),
                                Text(s.isPremium ? 'Premium perks are active on your account' : _premiumTiersLine(), style: ts(11.5, FontWeight.w500, AppColors.onMediaMuted)),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: AppColors.goldSoft),
                        ],
                      ),
                    ),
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
                FadeSlideIn(
                  index: 4,
                  // Batch 4 (video): tapping the card opens the
                  // referral detail — what it is, the reward, and
                  // copy/share actions. The copy icon still works.
                  child: Pressable(
                    onTap: () => _showReferralSheet(context, s),
                    child: SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
                          child: Icon(Icons.person_add_alt_1, size: 22, color: AppColors.primaryText),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Your referral code', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                              const SizedBox(height: 2),
                              Text('Share it — friends sign up with it.', style: ts(11.5, FontWeight.w500, AppColors.textSecondary)),
                              const SizedBox(height: 4),
                              // Batch 4B (Boss): a visible button on
                              // the card — details + rewards live
                              // behind it (the whole card is tappable
                              // too).
                              Text('View details & rewards', style: ts(11.5, FontWeight.w800, AppColors.primaryText)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                          child: Text(s.myReferralCode, style: ts(14, FontWeight.w900, AppColors.primaryText)),
                        ),
                        const SizedBox(width: 7),
                        Pressable(
                          onTap: () async {
                            await Clipboard.setData(ClipboardData(text: s.myReferralCode));
                            if (context.mounted) showAppSnack(context, 'Referral code copied.');
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(11)),
                            child: const Icon(Icons.copy_rounded, size: 18, color: Colors.white),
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
                        _menuRow(context, Icons.account_balance_wallet_outlined, tr('profile.wallet'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WalletScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.card_giftcard, tr('profile.rewards'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RewardsScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.emoji_events_outlined, tr('profile.achievements'), () => showAppSnack(context, 'Achievements will appear here as you use Mizo Live.')),
                        const Divider(height: 1),
                        // Batch 6 (V1-F15): Rankings is OUT of the menu
                        // — it lives in the top row (trophy icon).
                        _menuRow(context, Icons.groups_outlined, tr('profile.agency'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AgencyScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.notifications_none_rounded, tr('profile.notifications'), onOpenNotifications),
                        const Divider(height: 1),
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
                  child: _MyPostsSection(onOpenFeed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PostsFeedScreen()))),
                ),
                const SizedBox(height: 14),
                // ---- My recent lives ----
                FadeSlideIn(
                  index: 4,
                  child: SurfaceCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: EmptyStateView(
                      icon: Icons.video_library_outlined,
                      title: 'No lives yet',
                      subtitle: 'Shows you host will appear here. Tap the centre button below to go live for the first time.',
                      iconSize: 52,
                      actionLabel: 'Go live now',
                      onAction: onGoLive,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FadeSlideIn(
                  index: 5,
                  child: Pressable(
                    onTap: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (dctx) => AlertDialog(
                          title: Text('${tr('auth.signOut')}?', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
                          content: Text('You will need to sign in again to go live or chat.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
                          actions: [
                            TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: Text(tr('auth.stay'), style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
                            TextButton(onPressed: () => Navigator.of(dctx).pop(true), child: Text('Sign out', style: ts(13.5, FontWeight.w800, AppColors.rose))),
                          ],
                        ),
                      );
                      if (confirm == true) onLogout();
                    },
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.rose.withValues(alpha: 0.35))),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.logout_rounded, size: 19, color: AppColors.rose),
                          const SizedBox(width: 8),
                          Text('Sign out', style: ts(14.5, FontWeight.w800, AppColors.rose)),
                        ],
                      ),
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

  /// Batch 4 (video): the plan prices sit with the Premium
  /// banner now — Boss asked what each plan gives, and the prices
  /// were only visible after opening the plans. Built from
  /// AppConfig.vipTiers, so the admin's prices show.
  String _premiumTiersLine() {
    final tiers = AppConfig.vipTiers;
    if (tiers.isEmpty) return 'Golden frames, badges & priority support';
    final parts = tiers.map((t) => '${t.name} ${AppConfig.money(t.priceRs)}').join(' • ');
    return '$parts /mo — frames, badges & priority support';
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
                for (final post in mine.take(5)) ...[
                  Pressable(
                    onTap: widget.onOpenFeed,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: post.path.isEmpty
                                  ? AnimatedCover(seed: post.authorName.codeUnits.fold<int>(0, (a, b) => a + b) % 12, watermark: post.isVideo ? '▶' : 'P')
                                  : Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        post.isRemoteMedia
                                            ? Image.network(post.path, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: AppColors.surfaceAlt))
                                            : Image.file(File(post.path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: AppColors.surfaceAlt)),
                                        if (post.isVideo) const Center(child: Icon(Icons.play_circle_fill_rounded, size: 24, color: Colors.white)),
                                      ],
                                    ),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(post.caption.isEmpty ? (post.isVideo ? 'My video' : 'My photo') : post.caption, style: ts(12.5, FontWeight.w700, AppColors.textPrimary), maxLines: 2, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 3),
                                Text('${post.likesCount} likes • ${post.commentsCount} comments • ${post.sharesCount} shares', style: ts(11, FontWeight.w600, AppColors.textMuted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
            ],
          ),
        );
      },
    );
  }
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
  // Batch 4 (video): Boss said "ye age bhi na pooche" — the age
  // field is gone. Gender stays (he did not ask to remove it).
  String? _gender = AppState.instance.gender;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _bio.dispose();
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
    setState(() => _saving = true);
    AppState.instance.updateProfile(name, handle, bio: _bio.text.trim(), gender: _gender);
    final r = await ApiService.updateProfile(name: name, handle: handle, bio: _bio.text.trim(), gender: _gender);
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
