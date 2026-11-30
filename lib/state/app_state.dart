import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/app_config.dart';
import '../data/levels.dart';
import '../data/topup_request.dart';
import '../data/vidlive.dart';
import '../data/groups.dart';
import '../data/chat_request.dart';
import '../services/notification_service.dart';
import '../services/secure_store.dart';
import '../theme/app_theme.dart';

/// First-time live approval (Batch 2, system 2). The admin
/// approves a host's first live; afterwards the host goes live
/// directly (until an admin revokes).
enum LiveApprovalStatus { notRequested, pending, approved, rejected }

/// KYC verification (Batch 2, system 3). Withdrawal needs
/// `approved`; anything else blocks payout with a message.
enum KycStatus { none, pending, approved, rejected }

/// Blue-tick plan kind (Batch 2, system 5).
enum VerificationPlanKind { weekly, monthly, yearly, lifetime }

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
/// One hosted live session (Batch 7): title + start time.
class HostedLive {
  final String title;
  final int startedAtMs;
  const HostedLive({required this.title, required this.startedAtMs});
  Map<String, dynamic> toJson() => {'title': title, 'started_at_ms': startedAtMs};
  static HostedLive? fromJson(Map<String, dynamic> j) {
    final t = '${j['title'] ?? ''}';
    if (t.isEmpty) return null;
    return HostedLive(title: t, startedAtMs: (j['started_at_ms'] as num?)?.toInt() ?? 0);
  }
}

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  // Preference keys (device-local).
  static const _kAvatarPath = 'pl_avatar_path';
  static const _kGalleryAsked = 'pl_gallery_asked';
  static const _kWelcomeCreated = 'pl_welcome_created';
  static const _kBio = 'pl_user_bio';
  // Batch 3 — profile age + gender (video: only name + age
  // changeable, male/female shown on the profile).
  static const _kAge = 'pl_user_age';
  static const _kGender = 'pl_user_gender';
  // Batch 7 (Hamza video): profile links + privacy + call price
  // + hosted-lives list.
  static const _kWhatsapp = 'pl_user_whatsapp';
  static const _kFacebookUrl = 'pl_user_facebook_url';
  static const _kInstagramUrl = 'pl_user_instagram_url';
  static const _kYoutubeUrl = 'pl_user_youtube_url';
  static const _kPrivateAccount = 'pl_private_account';
  static const _kWarnNewMessage = 'pl_warn_new_message';
  static const _kCallPricePerMin = 'pl_call_price_per_min';
  static const _kHostedLives = 'pl_hosted_lives';
  static const _kReferredBy = 'pl_referred_by';
  // Batch 3 — manual top-up requests (pending admin verification).
  static const _kTopUpRequests = 'pl_topup_requests';
  static const _kModerators = 'pl_moderators';
  // Batch 8 (H-12 — Hamza video #6): per-moderator permissions
  // (kick / block / pick guest), stored as JSON {name: [perms]}.
  static const _kModPermissions = 'pl_moderator_permissions';
  // Batch 3 — VidLive (shop / market / ID transfer).
  static const _kOwnedShopItems = 'pl_owned_shop_items';
  static const _kEquippedFrame = 'pl_equipped_frame';
  static const _kMarketListings = 'pl_market_listings';
  static const _kReportedListings = 'pl_reported_listings';
  // Batch 5 — report reasons + chat requests + local chats + DOB.
  static const _kReportedReasons = 'pl_reported_reasons';
  static const _kChatRequests = 'pl_chat_requests';
  static const _kChatRequestsSeeded = 'pl_chat_requests_seeded';
  static const _kLocalChats = 'pl_local_chats';
  static const _kDob = 'pl_user_dob';
  // Batch 4B — coin-seller application + trade history + a photo
  // picked before Android killed the app (see setPendingAvatar).
  static const _kSellerApplication = 'pl_seller_application';
  // Batch 6 — agency-holder flag + Fans Club memberships.
  static const _kAgencyHolder = 'pl_agency_holder';
  static const _kFansClub = 'pl_fans_club_joined';
  static const _kTradeHistory = 'pl_trade_history';
  static const _kPendingAvatar = 'pl_pending_avatar';
  static const _kTransfers = 'pl_id_transfers';
  // Agency + payout wiring (2026-11-29): Settings toggles
  // persist in SharedPreferences (they used to be plain
  // setState and vanished when the screen closed).
  static const _kLiveAlerts = 'pl_settings_live_alerts';
  static const _kGiftAlerts = 'pl_settings_gift_alerts';
  static const _kMessageAlerts = 'pl_settings_message_alerts';
  static const _kShowOnline = 'pl_settings_show_online';
  static const _kDmFromAnyone = 'pl_settings_dm_from_anyone';
  static const _kDataSaver = 'pl_settings_data_saver';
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
  // Batch 3 — signed-in session (so a process kill / restart
  // lands the user back on Home, not on Login).
  static const _kSignedIn = 'pl_signed_in';
  // Batch 4 — profile identity persistence (video: the profile
  // reset to "New User" after a restart because name/handle/ID
  // were never saved) + one unique ID per account (video: every
  // account showed ML-10000) + chat groups.
  static const _kUserName = 'pl_user_name';
  static const _kUserHandle = 'pl_user_handle';
  static const _kUserId = 'pl_user_id';
  static const _kNextUserNo = 'pl_next_user_no';
  static const _kGroups = 'pl_groups';

  String userName = 'New User';
  String userHandle = '@newuser';
  String userId = 'ML-10000';
  /// Next free account number for unique IDs (Batch 4).
  int _nextUserNumber = 10001;
  String bio = '';
  // Batch 3 — profile age + gender (video). Both optional; unset
  // means not shown. Gender is one of 'Male' / 'Female' / 'Other'.
  int? age;
  String? gender;

  /// Date of birth (Batch 5 — the profile-setup page). Stored as
  /// an ISO date; age is computed from it. The 15+ gate lives on
  /// the setup page; existing accounts without a DOB are not gated.
  DateTime? dateOfBirth;

  int? get ageYears {
    final dob = dateOfBirth;
    if (dob == null) return age;
    final now = DateTime.now();
    var a = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) a--;
    return a;
  }

  void setDateOfBirth(DateTime dob) {
    dateOfBirth = dob;
    _persist((p) => p.setString(_kDob, dob.toIso8601String()));
    notifyListeners();
  }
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

  /// Lives this account actually hosted (Batch 7 — Hamza video):
  /// the Profile page lists these instead of the hardcoded
  /// "No lives yet" card. Titles only — no recordings.
  List<HostedLive> hostedLives = [];

  /// Profile links (Batch 7 — Hamza video): WhatsApp number is
  /// REQUIRED in Edit Profile; the three social URLs are optional
  /// and show tappably on the profile when set.
  String whatsappNumber = '';
  String facebookUrl = '';
  String instagramUrl = '';
  String youtubeUrl = '';

  /// Private account toggle (Batch 7 — Settings → Account).
  bool isPrivateAccount = false;

  /// Warn me when a stranger sends a message request (Batch 7 —
  /// the "warning" option in Settings → Account).
  bool warnOnNewMessage = false;

  /// This host's own per-minute call price in coins (Batch 7 —
  /// Hamza video: the host sets it). 0 = not set yet.
  int myCallPricePerMinCoins = 0;

  // --- Ranking counters (Batch 3) — real session totals used for
  // the "You" row on the Rankings screen. In-memory like the other
  // counters; the server owns the real leaderboard once connected.
  int totalCoinsSpent = 0;
  int totalDiamondsEarned = 0;

  // --- Referral (video issues #4, #5, #33) ---
  /// The referral code this account entered at registration (the
  /// inviter's code). Stored locally and sent with the register
  /// payload as `referral_code`; reward rules are admin-managed.
  String? referredBy;

  /// This account's own referral code (shown on Profile with a
  /// copy button). Derived from the user ID — stable, no server
  /// needed.
  String get myReferralCode => 'ML${userId.replaceAll(RegExp(r'[^0-9]'), '')}';


  // --- Manual top-up requests (Batch 3) ---
  /// Requests the user submitted (TID, numbers only, + required screenshot).
  /// They stay PENDING until the admin verifies the payment —
  /// coins are added only then. Persisted so a restart never
  /// loses a submitted request.
  List<TopUpRequest> pendingTopUps = [];

  void addTopUpRequest(TopUpRequest r) {
    pendingTopUps = [r, ...pendingTopUps];
    // Batch 14 — top-up requests carry the user's transaction
    // IDs: they live in secure storage (Keystore-encrypted),
    // never in plaintext SharedPreferences.
    unawaited(_persistTopUpsSecure());
    notifyListeners();
  }

  Future<void> _persistTopUpsSecure() async {
    await SecureLocalStore.write(_kTopUpRequests, jsonEncode(pendingTopUps.map((e) => e.toJson()).toList()));
  }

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
    moderatorPermissions.remove(name);
    _persist((p) async {
      await p.setStringList(_kModerators, moderators.toList());
      await p.setString(_kModPermissions, _encodeModPermissions());
    });
    notifyListeners();
  }

  /// Per-moderator permissions (Batch 8, H-12): 'kick' = can kick
  /// a user, 'block' = can block a user, 'pick' = can pick someone
  /// as a guest. Nothing is allowed by default — the host grants
  /// each permission explicitly.
  static const List<String> moderatorPermissionKeys = ['kick', 'block', 'pick'];
  final Map<String, Set<String>> moderatorPermissions = {};

  bool moderatorCan(String name, String perm) =>
      moderatorPermissions[name]?.contains(perm) ?? false;

  void setModeratorPermission(String name, String perm, bool allowed) {
    if (!moderatorPermissionKeys.contains(perm)) return;
    final set = moderatorPermissions.putIfAbsent(name, () => <String>{});
    if (allowed) {
      set.add(perm);
    } else {
      set.remove(perm);
    }
    _persist((p) => p.setString(_kModPermissions, _encodeModPermissions()));
    notifyListeners();
  }

  String _encodeModPermissions() => jsonEncode(
        moderatorPermissions.map((k, v) => MapEntry(k, v.toList())),
      );

  void _loadModPermissions(String? raw) {
    moderatorPermissions.clear();
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          if (v is List) {
            moderatorPermissions['$k'] = v
                .map((e) => '$e')
                .where((e) => moderatorPermissionKeys.contains(e))
                .toSet();
          }
        });
      }
    } catch (_) {}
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

  void recordLiveHosted({String? title}) {
    livesHosted++;
    hostedLives.insert(0, HostedLive(title: title ?? 'Live session', startedAtMs: DateTime.now().millisecondsSinceEpoch));
    if (hostedLives.length > 20) hostedLives = hostedLives.sublist(0, 20);
    _persist((p) => p.setString(_kHostedLives, jsonEncode(hostedLives.map((e) => e.toJson()).toList())));
    notifyListeners();
  }

  /// Batch 7 setters (Settings → Account / call price).
  void setPrivateAccount(bool v) {
    isPrivateAccount = v;
    _persist((p) => p.setBool(_kPrivateAccount, v));
    notifyListeners();
  }

  void setWarnOnNewMessage(bool v) {
    warnOnNewMessage = v;
    _persist((p) => p.setBool(_kWarnNewMessage, v));
    notifyListeners();
  }

  void setCallPricePerMin(int coins) {
    myCallPricePerMinCoins = coins < 0 ? 0 : coins;
    _persist((p) => p.setInt(_kCallPricePerMin, myCallPricePerMinCoins));
    notifyListeners();
  }

  // --- Settings toggles (2026-11-29) — persisted, never just
  // setState. Defaults match the old screen defaults.
  bool liveAlerts = true;
  bool giftAlerts = true;
  bool messageAlerts = true;
  bool showOnline = true;
  bool dmFromAnyone = false;
  bool dataSaver = false;

  void setLiveAlerts(bool v) {
    liveAlerts = v;
    _persist((p) => p.setBool(_kLiveAlerts, v));
    notifyListeners();
  }

  void setGiftAlerts(bool v) {
    giftAlerts = v;
    _persist((p) => p.setBool(_kGiftAlerts, v));
    notifyListeners();
  }

  void setMessageAlerts(bool v) {
    messageAlerts = v;
    _persist((p) => p.setBool(_kMessageAlerts, v));
    notifyListeners();
  }

  void setShowOnline(bool v) {
    showOnline = v;
    _persist((p) => p.setBool(_kShowOnline, v));
    notifyListeners();
  }

  void setDmFromAnyone(bool v) {
    dmFromAnyone = v;
    _persist((p) => p.setBool(_kDmFromAnyone, v));
    notifyListeners();
  }

  void setDataSaver(bool v) {
    dataSaver = v;
    _persist((p) => p.setBool(_kDataSaver, v));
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
      VerificationPlanKind.yearly => 'Yearly',
      VerificationPlanKind.lifetime => 'Lifetime',
      null => '',
    };
  }

  /// Days left on a Weekly/Monthly/Yearly tick (null for Lifetime / none).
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

  /// True once the pinned "Mizo Live Team" welcome conversation has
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
    totalCoinsSpent += amount;
    notifyListeners();
    return true;
  }

  void addCoins(int amount) {
    coins += amount;
    wealthXp += amount ~/ 2; // recharging grows wealth too, a bit slower
    notifyListeners();
  }

  // --- Batch 3 — VidLive -----------------------------------------

  /// People who visited this profile. DEMO seeds until the backend
  /// reports real visits.
  List<ProfileVisitor> visitors = const [
    ProfileVisitor(name: 'Ayesha Khan', handle: '@ayesha_live', visitedLabel: '2h ago'),
    ProfileVisitor(name: 'Bilal Ahmed', handle: '@bilal_rocks', visitedLabel: '5h ago'),
    ProfileVisitor(name: 'Sana Malik', handle: '@sana_m', visitedLabel: 'Yesterday'),
  ];

  int get visitorCount => visitors.length;

  /// Shop items this user owns (by ShopItem id).
  Set<String> ownedShopItemIds = {};

  /// The equipped frame's ShopItem id (null = no frame).
  String? equippedFrameId;

  /// Coin-market listings. DEMO seeds until the backend serves
  /// real ones; listings the user creates are persisted too.
  List<MarketListing> marketListings = const [
    MarketListing(id: 'demo-m1', sellerName: 'Coin Seller PK', sellerHandle: '@coins_pk', coins: 1000, priceRs: 550, paymentMethod: 'Easypaisa', badge: 'Official'),
    MarketListing(id: 'demo-m2', sellerName: 'Hassan Raza', sellerHandle: '@hassan_r', coins: 500, priceRs: 280, paymentMethod: 'JazzCash', badge: 'New'),
    MarketListing(id: 'demo-m3', sellerName: 'Fatima Noor', sellerHandle: '@fatima_n', coins: 5000, priceRs: 2600, paymentMethod: 'Easypaisa', badge: 'Old'),
  ];

  /// Listing ids the user reported (anti-cheating).
  Set<String> reportedListingIds = {};

  /// ID transfers this user sent (newest first).
  List<IdTransfer> transferHistory = [];

  /// Buys a shop item with coins. Returns false when already owned
  /// or when the balance is too low — nothing is faked.
  bool buyShopItem(ShopItem item) {
    if (ownedShopItemIds.contains(item.id)) return false;
    if (!spendCoins(item.priceCoins)) return false;
    ownedShopItemIds.add(item.id);
    _persist((p) => p.setStringList(_kOwnedShopItems, ownedShopItemIds.toList()));
    notifyListeners();
    return true;
  }

  /// Server-confirmed shop purchase (POST /shop/buy -> 201):
  /// the server already charged the coins and granted the item,
  /// so this only records ownership and applies the server's
  /// balance — it never deducts locally (that would charge
  /// twice). Call only after ApiService.buyShopItem succeeds.
  void applyServerShopPurchase(ShopItem item, {int? coins}) {
    ownedShopItemIds.add(item.id);
    _persist((p) => p.setStringList(_kOwnedShopItems, ownedShopItemIds.toList()));
    if (coins != null) {
      this.coins = coins;
    }
    notifyListeners();
  }

  /// Equips an owned frame (null = take the frame off).
  void equipFrame(String? itemId) {
    if (itemId != null && !ownedShopItemIds.contains(itemId)) return;
    equippedFrameId = itemId;
    if (itemId == null) {
      _persist((p) => p.remove(_kEquippedFrame));
    } else {
      _persist((p) => p.setString(_kEquippedFrame, itemId));
    }
    notifyListeners();
  }

  /// Posts the user's own market listing (local until the backend
  /// connects; the listing shows with no DEMO label).
  void addMarketListing({required int coins, required int priceRs, required String paymentMethod}) {
    final item = MarketListing(
      id: 'u-${DateTime.now().millisecondsSinceEpoch}',
      sellerName: userName,
      sellerHandle: userHandle,
      coins: coins,
      priceRs: priceRs,
      paymentMethod: paymentMethod,
      isDemo: false,
    );
    marketListings = [item, ...marketListings];
    _persist((p) => p.setString(_kMarketListings, jsonEncode(marketListings.map((m) => m.toJson()).toList())));
    notifyListeners();
  }

  /// Reasons users reported listings with (Batch 5 — the report
  /// sheet asks first). Listing id → reason text.
  Map<String, String> reportedListingReasons = {};

  /// Reports a listing (anti-cheating) with the user's reason.
  /// The report is stored on the device; the admin reviews it
  /// once the backend connects (POST /market/reports).
  void reportListing(String id, {String reason = 'No reason given'}) {
    reportedListingIds.add(id);
    reportedListingReasons[id] = reason;
    _persist((p) async {
      await p.setStringList(_kReportedListings, reportedListingIds.toList());
      await p.setString(_kReportedReasons, jsonEncode(reportedListingReasons));
    });
    notifyListeners();
  }

  // --- Chat message requests (Batch 5) ---------------------------

  /// Message requests, newest first. Persisted; the backend owns
  /// them once messaging connects (POST /chats/requests).
  List<ChatRequest> chatRequests = [];

  /// The request (if any) between this user and [peerId].
  ChatRequest? requestForPeer(String peerId) {
    for (final r in chatRequests) {
      if (r.peerId == peerId) return r;
    }
    return null;
  }

  /// True when [peerId] is a friend: an accepted request. (The Pak
  /// Live Team system account never reaches a ChatScreen — MainShell
  /// routes it to SystemChatScreen — so it needs no special case.)
  bool isFriend(String peerId) {
    final r = requestForPeer(peerId);
    return r != null && r.status == ChatRequestStatus.accepted;
  }

  List<ChatRequest> get pendingIncomingRequests =>
      chatRequests.where((r) => !r.outgoing && r.status == ChatRequestStatus.pending).toList();

  /// Sends the ONE message a stranger gets before approval: it is
  /// stored as a pending outgoing request and the composer locks
  /// until the recipient accepts.
  void sendChatRequest({required String peerId, required String peerName, required String peerUsername, required String message}) {
    if (requestForPeer(peerId) != null) return;
    chatRequests = [
      ChatRequest(
        id: 'cr_${DateTime.now().millisecondsSinceEpoch}',
        peerId: peerId,
        peerName: peerName,
        peerUsername: peerUsername,
        message: message,
        outgoing: true,
        status: ChatRequestStatus.pending,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
      ...chatRequests,
    ];
    _persistChatRequests();
    notifyListeners();
  }

  void acceptChatRequest(String id) {
    final i = chatRequests.indexWhere((r) => r.id == id);
    if (i < 0) return;
    final req = chatRequests[i];
    chatRequests[i] = req.withStatus(ChatRequestStatus.accepted);
    _persistChatRequests();
    // Fix 5: carry the request's opening message into the thread —
    // the preview text the user saw must be the first message.
    if (!req.outgoing && req.message.trim().isNotEmpty && localMessagesFor(req.peerId).isEmpty) {
      addLocalChatMessage(req.peerId, LocalChatMessage(text: req.message, mine: false, createdAtMs: req.createdAtMs));
    }
    notifyListeners();
  }

  void rejectChatRequest(String id) {
    final i = chatRequests.indexWhere((r) => r.id == id);
    if (i < 0) return;
    chatRequests[i] = chatRequests[i].withStatus(ChatRequestStatus.rejected);
    _persistChatRequests();
    notifyListeners();
  }

  /// Ids of requests that came from the server (GET
  /// /chats/requests). Only those go through the server
  /// accept/reject endpoints; device-local requests (incl. the
  /// DEMO seed) are decided on-device only.
  final Set<String> _serverRequestIds = {};

  bool isServerChatRequest(String id) => _serverRequestIds.contains(id);

  /// Replaces the local queue with the server's pending requests
  /// (incoming + outgoing). Used when the backend is connected;
  /// the DEMO seed disappears from the list (it is not a real
  /// request). Persists so the last server list survives a
  /// reload before the next fetch.
  void replaceChatRequests(List<ChatRequest> server) {
    final merged = [...server];
    merged.sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    chatRequests = merged;
    _serverRequestIds
      ..clear()
      ..addAll(merged.map((r) => r.id));
    _persistChatRequests();
    notifyListeners();
  }

  void _persistChatRequests() {
    _persist((p) => p.setString(_kChatRequests, jsonEncode(chatRequests.map((e) => e.toJson()).toList())));
  }

  /// Device-local messages of accepted conversations (Batch 5).
  /// Messaging is not connected yet, so accepted chats store their
  /// messages on this device — the chat screen says so.
  Map<String, List<LocalChatMessage>> localChatMessages = {};

  List<LocalChatMessage> localMessagesFor(String peerId) => localChatMessages[peerId] ?? const [];

  void addLocalChatMessage(String peerId, LocalChatMessage m) {
    final list = [...localMessagesFor(peerId), m];
    localChatMessages[peerId] = list;
    _persist((p) => p.setString(_kLocalChats, jsonEncode(localChatMessages.map((k, v) => MapEntry(k, v.map((e) => e.toJson()).toList())))));
    notifyListeners();
  }

  /// Visitors is a paid-plan feature (Batch 5 — Boss). Free
  /// accounts see the lock screen; the admin decides per plan.
  bool get canViewVisitors {
    if (!isPremium) return false;
    final tier = AppConfig.vipTierForPlanName(premiumPlanName);
    if (tier == null) return false;
    return AppConfig.planHasFeature(tier.id, 'visitors');
  }

  /// Coin-seller application (Batch 4B, Boss): a user may apply
  /// to sell coins only from Level 10. 'none' | 'pending' |
  /// 'approved'. The admin approves once the backend connects.
  String sellerApplicationStatus = 'none';

  /// True when the admin approved this account as an official
  /// coin seller (Batch 6: ID Transfer + Coin transfer gates).
  bool get isApprovedCoinSeller => sellerApplicationStatus == 'approved';

  /// True when this account HOLDS an agency (Batch 6, V1-F12:
  /// ID Transfer is only for agency holders / official sellers).
  /// Set by the backend (GET /users/me -> is_agency_holder) once
  /// connected; demo default false — nobody can claim it locally.
  bool isAgencyHolder = false;

  void setAgencyHolder(bool value) {
    if (isAgencyHolder == value) return;
    isAgencyHolder = value;
    _persist((p) => p.setBool(_kAgencyHolder, value));
    notifyListeners();
  }

  /// ID Transfer is available only to agency holders and official
  /// coin sellers — never to every user (Batch 6, V1-F12).
  bool get canUseIdTransfer => isAgencyHolder || isApprovedCoinSeller;

  /// Fans Club memberships (Batch 6, V1-F7): host ids this user
  /// joined (10 coins each, paid through spendCoins). Persisted.
  final Set<String> fansClubJoined = {};

  bool isFansClubMember(String hostId) => fansClubJoined.contains(hostId);

  /// Joins a host's Fans Club for 10 coins. Returns false when
  /// the balance is too low — nothing is charged then.
  bool joinFansClub(String hostId) {
    if (fansClubJoined.contains(hostId)) return true;
    if (!spendCoins(10)) return false;
    fansClubJoined.add(hostId);
    _persist((p) => p.setStringList(_kFansClub, fansClubJoined.toList()));
    notifyListeners();
    return true;
  }

  bool get canApplyForSeller => userLevel >= 10;

  void applyForSeller() {
    if (!canApplyForSeller || sellerApplicationStatus != 'none') return;
    sellerApplicationStatus = 'pending';
    _persist((p) => p.setString(_kSellerApplication, 'pending'));
    notifyListeners();
  }

  /// Sets the seller-application status from the server
  /// (POST /market/seller-applications -> 201 'pending'; the
  /// admin's approve/reject arrives via /users/me or a fresh
  /// application check). The old local-only applyForSeller
  /// stays as the offline path.
  void applySellerApplication(String status) {
    if (sellerApplicationStatus == status) return;
    sellerApplicationStatus = status;
    _persist((p) => p.setString(_kSellerApplication, status));
    notifyListeners();
  }

  /// Completed coin trades (Batch 4B): empty until real trading
  /// lands — the Market screen shows an honest empty state.
  List<TradeRecord> tradeHistory = [];

  void addTrade({required String sellerName, required int coins, required int priceRs}) {
    tradeHistory = [
      TradeRecord(
        id: 't-${DateTime.now().millisecondsSinceEpoch}',
        sellerName: sellerName,
        coins: coins,
        priceRs: priceRs,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
      ...tradeHistory,
    ];
    _persist((p) => p.setString(_kTradeHistory, jsonEncode(tradeHistory.map((t) => t.toJson()).toList())));
    notifyListeners();
  }

  /// Sends coins to another user by ID / username. Returns an
  /// error message, or null on success. The admin can switch ID
  /// transfer off; the balance is really deducted and the transfer
  /// is recorded in the history.
  String? sendIdTransfer({required String recipient, required int amountCoins}) {
    if (!AppConfig.idTransferEnabled) return 'ID transfer is turned off by the admin.';
    final to = recipient.trim();
    if (to.isEmpty) return 'Please enter the recipient ID or username.';
    final clean = to.toLowerCase().replaceFirst('@', '');
    final self = userHandle.toLowerCase().replaceFirst('@', '');
    if (clean == self || to == userId) return 'You cannot send coins to yourself.';
    if (amountCoins <= 0) return 'Please enter an amount greater than 0.';
    if (amountCoins > coins) return 'Not enough coins — recharge first.';
    if (!spendCoins(amountCoins)) return 'Not enough coins — recharge first.';
    transferHistory = [
      IdTransfer(id: 't-${DateTime.now().millisecondsSinceEpoch}', recipient: to, amountCoins: amountCoins, createdAtMs: DateTime.now().millisecondsSinceEpoch),
      ...transferHistory,
    ];
    _persist((p) => p.setString(_kTransfers, jsonEncode(transferHistory.map((t) => t.toJson()).toList())));
    notifyListeners();
    return null;
  }

  // --- Batch 4 — chat groups ------------------------------------
  /// Groups created on this device (video: "groups wala option
  /// rakho"). They live here until the backend owns groups; the
  /// members are usernames the user typed in, and messages are
  /// stored on the device.
  List<GroupChat> groups = [];

  GroupChat createGroup({required String name, required List<String> members}) {
    final g = GroupChat(
      id: 'g-${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      members: members,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      messages: [],
    );
    groups = [g, ...groups];
    _persistGroups();
    notifyListeners();
    return g;
  }

  /// Appends a message the user sent in a group (own messages
  /// only, until the backend delivers other members' messages).
  void addGroupMessage(String groupId, String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final i = groups.indexWhere((g) => g.id == groupId);
    if (i < 0) return;
    groups[i].messages.add(GroupMessage(
      id: 'm-${DateTime.now().millisecondsSinceEpoch}',
      sender: userName,
      text: clean,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    ));
    _persistGroups();
    notifyListeners();
  }

  void _persistGroups() {
    _persist((p) => p.setString(_kGroups, jsonEncode(groups.map((g) => g.toJson()).toList())));
  }

  /// A photo picked before Android killed the app (Batch 4B):
  /// the picked file is copied to the app dir FIRST and its path
  /// is remembered, so the next launch can still apply it
  /// (main() recovery) instead of the photo just vanishing.
  String? pendingAvatarPath;

  void setPendingAvatar(String path) {
    pendingAvatarPath = path;
    _persist((p) => p.setString(_kPendingAvatar, path));
  }

  void clearPendingAvatar() {
    pendingAvatarPath = null;
    _persist((p) => p.remove(_kPendingAvatar));
  }

  void addDiamonds(int amount) {
    diamonds += amount;
    charmXp += amount; // receiving value grows your Charm Level
    totalDiamondsEarned += amount;
    notifyListeners();
  }

  void activatePremium(String planName) {
    isPremium = true;
    premiumPlanName = planName;
    notifyListeners();
  }

  void updateProfile(String name, String handle, {String? bio, int? age, String? gender, String? whatsappNumber, String? facebookUrl, String? instagramUrl, String? youtubeUrl}) {
    userName = name;
    userHandle = handle;
    // Batch 4: the identity itself is persisted now — a restart
    // used to drop the name/handle back to "New User" (video).
    _persist((p) async {
      await p.setString(_kUserName, name);
      await p.setString(_kUserHandle, handle);
    });
    if (bio != null) {
      this.bio = bio;
      _persist((p) => p.setString(_kBio, bio));
    }
    // Batch 3: age + gender are optional profile fields — a null
    // here means "not changed", so an old value survives a save
    // that only edits the name or bio.
    if (age != null) {
      this.age = age;
      _persist((p) => p.setInt(_kAge, age));
    }
    if (gender != null) {
      this.gender = gender;
      _persist((p) => p.setString(_kGender, gender));
    }
    // Batch 7: WhatsApp (required) + social URLs (optional).
    // A null here means "not changed", like the other fields.
    if (whatsappNumber != null) {
      this.whatsappNumber = whatsappNumber;
      _persist((p) => p.setString(_kWhatsapp, whatsappNumber));
    }
    if (facebookUrl != null) {
      this.facebookUrl = facebookUrl;
      _persist((p) => p.setString(_kFacebookUrl, facebookUrl));
    }
    if (instagramUrl != null) {
      this.instagramUrl = instagramUrl;
      _persist((p) => p.setString(_kInstagramUrl, instagramUrl));
    }
    if (youtubeUrl != null) {
      this.youtubeUrl = youtubeUrl;
      _persist((p) => p.setString(_kYoutubeUrl, youtubeUrl));
    }
    notifyListeners();
  }

  /// Sets (or clears) the local gallery avatar and persists the path.
  /// Batch 3: the persist is AWAITED before the caller rebuilds —
  /// the old fire-and-forget write could be lost when the OS killed
  /// the app right after picking (photo "disappeared").
  Future<void> setAvatar(String? path) async {
    avatarPath = path;
    await _persist((p) async {
      if (path == null) {
        await p.remove(_kAvatarPath);
      } else {
        await p.setString(_kAvatarPath, path);
      }
    });
    notifyListeners();
  }

  /// True once the user has signed in (login or register). Survives
  /// restarts: a killed process reopens on Home, not Login.
  bool isSignedIn = false;

  Future<void> markSignedIn() async {
    isSignedIn = true;
    await _persist((p) => p.setBool(_kSignedIn, true));
    notifyListeners();
  }

  Future<void> clearSignedIn() async {
    isSignedIn = false;
    await _persist((p) => p.remove(_kSignedIn));
    notifyListeners();
  }

  /// Applies the theme mode: swaps the active palette and notifies
  /// (MizoLiveApp rebuilds MaterialApp). The SYSTEM owns the choice
  /// (Batch 3 — Boss: system wala), so nothing is persisted here.
  void setDarkMode(bool value) {
    if (darkMode == value) return;
    darkMode = value;
    AppColors.usePalette(value ? AppPalette.dark : AppPalette.light);
    notifyListeners();
  }

  void markGalleryAsked() {
    galleryAsked = true;
    _persist((p) => p.setBool(_kGalleryAsked, true));
  }

  /// Called by the register flow after OTP verification succeeds.
  /// Stores the referral code entered at registration (if any).
  /// (Batch 5 correction — Boss: the RAFFLE system is removed;
  /// referral stays.)
  void completeRegistration({String? referredByCode}) {
    isNewAccount = true;
    // Batch 4 — one unique ID per account (video: Fsusv, FAIZAN
    // and New User all showed ML-10000, so referral/ID
    // transfer could not tell users apart). The counter persists,
    // so a number is never handed out twice on this device.
    // Fix 3: EVERY registration takes a fresh number. The old
    // guard (`if userId == 'ML-10000'`) only fired once per
    // device — the 5-pass user test (2026-11-18) proved it: three
    // accounts registered on one device ALL got ML-10001.
    // completeRegistration runs only from the register flow (after
    // OTP), never on login or app start, so existing users keep
    // their ID — only a brand-new registration draws a new one.
    userId = 'ML-$_nextUserNumber';
    _nextUserNumber++;
    final assignedId = userId;
    final nextNo = _nextUserNumber;
    _persist((p) async {
      await p.setString(_kUserId, assignedId);
      await p.setInt(_kNextUserNo, nextNo);
    });
    if (referredByCode != null && referredByCode.trim().isNotEmpty) {
      referredBy = referredByCode.trim();
      _persist((p) => p.setString(_kReferredBy, referredBy!));
      // Batch 3 (video): a referral code entry gives a reward —
      // the admin-set amount; 0 while the admin has not set one.
      final reward = AppConfig.referralRewardCoins;
      if (reward > 0) addCoins(reward);
    }
    createWelcomeThread();
    NotificationService.instance.add(
      title: 'Welcome to Mizo Live!',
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
      // Batch 3 (Boss: system wala): the app follows the phone's
      // system theme — dark phone = dark app, light phone = light
      // app. The saved dark preference (if any) is ignored; the
      // system owns it, and changes are picked up live.
      darkMode = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
      AppColors.usePalette(darkMode ? AppPalette.dark : AppPalette.light);
      isSignedIn = prefs.getBool(_kSignedIn) ?? false;
      // Batch 4: the saved identity (name/handle/ID) and the
      // next free account number.
      userName = prefs.getString(_kUserName) ?? 'New User';
      userHandle = prefs.getString(_kUserHandle) ?? '@newuser';
      userId = prefs.getString(_kUserId) ?? 'ML-10000';
      _nextUserNumber = prefs.getInt(_kNextUserNo) ?? 10001;
      avatarPath = prefs.getString(_kAvatarPath);
      pendingAvatarPath = prefs.getString(_kPendingAvatar);
      galleryAsked = prefs.getBool(_kGalleryAsked) ?? false;
      hasWelcomeThread = prefs.getBool(_kWelcomeCreated) ?? false;
      bio = prefs.getString(_kBio) ?? '';
      age = prefs.getInt(_kAge);
      gender = prefs.getString(_kGender);
      // Batch 7: profile links + privacy + call price + lives.
      whatsappNumber = prefs.getString(_kWhatsapp) ?? '';
      facebookUrl = prefs.getString(_kFacebookUrl) ?? '';
      instagramUrl = prefs.getString(_kInstagramUrl) ?? '';
      youtubeUrl = prefs.getString(_kYoutubeUrl) ?? '';
      isPrivateAccount = prefs.getBool(_kPrivateAccount) ?? false;
      warnOnNewMessage = prefs.getBool(_kWarnNewMessage) ?? false;
      // Agency + payout wiring (2026-11-29): Settings toggles.
      liveAlerts = prefs.getBool(_kLiveAlerts) ?? true;
      giftAlerts = prefs.getBool(_kGiftAlerts) ?? true;
      messageAlerts = prefs.getBool(_kMessageAlerts) ?? true;
      showOnline = prefs.getBool(_kShowOnline) ?? true;
      dmFromAnyone = prefs.getBool(_kDmFromAnyone) ?? false;
      dataSaver = prefs.getBool(_kDataSaver) ?? false;
      myCallPricePerMinCoins = prefs.getInt(_kCallPricePerMin) ?? 0;
      final livesRaw = prefs.getString(_kHostedLives);
      if (livesRaw != null && livesRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(livesRaw);
          if (decoded is List) {
            hostedLives = decoded.whereType<Map>().map((m) => HostedLive.fromJson(m.cast<String, dynamic>())).whereType<HostedLive>().toList();
            livesHosted = hostedLives.length;
          }
        } catch (_) {
          hostedLives = [];
        }
      }
      referredBy = prefs.getString(_kReferredBy);
      final dobRaw = prefs.getString(_kDob);
      dateOfBirth = dobRaw == null ? null : DateTime.tryParse(dobRaw);
      // Batch 14 — top-up requests (transaction IDs) live in
      // secure storage now. One-time migration: an old plaintext
      // SharedPreferences copy is read once, moved to secure
      // storage, then deleted from prefs.
      final topUpsRaw = await SecureLocalStore.read(_kTopUpRequests) ?? prefs.getString(_kTopUpRequests);
      if (topUpsRaw != null && topUpsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(topUpsRaw);
          if (decoded is List) {
            pendingTopUps = decoded.whereType<Map>().map((m) => TopUpRequest.fromJson(m.cast<String, dynamic>())).whereType<TopUpRequest>().toList();
          }
        } catch (_) {
          pendingTopUps = [];
        }
        await _persistTopUpsSecure();
        await prefs.remove(_kTopUpRequests);
      }
      moderators
        ..clear()
        ..addAll(prefs.getStringList(_kModerators) ?? const []);
      _loadModPermissions(prefs.getString(_kModPermissions));
      // Batch 3 — VidLive: owned shop items, equipped frame,
      // market listings, reports and transfer history.
      ownedShopItemIds = (prefs.getStringList(_kOwnedShopItems) ?? const []).toSet();
      equippedFrameId = prefs.getString(_kEquippedFrame);
      final marketRaw = prefs.getString(_kMarketListings);
      if (marketRaw != null && marketRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(marketRaw);
          if (decoded is List) {
            marketListings = decoded.whereType<Map>().map((m) => MarketListing.fromJson(m.cast<String, dynamic>())).toList();
          }
        } catch (_) {}
      }
      reportedListingIds = (prefs.getStringList(_kReportedListings) ?? const []).toSet();
      // Batch 5 — report reasons.
      final reasonsRaw = prefs.getString(_kReportedReasons);
      if (reasonsRaw != null && reasonsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(reasonsRaw);
          if (decoded is Map) {
            reportedListingReasons = decoded.map((k, v) => MapEntry('$k', '$v'));
          }
        } catch (_) {}
      }
      // Batch 5 — chat requests + device-local chat messages.
      final reqRaw = prefs.getString(_kChatRequests);
      if (reqRaw != null && reqRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(reqRaw);
          if (decoded is List) {
            chatRequests = decoded.whereType<Map>().map((m) => ChatRequest.fromJson(m.cast<String, dynamic>())).whereType<ChatRequest>().toList();
          }
        } catch (_) {}
      }
      // One DEMO incoming request so the Accept/Reject flow can be
      // tried on the phone (labelled DEMO in the UI). Seeded once.
      if ((prefs.getBool(_kChatRequestsSeeded) ?? false) == false) {
        chatRequests = [
          const ChatRequest(
            id: 'cr_demo_ayesha',
            peerId: 'host_ayesha',
            peerName: 'Ayesha Khan',
            peerUsername: '@ayesha_live',
            message: 'Hi! I saw your profile and wanted to say hello.',
            outgoing: false,
            status: ChatRequestStatus.pending,
            createdAtMs: 0,
            isDemo: true,
          ),
          ...chatRequests,
        ];
        _persist((p) async {
          await p.setString(_kChatRequests, jsonEncode(chatRequests.map((e) => e.toJson()).toList()));
          await p.setBool(_kChatRequestsSeeded, true);
        });
      }
      final chatsRaw = prefs.getString(_kLocalChats);
      if (chatsRaw != null && chatsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(chatsRaw);
          if (decoded is Map) {
            localChatMessages = decoded.map((k, v) {
              final list = (v is List) ? v.whereType<Map>().map((m) => LocalChatMessage.fromJson(m.cast<String, dynamic>())).whereType<LocalChatMessage>().toList() : const <LocalChatMessage>[];
              return MapEntry('$k', list);
            });
          }
        } catch (_) {}
      }
      // Batch 4B: seller application + trade history.
      sellerApplicationStatus = prefs.getString(_kSellerApplication) ?? 'none';
      // Batch 6: agency-holder flag + Fans Club memberships.
      isAgencyHolder = prefs.getBool(_kAgencyHolder) ?? false;
      fansClubJoined
        ..clear()
        ..addAll(prefs.getStringList(_kFansClub) ?? const <String>[]);
      final tradesRaw = prefs.getString(_kTradeHistory);
      if (tradesRaw != null && tradesRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(tradesRaw);
          if (decoded is List) {
            tradeHistory = decoded.whereType<Map>().map((m) => TradeRecord.fromJson(m.cast<String, dynamic>())).whereType<TradeRecord>().toList();
          }
        } catch (_) {}
      }
      final transfersRaw = prefs.getString(_kTransfers);
      if (transfersRaw != null && transfersRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(transfersRaw);
          if (decoded is List) {
            transferHistory = decoded.whereType<Map>().map((m) => IdTransfer.fromJson(m.cast<String, dynamic>())).toList();
          }
        } catch (_) {}
      }
      // Batch 4: chat groups.
      final groupsRaw = prefs.getString(_kGroups);
      if (groupsRaw != null && groupsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(groupsRaw);
          if (decoded is List) {
            groups = decoded.whereType<Map>().map((m) => GroupChat.fromJson(m.cast<String, dynamic>())).whereType<GroupChat>().toList();
          }
        } catch (_) {}
      }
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

  /// Batch 12 — remote config re-applied (reconnect auto-sync):
  /// /config dobara fetch ho kar AppConfig mein lag gaya; har
  /// listener ko rebuild karo taake naya logo / banners / prices /
  /// gifts / payment methods foran dikhen — app restart nahi
  /// chahiye. AppConfig ke fields static hain, is liye sirf ye
  /// notify unhein dobara parhne par majboor karta hai.
  void refreshRemoteConfig() => notifyListeners();

  /// Marks Premium active with the plan the server confirmed.
  void applyServerPremium(String planName) {
    isPremium = true;
    premiumPlanName = planName;
    notifyListeners();
  }

  /// Applies profile fields the server returned for this account.
  void applyServerProfile({String? name, String? handle, String? id, int? level, int? age, String? gender}) {
    if (name != null && name.isNotEmpty) userName = name;
    if (handle != null && handle.isNotEmpty) userHandle = handle;
    if (id != null && id.isNotEmpty) userId = id;
    // Batch 4: server-applied identity persists too.
    _persist((p) async {
      await p.setString(_kUserName, userName);
      await p.setString(_kUserHandle, userHandle);
      await p.setString(_kUserId, userId);
    });
    if (level != null) userLevel = level;
    if (age != null) this.age = age;
    if (gender != null && gender.isNotEmpty) this.gender = gender;
    notifyListeners();
  }
}
