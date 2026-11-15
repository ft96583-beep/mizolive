import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/app_config.dart';
import '../data/levels.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';

/// First-time live approval (Batch 2, system 2). The admin
/// approves a host's first live; afterwards the host goes live
/// directly (until an admin revokes).
enum LiveApprovalStatus { notRequested, pending, approved, rejected }

/// KYC verification (Batch 2, system 3). Withdrawal needs
/// `approved`; anything else blocks payout with a message.
enum KycStatus { none, pending, approved, rejected }

/// Blue-tick plan kind (Batch 2, system 5).
enum VerificationPlanKind { weekly, monthly, lifetime }

/// App-wide session/wallet store (no state package — a single
/// ChangeNotifier is enough at this stage), fed by ApiService.
///
/// IMPORTANT — no fake success: balances and Premium status change
/// ONLY from server-confirmed responses (see [applyServerWallet]
/// and [applyServerPremium]). The mutation helpers below exist so
/// the API layer can apply what the server confirmed, and so the
/// level/reward math stays unit-testable. UI code must never call
/// them to simulate a payment, recharge, gift or grant.
///
/// A fresh account starts at zero everywhere: balances, followers
/// and level XP are earned (or granted by the backend), never
/// pre-filled with sample numbers.
///
/// Device-local preferences (dark mode, avatar photo, one-time
/// prompts, the welcome conversation flag) persist through
/// shared_preferences — they are the user's own device data, not
/// server state.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  // Preference keys (device-local).
  static const _kDarkMode = 'pl_dark_mode';
  static const _kAvatarPath = 'pl_avatar_path';
  static const _kGalleryAsked = 'pl_gallery_asked';
  static const _kWelcomeCreated = 'pl_welcome_created';
  static const _kBio = 'pl_user_bio';
  static const _kReferredBy = 'pl_referred_by';
  static const _kModerators = 'pl_moderators';
  // Batch 2 (live approval / KYC / blue tick) — device-local
  // demo state until the backend owns it.
  static const _kLiveApproval = 'pl_live_approval';
  static const _kLiveEtaText = 'pl_live_eta_text';
  static const _kLiveEtaAt = 'pl_live_eta_at';
  static const _kLiveRejectReason = 'pl_live_reject_reason';
  static const _kKycStatus = 'pl_kyc_status';
  static const _kKycReason = 'pl_kyc_reason';
  static const _kKycCnicLast4 = 'pl_kyc_cnic_last4';
  static const _kVerifPlan = 'pl_verif_plan';
  static const _kVerifExpires = 'pl_verif_expires';
  static const _kVerifAdmin = 'pl_verif_admin';
  static const _kVerifRequested = 'pl_verif_requested';
  // Batch 2, system 6 — language.
  static const _kLanguage = 'pl_language_code';

  String userName = 'New User';
  String userHandle = '@newuser';
  String userId = 'PL-10000';
  String bio = '';
  int userSeed = 2;
  int userLevel = 1;

  /// Local profile photo chosen from the gallery (file path on this
  /// device). Null = the gradient initial avatar is shown.
  String? avatarPath;

  int coins = 0;
  int diamonds = 0;
  int followers = 0;
  int following = 0;

  // --- Level tracks (see data/levels.dart for the math) ---
  int wealthXp = 0; // Wealth Level 1
  int charmXp = 0; // Charm Level 1
  LevelInfo get wealth => levelInfoFor(wealthXp);
  LevelInfo get charm => levelInfoFor(charmXp);

  // --- Activity counters (daily tasks read these) ---
  int giftsSentCount = 0;
  int roomsWatched = 0;
  int livesHosted = 0;

  // --- Referral (video issues #4, #5, #33) ---
  /// The referral code this account entered at registration (the
  /// inviter's code). Stored locally and sent with the register
  /// payload as `referral_code`; reward rules are admin-managed.
  String? referredBy;

  /// This account's own referral code (shown on Profile with a
  /// copy button). Derived from the user ID — stable, no server
  /// needed.
  String get myReferralCode => 'PL${userId.replaceAll(RegExp(r'[^0-9]'), '')}';

  /// Host-appointed moderators for this user's rooms (video issue
  /// #19). Local list; the admin panel manages moderators server-
  /// side once connected.
  final Set<String> moderators = {};

  void addModerator(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return;
    moderators.add(clean);
    _persist((p) => p.setStringList(_kModerators, moderators.toList()));
    notifyListeners();
  }

  void removeModerator(String name) {
    moderators.remove(name);
    _persist((p) => p.setStringList(_kModerators, moderators.toList()));
    notifyListeners();
  }

  // --- Daily check-in ---
  /// Check-in rewards live in AppConfig (admin-managed, issue #24).
  static List<int> get checkInRewards => AppConfig.checkInRewards;
  int checkInStreak = 0;
  int lastCheckInDayKey = -1;
  int lastStreakDayKey = -1;

  static int dayKeyOf(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  bool get canCheckInToday => lastCheckInDayKey != dayKeyOf(DateTime.now());

  /// Claims today's check-in. Returns the coins granted (0 if already
  /// claimed today). The streak continues when yesterday was the last
  /// streak day, otherwise it restarts at day 1.
  int claimCheckIn([DateTime? when]) {
    final now = when ?? DateTime.now();
    final today = dayKeyOf(now);
    if (lastCheckInDayKey == today) return 0;
    final yesterday = dayKeyOf(now.subtract(const Duration(days: 1)));
    checkInStreak = (lastStreakDayKey == yesterday) ? checkInStreak + 1 : 1;
    lastStreakDayKey = today;
    lastCheckInDayKey = today;
    final reward = checkInRewards[(checkInStreak - 1) % checkInRewards.length];
    coins += reward;
    wealthXp += reward;
    notifyListeners();
    return reward;
  }

  // --- Daily tasks ---
  final Set<String> claimedTaskIds = {};

  bool taskClaimed(String id) => claimedTaskIds.contains(id);

  /// Marks a task claimed and pays out [reward] coins. Returns false
  /// when the task was already claimed.
  bool claimTask(String id, int reward) {
    if (claimedTaskIds.contains(id)) return false;
    claimedTaskIds.add(id);
    coins += reward;
    wealthXp += reward;
    notifyListeners();
    return true;
  }

  void recordGiftSent(int qty) {
    giftsSentCount += qty;
    notifyListeners();
  }

  void recordRoomWatched() {
    roomsWatched++;
  }

  void recordLiveHosted() {
    livesHosted++;
    notifyListeners();
  }

  bool isPremium = false;
  String premiumPlanName = '';

  // --- Live approval (Batch 2, system 2) ---
  /// First-time live approval. `notRequested` until the host asks;
  /// `approved` lets Go Live open the room directly.
  LiveApprovalStatus liveApprovalStatus = LiveApprovalStatus.notRequested;

  /// Admin-set ETA text shown while pending, e.g. "Aapki live
  /// kal shaam 6 bajay tak on ho jayegi". Null = the admin has
  /// not set a time yet (demo mode: no admin exists yet).
  String? liveApprovalEtaText;

  /// Admin-set ETA as a timestamp (server field `eta_at`).
  DateTime? liveApprovalEtaAt;

  /// Admin's reason when the request was rejected.
  String? liveApprovalRejectReason;

  /// Server apply point (ApiService) — and the only way tests
  /// simulate an approved host. The app never approves itself.
  void applyLiveApproval({required LiveApprovalStatus status, String? etaText, DateTime? etaAt, String? reason}) {
    liveApprovalStatus = status;
    if (etaText != null) liveApprovalEtaText = etaText;
    if (etaAt != null) liveApprovalEtaAt = etaAt;
    if (reason != null) liveApprovalRejectReason = reason;
    _persist((p) async {
      await p.setString(_kLiveApproval, status.name);
      if (liveApprovalEtaText != null) await p.setString(_kLiveEtaText, liveApprovalEtaText!);
      if (liveApprovalEtaAt != null) await p.setInt(_kLiveEtaAt, liveApprovalEtaAt!.millisecondsSinceEpoch);
      if (liveApprovalRejectReason != null) await p.setString(_kLiveRejectReason, liveApprovalRejectReason!);
    });
    notifyListeners();
  }

  // --- KYC (Batch 2, system 3) ---
  /// KYC state. Withdrawal is allowed ONLY when `approved`.
  KycStatus kycStatus = KycStatus.none;

  /// Admin's reason when KYC was rejected.
  String? kycRejectReason;

  /// Last 4 digits of the submitted CNIC (the full number is
  /// never stored on the device — it goes to the server only).
  String? kycCnicLast4;

  /// Masked CNIC for display, e.g. "•••• •••• 1234".
  String get kycCnicMasked => kycCnicLast4 == null ? '' : '•••• •••• $kycCnicLast4';

  /// Server apply point (ApiService) for KYC decisions.
  void applyKyc({required KycStatus status, String? reason, String? cnicLast4}) {
    kycStatus = status;
    if (reason != null) kycRejectReason = reason;
    if (cnicLast4 != null) kycCnicLast4 = cnicLast4;
    _persist((p) async {
      await p.setString(_kKycStatus, status.name);
      if (kycRejectReason != null) await p.setString(_kKycReason, kycRejectReason!);
      if (kycCnicLast4 != null) await p.setString(_kKycCnicLast4, kycCnicLast4!);
    });
    notifyListeners();
  }

  // --- Blue-tick verification (Batch 2, system 5) ---
  /// Active verification plan, or null when not verified.
  VerificationPlanKind? verificationPlan;

  /// When a Weekly/Monthly tick expires. Null for Lifetime.
  DateTime? verificationExpiresAt;

  /// True when the tick was granted by an admin (not bought).
  /// An admin can revoke an admin-granted tick.
  bool verificationGrantedByAdmin = false;

  /// True when the user asked the admin for a tick (grant request
  /// recorded; the grant itself arrives from the admin/backend).
  bool verificationRequested = false;

  /// True when the blue tick is currently shown. Weekly/Monthly
  /// ticks stop showing the moment they expire; Lifetime never
  /// expires. (Expiry is a pure read — the stored plan is cleared
  /// by [checkVerificationExpiry], called at startup.)
  bool get isVerified {
    if (verificationPlan == null) return false;
    if (verificationPlan == VerificationPlanKind.lifetime) return true;
    final exp = verificationExpiresAt;
    return exp != null && exp.isAfter(DateTime.now());
  }

  /// Human label of the active plan, or '' when not verified.
  String get verificationLabel {
    return switch (verificationPlan) {
      VerificationPlanKind.weekly => 'Weekly',
      VerificationPlanKind.monthly => 'Monthly',
      VerificationPlanKind.lifetime => 'Lifetime',
      null => '',
    };
  }

  /// Days left on a Weekly/Monthly tick (null for Lifetime / none).
  int? get verificationDaysLeft {
    final exp = verificationExpiresAt;
    if (verificationPlan == null || verificationPlan == VerificationPlanKind.lifetime || exp == null) return null;
    return exp.difference(DateTime.now()).inDays;
  }

  /// Clears an expired Weekly/Monthly tick (called at startup and
  /// whenever the verification screen opens). The user sees a
  /// renew prompt instead of a tick afterwards.
  void checkVerificationExpiry() {
    if (verificationPlan != null && verificationPlan != VerificationPlanKind.lifetime && !isVerified) {
      verificationPlan = null;
      verificationExpiresAt = null;
      verificationGrantedByAdmin = false;
      _persist((p) async {
        await p.remove(_kVerifPlan);
        await p.remove(_kVerifExpires);
        await p.setBool(_kVerifAdmin, false);
      });
      notifyListeners();
    }
  }

  /// Server apply point (ApiService) for verification grants /
  /// purchases. The app never grants itself a tick.
  void applyVerification({VerificationPlanKind? plan, DateTime? expiresAt, bool grantedByAdmin = false}) {
    verificationPlan = plan;
    verificationExpiresAt = expiresAt;
    verificationGrantedByAdmin = grantedByAdmin;
    _persist((p) async {
      if (plan == null) {
        await p.remove(_kVerifPlan);
        await p.remove(_kVerifExpires);
      } else {
        await p.setString(_kVerifPlan, plan.name);
        if (expiresAt != null) {
          await p.setInt(_kVerifExpires, expiresAt.millisecondsSinceEpoch);
        } else {
          await p.remove(_kVerifExpires);
        }
      }
      await p.setBool(_kVerifAdmin, grantedByAdmin);
    });
    notifyListeners();
  }

  /// Records that the user asked the admin for a tick.
  void setVerificationRequested(bool value) {
    verificationRequested = value;
    _persist((p) => p.setBool(_kVerifRequested, value));
    notifyListeners();
  }

  // --- Language (Batch 2, system 6) ---
  /// Active language code (default 'en'). The full list lives in
  /// localization.dart (AppLanguages); the admin can narrow the
  /// offered list via AppConfig.supportedLocales.
  String languageCode = 'en';

  Locale get appLocale => Locale(languageCode);

  /// Applies a language immediately (no restart): persists the
  /// choice and notifies — MaterialApp rebuilds with the new
  /// locale and every `tr()` call re-reads it. Unknown codes
  /// fall back to English inside `tr()`.
  void setLanguage(String code) {
    final clean = code.trim().toLowerCase();
    if (clean.isEmpty || clean == languageCode) return;
    languageCode = clean;
    _persist((p) => p.setString(_kLanguage, clean));
    notifyListeners();
  }

  // --- Theme ---
  bool darkMode = false;

  // --- One-time device prompts & the welcome conversation ---
  bool galleryAsked = false;

  /// True once the pinned "Pak Live Team" welcome conversation has
  /// been created for this account (registration creates it; the
  /// flag persists so it survives restarts).
  bool hasWelcomeThread = false;

  /// True for an account that registered during THIS session —
  /// drives the one-time welcome creation when the shell opens.
  bool isNewAccount = false;

  final Set<String> followedHostIds = {};
  final Set<String> likedRoomIds = {};

  bool isFollowingHost(String id) => followedHostIds.contains(id);

  void toggleFollow(String hostId) {
    if (followedHostIds.contains(hostId)) {
      followedHostIds.remove(hostId);
      if (following > 0) following--;
    } else {
      followedHostIds.add(hostId);
      following++;
    }
    notifyListeners();
  }

  bool spendCoins(int amount) {
    if (coins < amount) return false;
    coins -= amount;
    wealthXp += amount; // spending grows your Wealth Level
    notifyListeners();
    return true;
  }

  void addCoins(int amount) {
    coins += amount;
    wealthXp += amount ~/ 2; // recharging grows wealth too, a bit slower
    notifyListeners();
  }

  void addDiamonds(int amount) {
    diamonds += amount;
    charmXp += amount; // receiving value grows your Charm Level
    notifyListeners();
  }

  void activatePremium(String planName) {
    isPremium = true;
    premiumPlanName = planName;
    notifyListeners();
  }

  void updateProfile(String name, String handle, {String? bio}) {
    userName = name;
    userHandle = handle;
    if (bio != null) {
      this.bio = bio;
      _persist((p) => p.setString(_kBio, bio));
    }
    notifyListeners();
  }

  /// Sets (or clears) the local gallery avatar and persists the path.
  void setAvatar(String? path) {
    avatarPath = path;
    _persist((p) async {
      if (path == null) {
        await p.remove(_kAvatarPath);
      } else {
        await p.setString(_kAvatarPath, path);
      }
    });
    notifyListeners();
  }

  /// Applies the theme mode: swaps the active palette, persists the
  /// choice and notifies (PakLiveApp rebuilds MaterialApp).
  void setDarkMode(bool value) {
    if (darkMode == value) return;
    darkMode = value;
    AppColors.usePalette(value ? AppPalette.dark : AppPalette.light);
    _persist((p) => p.setBool(_kDarkMode, value));
    notifyListeners();
  }

  void markGalleryAsked() {
    galleryAsked = true;
    _persist((p) => p.setBool(_kGalleryAsked, true));
  }

  /// Called by the register flow after OTP verification succeeds.
  /// Stores the referral code entered at registration (if any).
  void completeRegistration({String? referredByCode}) {
    isNewAccount = true;
    if (referredByCode != null && referredByCode.trim().isNotEmpty) {
      referredBy = referredByCode.trim();
      _persist((p) => p.setString(_kReferredBy, referredBy!));
    }
    createWelcomeThread();
    NotificationService.instance.add(
      title: 'Welcome to Pak Live!',
      body: 'Your account is ready. Tap the round green button to go live, or explore shows on Home.',
      icon: Icons.waving_hand_outlined,
      color: AppColors.primary,
    );
  }

  /// Creates the pinned welcome conversation exactly once.
  void createWelcomeThread() {
    if (hasWelcomeThread) return;
    hasWelcomeThread = true;
    _persist((p) => p.setBool(_kWelcomeCreated, true));
    notifyListeners();
  }

  void resetSession() {
    isPremium = false;
    premiumPlanName = '';
    isNewAccount = false;
    notifyListeners();
  }

  // --- Persistence ------------------------------------------------

  Future<void> _persist(Future<void> Function(SharedPreferences) write) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await write(prefs);
    } catch (_) {
      // Preferences are best-effort device data; a storage hiccup
      // must never break the session.
    }
  }

  /// Loads device-local preferences at startup (before runApp) and
  /// applies the saved palette. Safe to call in tests with mocked
  /// SharedPreferences.
  Future<void> loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      darkMode = prefs.getBool(_kDarkMode) ?? false;
      AppColors.usePalette(darkMode ? AppPalette.dark : AppPalette.light);
      avatarPath = prefs.getString(_kAvatarPath);
      galleryAsked = prefs.getBool(_kGalleryAsked) ?? false;
      hasWelcomeThread = prefs.getBool(_kWelcomeCreated) ?? false;
      bio = prefs.getString(_kBio) ?? '';
      referredBy = prefs.getString(_kReferredBy);
      moderators
        ..clear()
        ..addAll(prefs.getStringList(_kModerators) ?? const []);
      // Batch 2 — live approval / KYC / blue tick.
      final liveRaw = prefs.getString(_kLiveApproval);
      if (liveRaw != null) {
        liveApprovalStatus = LiveApprovalStatus.values.firstWhere(
          (e) => e.name == liveRaw,
          orElse: () => LiveApprovalStatus.notRequested,
        );
      }
      liveApprovalEtaText = prefs.getString(_kLiveEtaText);
      final etaMs = prefs.getInt(_kLiveEtaAt);
      if (etaMs != null) liveApprovalEtaAt = DateTime.fromMillisecondsSinceEpoch(etaMs);
      liveApprovalRejectReason = prefs.getString(_kLiveRejectReason);
      final kycRaw = prefs.getString(_kKycStatus);
      if (kycRaw != null) {
        kycStatus = KycStatus.values.firstWhere(
          (e) => e.name == kycRaw,
          orElse: () => KycStatus.none,
        );
      }
      kycRejectReason = prefs.getString(_kKycReason);
      kycCnicLast4 = prefs.getString(_kKycCnicLast4);
      final verifRaw = prefs.getString(_kVerifPlan);
      if (verifRaw != null) {
        verificationPlan = VerificationPlanKind.values.firstWhere(
          (e) => e.name == verifRaw,
          orElse: () => VerificationPlanKind.weekly,
        );
      }
      final expMs = prefs.getInt(_kVerifExpires);
      if (expMs != null) verificationExpiresAt = DateTime.fromMillisecondsSinceEpoch(expMs);
      verificationGrantedByAdmin = prefs.getBool(_kVerifAdmin) ?? false;
      verificationRequested = prefs.getBool(_kVerifRequested) ?? false;
      // Batch 2, system 6 — language (default English).
      final langRaw = prefs.getString(_kLanguage);
      if (langRaw != null && langRaw.trim().isNotEmpty) languageCode = langRaw.trim().toLowerCase();
      checkVerificationExpiry();
    } catch (_) {
      // Defaults stay in place.
    }
  }

  // --- Server-confirmed application points ---------------------
  // The API layer calls these AFTER the backend confirms a wallet
  // balance, a Premium subscription or a profile. Nothing else in
  // the app may change balances or Premium status.

  /// Sets the wallet to the exact balances the server reported.
  void applyServerWallet({int? coins, int? diamonds}) {
    if (coins != null) this.coins = coins;
    if (diamonds != null) this.diamonds = diamonds;
    notifyListeners();
  }

  /// Marks Premium active with the plan the server confirmed.
  void applyServerPremium(String planName) {
    isPremium = true;
    premiumPlanName = planName;
    notifyListeners();
  }

  /// Applies profile fields the server returned for this account.
  void applyServerProfile({String? name, String? handle, String? id, int? level}) {
    if (name != null && name.isNotEmpty) userName = name;
    if (handle != null && handle.isNotEmpty) userHandle = handle;
    if (id != null && id.isNotEmpty) userId = id;
    if (level != null) userLevel = level;
    notifyListeners();
  }
}
