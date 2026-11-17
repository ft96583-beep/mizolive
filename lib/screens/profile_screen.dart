import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import '../services/api_service.dart';
import '../services/local_files.dart';
import '../data/app_config.dart';
import 'agency_screen.dart';
import 'kyc_screen.dart';
import 'posts_feed_screen.dart';
import 'verification_screen.dart';
import 'host_center_screen.dart';
import 'wallet_screen.dart';
import 'premium_screen.dart';
import 'rewards_screen.dart';
import 'rankings_screen.dart';
import 'raffle_screen.dart';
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
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 112),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                                    Text(s.bio, style: ts(12, FontWeight.w500, AppColors.textSecondary, height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                                  ],
                                  const SizedBox(height: 7),
                                  Wrap(
                                    spacing: 7,
                                    runSpacing: 6,
                                    children: [
                                      // (Video issue #23: Wealth and
                                      // Charm level chips removed.)
                                      LevelChip(level: s.userLevel, fontSize: 10.5),
                                      // Batch 3 (video): gender + age
                                      // show on the profile once set.
                                      if (s.gender != null || s.age != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(999)),
                                          child: Text(
                                            [if (s.gender != null) s.gender!, if (s.age != null) '${s.age} yrs'].join(' • '),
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
                                Text(s.isPremium ? 'Premium perks are active on your account' : 'Golden frames, badges & priority support', style: ts(11.5, FontWeight.w500, AppColors.onMediaMuted)),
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
                // ---- VIP card (Batch 3) ----
                FadeSlideIn(
                  index: 2,
                  child: _vipCard(context, s),
                ),
                const SizedBox(height: 14),
                // ---- Host Center + Agency (video issue #23) ----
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
                        _menuRow(context, Icons.emoji_events_outlined, tr('profile.achievements'), () => showAppSnack(context, 'Achievements will appear here as you use Pak Live.')),
                        const Divider(height: 1),
                        _menuRow(context, Icons.leaderboard_outlined, tr('profile.rankings'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RankingsScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.groups_outlined, tr('profile.agency'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AgencyScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.notifications_none_rounded, tr('profile.notifications'), onOpenNotifications),
                        const Divider(height: 1),
                        _menuRow(context, Icons.badge_outlined, tr('profile.kyc'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KycScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.verified_outlined, tr('profile.blueTick'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VerificationScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.confirmation_number_outlined, tr('profile.raffle'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RaffleScreen()))),
                        const Divider(height: 1),
                        // Batch 3 — VidLive: visitors, shop, market,
                        // ID transfer.
                        _menuRow(context, Icons.visibility_outlined, '${tr('profile.visitors')} • ${s.visitorCount}', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VisitorsScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.storefront_outlined, tr('profile.shop'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ShopScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.store_outlined, tr('profile.market'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MarketScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.swap_horiz_rounded, tr('profile.idTransfer'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const IdTransferScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.photo_library_outlined, tr('profile.myPosts'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PostsFeedScreen()))),
                        const Divider(height: 1),
                        _menuRow(context, Icons.settings_outlined, tr('profile.settings'), onOpenSettings),
                      ],
                    ),
                  ),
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

  /// VIP card (Batch 3): the current VIP tier comes from the
  /// Premium plan (admin-managed tiers in AppConfig.vipTiers).
  /// No VIP yet = the next tier + a button to the plans.
  Widget _vipCard(BuildContext context, AppState s) {
    final tier = s.isPremium ? AppConfig.vipTierForPlanName(s.premiumPlanName) : null;
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen())),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.workspace_premium, size: 23, color: AppColors.premiumInk),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('vip.title'), style: ts(14.5, FontWeight.w900, AppColors.textPrimary)),
                  Text(
                    tier != null ? '${tr('vip.currentTier')} • ${tier.name}' : tr('vip.noVip'),
                    style: ts(11.5, FontWeight.w500, AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
              child: Text(tr('vip.viewPlans'), style: ts(12, FontWeight.w800, AppColors.primaryText)),
            ),
          ],
        ),
      ),
    );
  }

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

/// Edit profile: photo (from the gallery, cropped square),
/// display name, age, gender and bio. The username is locked
/// (video issue #21) and email is not shown here at all. The photo
/// is the user's own device picture — it applies instantly
/// everywhere (Home, Profile, rooms) and its path persists on the
/// device. Name/bio/age/gender also go through
/// ApiService.updateProfile so the backend stores them once
/// connected. (Batch 3 — video: only name + age changeable,
/// male/female shown on the profile.)
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _name = TextEditingController(text: AppState.instance.userName);
  late final TextEditingController _handle = TextEditingController(text: AppState.instance.userHandle);
  late final TextEditingController _bio = TextEditingController(text: AppState.instance.bio);
  // Batch 3 (video): age + gender. Both optional — empty age and
  // no chip selected mean "not set".
  late final TextEditingController _age = TextEditingController(text: AppState.instance.age?.toString() ?? '');
  String? _gender = AppState.instance.gender;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _bio.dispose();
    _age.dispose();
    super.dispose();
  }

  /// Photo pick + square crop (video issue #22): the user picks
  /// from the gallery, crops to a square, and the cropped photo
  /// becomes the avatar everywhere.
  Future<void> _pickPhoto() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 88);
      if (picked == null || !mounted) return;
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop photo',
            toolbarColor: AppColors.primary,
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: AppColors.primary,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
          ),
          IOSUiSettings(title: 'Crop photo', aspectRatioLockEnabled: true),
        ],
      );
      if (cropped == null || !mounted) return;
      // Batch 3: the cropped file lives in a temp cache dir that
      // Android can wipe — copy it into the app documents dir
      // FIRST, then persist the new path and only then rebuild.
      // The old code stored the cache path with a fire-and-forget
      // write: when the OS killed the app after picking, the photo
      // was gone and the restart landed on Login.
      final storedPath = await LocalFiles.copyToAppDir(File(cropped.path), LocalFiles.avatarFileName());
      if (!mounted) return;
      await AppState.instance.setAvatar(storedPath);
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
    // Batch 3 (video): age is optional; when given it must be a
    // sane number. Empty = not set.
    int? age;
    final ageText = _age.text.trim();
    if (ageText.isNotEmpty) {
      age = int.tryParse(ageText);
      if (age == null || age < 1 || age > 120) {
        showAppSnack(context, 'Please enter a valid age.');
        return;
      }
    }
    setState(() => _saving = true);
    AppState.instance.updateProfile(name, handle, bio: _bio.text.trim(), age: age, gender: _gender);
    final r = await ApiService.updateProfile(name: name, handle: handle, bio: _bio.text.trim(), age: age, gender: _gender);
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
                    // Batch 3 (video): only name + age changeable.
                    TextField(
                      controller: _age,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                      decoration: const InputDecoration(labelText: 'Age', helperText: 'Optional', prefixIcon: Icon(Icons.cake_outlined, size: 20)),
                    ),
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
