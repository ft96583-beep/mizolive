import 'package:flutter/foundation.dart';import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/app_config.dart';
import '../data/levels.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';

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
