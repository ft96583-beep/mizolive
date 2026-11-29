import 'package:flutter/material.dart';

import '../services/certificate_pinning.dart';
import 'catalog.dart';
import 'vidlive.dart';

/// One blue-tick verification plan (Batch 2, system 5).
/// `durationDays: -1` = Lifetime, never expires.
class VerificationPlanOption {
  final String id;
  final String label;
  final int priceRs;
  final int durationDays;
  const VerificationPlanOption({required this.id, required this.label, required this.priceRs, required this.durationDays});

  bool get isLifetime => durationDays < 0;

  String get durationText => isLifetime ? 'Never expires' : durationDays == 1 ? '1 day' : '$durationDays days';

  static VerificationPlanOption? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final label = '${j['label'] ?? ''}'.trim();
    final price = (j['price_rs'] as num?)?.toInt() ?? (j['priceRs'] as num?)?.toInt();
    final days = (j['duration_days'] as num?)?.toInt() ?? (j['durationDays'] as num?)?.toInt();
    if (id.isEmpty || label.isEmpty || price == null || days == null) return null;
    return VerificationPlanOption(id: id, label: label, priceRs: price, durationDays: days);
  }

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'price_rs': priceRs, 'duration_days': durationDays};
}

/// One cash-out payout method (Batch 7 — Hamza video).
class PayoutMethod {
  final String id;
  final String name;
  final String kind; // 'wallet' | 'bank'
  final String accountLabel;
  final String brandColor; // hex, no '#'
  final String logoAsset;
  const PayoutMethod({required this.id, required this.name, required this.kind, required this.accountLabel, required this.brandColor, required this.logoAsset});

  /// Admin shape from GET /config -> `payout_methods`:
  /// {id, name, kind ('wallet' | 'bank'), account_label,
  /// brand_color, logo_asset}. Unknown kinds fall back to
  /// 'wallet'; a missing brand/logo still parses (the screen
  /// draws a letter chip instead).
  static PayoutMethod? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final kind = '${j['kind'] ?? 'wallet'}'.trim().toLowerCase();
    return PayoutMethod(
      id: id,
      name: name,
      kind: kind == 'bank' ? 'bank' : 'wallet',
      accountLabel: '${j['account_label'] ?? j['accountLabel'] ?? 'Account number'}'.trim(),
      brandColor: '${j['brand_color'] ?? j['brandColor'] ?? '475569'}'.trim(),
      logoAsset: '${j['logo_asset'] ?? j['logoAsset'] ?? 'assets/brand/bank.png'}'.trim(),
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'kind': kind, 'account_label': accountLabel, 'brand_color': brandColor, 'logo_asset': logoAsset};
}

/// One manual payment method (Batch 3). The admin sets the 5
/// accounts via GET /config -> `payment_methods` — the app NEVER
/// hard-codes account numbers or invents methods. `qrImageUrl` is
/// the payment QR the user scans; `instructions` is the text shown
/// on the instructions page. Empty list = no methods set yet.
class PaymentMethod {
  final String id;
  final String name;
  final String accountLabel;
  final String accountNumber;

  /// Account holder name shown under the number (Batch 6, V4-F1).
  /// Empty = the admin has not set one yet.
  final String accountHolder;

  /// Per-payment limits in rupees (Batch 6, V4-F1). 0 = not set
  /// by the admin (no limit shown). The user must send an amount
  /// inside these limits — otherwise the payment is not accepted.
  final int minRs;
  final int maxRs;
  final String qrImageUrl;
  final String instructions;
  const PaymentMethod({required this.id, required this.name, this.accountLabel = 'Account number', this.accountNumber = '', this.accountHolder = '', this.minRs = 0, this.maxRs = 0, this.qrImageUrl = '', this.instructions = ''});

  static PaymentMethod? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    String str(Object? v) => v is String ? v.trim() : '';
    int numOr(Object? v) => v is num ? v.toInt() : 0;
    return PaymentMethod(
      id: id,
      name: name,
      accountLabel: str(j['account_label']).isEmpty ? 'Account number' : str(j['account_label']),
      accountNumber: str(j['account_number']),
      accountHolder: str(j['account_holder']),
      minRs: numOr(j['min_rs'] ?? j['minRs']),
      maxRs: numOr(j['max_rs'] ?? j['maxRs']),
      qrImageUrl: str(j['qr_image_url']).isEmpty ? str(j['qrImageUrl']) : str(j['qr_image_url']),
      instructions: str(j['instructions']),
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'account_label': accountLabel, 'account_number': accountNumber, 'account_holder': accountHolder, 'min_rs': minRs, 'max_rs': maxRs, 'qr_image_url': qrImageUrl, 'instructions': instructions};

  /// 'Rs 100 – Rs 100,000' / 'Min Rs 100' / 'Max Rs 100,000' /
  /// '' when the admin set no limits.
  String get limitsLine {
    if (minRs > 0 && maxRs > 0) return 'Min ${AppConfig.money(minRs)} – Max ${AppConfig.money(maxRs)}';
    if (minRs > 0) return 'Min ${AppConfig.money(minRs)}';
    if (maxRs > 0) return 'Max ${AppConfig.money(maxRs)}';
    return '';
  }
}

/// One VIP tier (Batch 3). The VIP system is the Premium Club
/// plans (Silver / Gold / Diamond) as admin-managed tiers — the
/// app reads them from GET /config -> `vip_tiers`; the local list
/// below is the default until the admin changes it.
/// One blue-tick plan (Batch 5). The kind is a plain string so
/// AppConfig never imports AppState (no import cycle); screens map
/// it to VerificationPlanKind by name.
class BlueTickPlan {
  final String kind; // 'weekly' | 'monthly' | 'yearly' | 'lifetime'
  final int priceRs;
  const BlueTickPlan({required this.kind, required this.priceRs});

  String get label => switch (kind) {
        'weekly' => 'Weekly',
        'monthly' => 'Monthly',
        'yearly' => 'Yearly',
        'lifetime' => 'Lifetime',
        _ => kind,
      };

  /// How long the tick lasts once the admin confirms payment.
  /// Null = never expires (Lifetime).
  Duration? get duration => switch (kind) {
        'weekly' => const Duration(days: 7),
        'monthly' => const Duration(days: 30),
        'yearly' => const Duration(days: 365),
        _ => null,
      };
}

class VipTier {
  final String id;
  final String name;
  final int priceRs;
  final String period;
  final List<String> perks;
  const VipTier({required this.id, required this.name, required this.priceRs, this.period = '/month', this.perks = const []});

  static VipTier? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    final price = (j['price_rs'] as num?)?.toInt() ?? (j['priceRs'] as num?)?.toInt();
    if (id.isEmpty || name.isEmpty || price == null) return null;
    final perks = (j['perks'] is List) ? (j['perks'] as List).map((e) => '$e').toList() : const <String>[];
    return VipTier(id: id, name: name, priceRs: price, period: '${j['period'] ?? '/month'}', perks: perks);
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'price_rs': priceRs, 'period': period, 'perks': perks};
}

/// One agency (Batch 3 — video): the admin-managed agency list.
/// Shown on the Agency screen with its unique code, owner and
/// WhatsApp number; a user applies with the code. The admin adds
/// agencies via GET /config -> `agencies`.
class AgencyInfo {
  final String id;
  final String name;
  final String owner;
  final String whatsapp;
  final String code;
  const AgencyInfo({required this.id, required this.name, this.owner = '', this.whatsapp = '', required this.code});

  static AgencyInfo? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    final code = '${j['code'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty || code.isEmpty) return null;
    return AgencyInfo(
      id: id,
      name: name,
      owner: '${j['owner'] ?? ''}'.trim(),
      whatsapp: '${j['whatsapp'] ?? ''}'.trim(),
      code: code,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'owner': owner, 'whatsapp': whatsapp, 'code': code};
}

/// One shop item (Batch 3 — VidLive shop). Frames, entry banners,
/// chat bubbles and pets. Prices are coins; `durationDays: -1` =
/// Permanent (frames/banners/bubbles) or Lifetime (pets). The admin
/// manages the catalogue via GET /config -> `shop_items`; the list
/// below is the built-in default (the Baby Fire Dragon's 100,000
/// coins VIP price is from the VidLive reference video).
class ShopItem {
  final String id;
  final String name;
  final String kind; // 'frame' | 'banner' | 'bubble' | 'pet'
  final int priceCoins;
  final int durationDays;
  final String icon;
  final List<String> colors;
  final bool isVip;
  final String description;
  final String voiceLine;
  const ShopItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.priceCoins,
    this.durationDays = -1,
    this.icon = 'gift',
    this.colors = const [],
    this.isVip = false,
    this.description = '',
    this.voiceLine = '',
  });

  static ShopItem? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    final kind = '${j['kind'] ?? ''}'.trim().toLowerCase();
    final price = (j['price_coins'] as num?)?.toInt() ?? (j['priceCoins'] as num?)?.toInt();
    if (id.isEmpty || name.isEmpty || kind.isEmpty || price == null) return null;
    final colors = (j['colors'] is List) ? (j['colors'] as List).map((e) => '$e').toList() : const <String>[];
    return ShopItem(
      id: id,
      name: name,
      kind: kind,
      priceCoins: price,
      durationDays: (j['duration_days'] as num?)?.toInt() ?? (j['durationDays'] as num?)?.toInt() ?? -1,
      icon: '${j['icon'] ?? 'gift'}',
      colors: colors,
      isVip: j['is_vip'] == true || j['isVip'] == true,
      description: '${j['description'] ?? ''}',
      voiceLine: '${j['voice_line'] ?? j['voiceLine'] ?? ''}',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'price_coins': priceCoins,
        'duration_days': durationDays,
        'icon': icon,
        'colors': colors,
        'is_vip': isVip,
        'description': description,
        'voice_line': voiceLine,
      };

  /// Gradient colours for the item's art (hex strings parsed the
  /// same way as gift colours; fallback = the Mizo Live green).
  List<Color> get gradientColors {
    final cols = colors.map(AppConfig._colorFromHex).whereType<Color>().toList();
    if (cols.isEmpty) return const [Color(0xFF0B7A5C), Color(0xFF0FA47A)];
    if (cols.length == 1) return [cols.first, cols.first];
    return cols;
  }

  /// '7 days' / '30 days' / 'Permanent' (frames, banners, bubbles)
  /// or 'Lifetime' (pets) for `durationDays: -1`.
  String get durationText {
    if (durationDays < 0) return kind == 'pet' ? 'Lifetime' : 'Permanent';
    if (durationDays == 1) return '1 day';
    return '$durationDays days';
  }
}

/// One admin-set gift (Batch 3). The admin panel adds gifts via
/// GET /config -> `gifts`; each gift is a name, a coin price, an
/// icon name (mapped to a built-in icon) and/or a remote artwork
/// URL (PNG/JPG/SVG). Empty catalog = the built-in gifts.
class GiftOption {
  final String id;
  final String name;
  final int coins;
  final String icon;
  final List<String> colors;
  final String tier;
  final String? imageUrl;
  const GiftOption({required this.id, required this.name, required this.coins, this.icon = 'gift', this.colors = const [], this.tier = 'classic', this.imageUrl});

  static GiftOption? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    final coins = (j['coins'] as num?)?.toInt();
    if (id.isEmpty || name.isEmpty || coins == null) return null;
    final colors = (j['colors'] is List) ? (j['colors'] as List).map((e) => '$e').toList() : const <String>[];
    final img = j['image_url'] ?? j['imageUrl'];
    return GiftOption(
      id: id,
      name: name,
      coins: coins,
      icon: '${j['icon'] ?? 'gift'}',
      colors: colors,
      tier: '${j['tier'] ?? 'classic'}',
      imageUrl: img is String && img.trim().isNotEmpty ? img.trim() : null,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'coins': coins, 'icon': icon, 'colors': colors, 'tier': tier, if (imageUrl != null) 'image_url': imageUrl};
}

/// One admin-set entry banner (Batch 3). Shown as a preview strip
/// on the Premium screen; the admin panel owns the real store.
class EntryBanner {
  final String id;
  final String name;
  final String imageUrl;
  const EntryBanner({required this.id, required this.name, this.imageUrl = ''});

  static EntryBanner? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final img = j['image_url'] ?? j['imageUrl'];
    return EntryBanner(id: id, name: name, imageUrl: img is String ? img.trim() : '');
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'image_url': imageUrl};
}

/// One admin-set Home banner (Batch 6). Shown on Home in place
/// of the Premium Club card; tapping it opens its target page.
class HomeBanner {
  final String id;
  final String title;
  final String subtitle;
  final String imageUrl;
  final String target; // 'premium' | 'notifications' | 'posts' | 'discover' | 'shop' | 'market' | ''
  const HomeBanner({required this.id, required this.title, this.subtitle = '', this.imageUrl = '', this.target = ''});

  static HomeBanner? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}'.trim();
    final title = '${j['title'] ?? ''}'.trim();
    if (id.isEmpty || title.isEmpty) return null;
    String str(Object? v) => v is String ? v.trim() : '';
    return HomeBanner(
      id: id,
      title: title,
      subtitle: str(j['subtitle']),
      imageUrl: str(j['image_url']).isEmpty ? str(j['imageUrl']) : str(j['image_url']),
      target: str(j['target']),
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'subtitle': subtitle, 'image_url': imageUrl, 'target': target};
}

/// One level → seats band (GET /config -> `levels_seats`).
class LevelSeatBand {
  final int minLevel;
  final int maxLevel;
  final int seats;
  const LevelSeatBand({required this.minLevel, required this.maxLevel, required this.seats});

  static LevelSeatBand? fromJson(Map<String, dynamic> j) {
    final min = (j['min_level'] as num?)?.toInt() ?? (j['minLevel'] as num?)?.toInt();
    final max = (j['max_level'] as num?)?.toInt() ?? (j['maxLevel'] as num?)?.toInt();
    final seats = (j['seats'] as num?)?.toInt();
    if (min == null || max == null || seats == null || seats <= 0) return null;
    return LevelSeatBand(minLevel: min, maxLevel: max, seats: seats);
  }
}

/// Admin-manageable app configuration.
///
/// The values below are the LOCAL defaults. When the backend is
/// connected, [ApiService.getAppConfig] replaces them with the
/// server's values — the admin panel (ADMIN-PANEL-SPEC.md) owns
/// these numbers, the app never hard-codes business rules.
///
/// No money is ever granted from here: reward amounts are only
/// the *advertised* values; the server decides every grant.
class AppConfig {
  AppConfig._();

  // ---------------------------------------------------------------
  // Audio-room guest seats (video issue #12)
  // ---------------------------------------------------------------

  /// Seat-count options offered when starting an audio room.
  /// Batch 6 (V1-F20): 16- and 32-seat rooms added.
  static List<int> audioSeatOptions = [2, 4, 6, 8, 16, 32];

  /// Default seat count for a new audio room.
  static const int defaultAudioSeats = 8;

  // ---------------------------------------------------------------
  // Live goal bar (2026-11-29, Boss-approved)
  // ---------------------------------------------------------------

  /// Live goal feature on/off (GET /config ->
  /// `live_goal_enabled`). When off, Go Live shows no goal
  /// picker and the room shows no goal bar.
  static bool liveGoalEnabled = true;

  /// Admin cap for a host-set goal target, in diamonds
  /// (GET /config -> `live_goal_max_diamonds`). A custom target
  /// above this is clamped, never sent as-is.
  static int liveGoalMaxDiamonds = 10000;

  /// Preset goal targets offered at Go Live
  /// (GET /config -> `live_goal_default_targets`).
  static List<int> liveGoalDefaultTargets = [100, 500, 1000];

  /// One level → seats band from GET /config -> `levels_seats`:
  /// {min_level, max_level, seats}. Empty = the built-in bands
  /// in [seatsForLevel] (the server seed matches them).
  static List<LevelSeatBand> levelSeatBands = [];

  /// Seats a host may open, by host level. The admin's
  /// `levels_seats` bands win when the server sent any;
  /// otherwise the built-in bands below (identical to the
  /// server seed: 1–9 → 2, 10–19 → 4, 20–29 → 8, 30–39 → 16,
  /// 40+ → 32).
  static int seatsForLevel(int level) {
    for (final b in levelSeatBands) {
      if (level >= b.minLevel && level <= b.maxLevel) return b.seats;
    }
    if (level >= 40) return 32;
    if (level >= 30) return 16;
    if (level >= 20) return 8;
    if (level >= 10) return 4;
    return 2;
  }

  // ---------------------------------------------------------------
  // Rewards (video issue #24) — amounts + terms, admin-managed.
  // ---------------------------------------------------------------

  /// Daily check-in coin rewards, day 1..7.
  static List<int> checkInRewards = [10, 20, 30, 50, 80, 120, 300];

  /// Daily-task coin rewards by task id.
  static Map<String, int> taskRewards = {
    'watch3': 30,
    'gift1': 25,
    'host1': 50,
    'follow2': 20,
  };

  /// Rewards terms & conditions (shown on the Rewards screen).
  static String rewardsTerms =
      'Rewards are granted by the server after each claim — the app never adds coins on its own. '
      'Check-in streaks grow through the week and reset if a day is missed. '
      'Each daily task can be claimed once per day. '
      'Fake activity, duplicate accounts or abuse can lead to reward removal and account action.';

  // ---------------------------------------------------------------
  // Currency (Batch 3 — video).
  // ---------------------------------------------------------------

  /// Currency label shown before every price (default 'Rs'). The
  /// admin sets it via /config `currency` (e.g. 'Rs', 'PKR', '$').
  /// Prices themselves stay in the admin's currency.
  static String currency = 'Rs';

  /// Formats an amount with the admin-set currency label.
  static String money(int amountRs) {
    // Fix 6: group thousands — Rs 2,499, not Rs 2499.
    final s = amountRs.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '$currency ${buf.toString()}';
  }

  /// Coins a new user gets for entering a referral code at
  /// registration (video: "referral code entry gives a reward").
  /// Default 0 = OFF until the admin sets an amount — the app
  /// never invents a reward value.
  static int referralRewardCoins = 0;

  // ---------------------------------------------------------------
  // Blue-tick plans + plan features (Batch 5 — Boss: the blue tick
  // is paid, and the ADMIN decides which plan gets which feature).
  // ---------------------------------------------------------------

  /// Blue-tick plans (admin-set prices via /config
  /// `blue_tick_plans`). Defaults are placeholders the admin can
  /// change from the panel — the app never invents a price the
  /// admin cannot see or change.
  static List<BlueTickPlan> blueTickPlans = const [
    BlueTickPlan(kind: 'weekly', priceRs: 99),
    BlueTickPlan(kind: 'monthly', priceRs: 299),
    BlueTickPlan(kind: 'yearly', priceRs: 2499),
    BlueTickPlan(kind: 'lifetime', priceRs: 4999),
  ];

  /// Plan id → feature keys the admin gives that plan (Batch 5).
  /// Feature keys today: 'visitors'. The admin sets this via
  /// /config `plan_features`; defaults give every paid tier the
  /// Visitors feature, free gets none.
  static Map<String, List<String>> planFeatures = {
    'vip-silver': ['visitors'],
    'vip-gold': ['visitors'],
    'vip-diamond': ['visitors'],
  };

  static bool planHasFeature(String planId, String feature) =>
      (planFeatures[planId] ?? const []).contains(feature);

  // ---------------------------------------------------------------
  // Remote logo (Batch 2, system 1) — admin-selected app logo.
  // ---------------------------------------------------------------

  /// Logo URL the admin panel set (GET /config -> `logo_url`).
  /// Empty = use the bundled `assets/logo.png`. The AppLogo widget
  /// falls back to the bundled asset whenever this is empty, the
  /// download fails, or the device is offline.
  static String logoUrl = '';

  // ---------------------------------------------------------------
  // Agora RTC (Batch 13) — GET /config -> `agora_app_id`.
  // ---------------------------------------------------------------

  /// The ACTIVE Agora App ID (GET /config -> `agora_app_id`).
  /// Empty = Agora is not configured — the app stays in
  /// local-preview demo mode and never tries to join a channel.
  /// The App ID comes ONLY from the backend (it follows credential
  /// rotation with no app update); the certificate is NEVER sent
  /// to the app — tokens come from POST /agora/token.
  static String agoraAppId = '';

  // ---------------------------------------------------------------
  // APK integrity (Batch 14) — GET /config keys.
  // ---------------------------------------------------------------

  /// Expected APK signing-certificate SHA-256 fingerprint
  /// (GET /config -> `expected_apk_signature_sha256`, hex, 64
  /// chars). Empty = signature check skipped (e.g. before the
  /// fixed release keystore exists). When set, DeviceIntegrity
  /// compares the running APK's signature with this value — a
  /// re-signed / tampered APK counts as compromised and money
  /// actions are refused.
  static String expectedApkSignatureSha256 = '';

  // ---------------------------------------------------------------
  // Admin block (Batch 12) — demo/test flags, server-driven live.
  // ---------------------------------------------------------------

  /// Demo/test flag: true = is account ko admin ne block kar diya
  /// hai (GET /config -> `demo_account_blocked`). Live mein block
  /// GET /users/me ke `status: 'blocked'` (ya 403 +
  /// error_code 'account_blocked') se aata hai — ye flag sirf
  /// demo/testing ke liye hai taake block flow backend ke baghair
  /// bhi check ho sake. Admin isay false kar ke unblock bhi kar
  /// sakta hai.
  static bool accountBlockedDemo = false;

  /// Demo/test: PK opponents jinhein admin ne block kiya hai
  /// (GET /config -> `demo_blocked_opponents`, user IDs ki list).
  /// Live mein PK block GET /rooms/:id se aata hai.
  static List<String> demoBlockedOpponentIds = [];

  // ---------------------------------------------------------------
  // Share links (Batch 6 — Boss FINAL 2026-11-21).
  // ---------------------------------------------------------------

  /// The ONE base every app link derives from (Boss: "admin
  /// change kare to poori app mein badal jaye"). Default
  /// https://mizolive.store — the admin changes it via /config
  /// `share_base_url`. Referral /r/<code>, post /p/<postId>,
  /// profile /u/<userId>. The web pages behind the links (video
  /// viewer, APK download page) are the backend's job; the app
  /// only builds the links (see BACKEND-HANDOVER.md).
  static String shareBaseUrl = 'https://mizolive.store';

  static String _joinBase(String path) {
    final base = shareBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return '$base$path';
  }

  /// mizolive.store/r/<code> — counts ONLY when the new user
  /// creates an account AND verifies it (email OTP), never on
  /// download alone.
  static String referralLink(String code) => _joinBase('/r/${code.trim()}');

  /// mizolive.store/p/<postId> — opens the video/post in a
  /// browser (backend serves a playable page).
  static String postLink(String postId) => _joinBase('/p/${postId.trim()}');

  /// mizolive.store/u/<userId>.
  static String profileLink(String userId) => _joinBase('/u/${userId.trim()}');

  // ---------------------------------------------------------------
  // Home banners (Batch 6 — V1-F4 / V2-F1 / V3-F1).
  // ---------------------------------------------------------------

  /// Admin-set banners shown on Home INSTEAD of the Premium Club
  /// card (GET /config -> `home_banners`). `target` is one of
  /// 'premium' | 'notifications' | 'posts' | 'discover' |
  /// 'shop' | 'market' | '' (no action). The list below is the
  /// DEMO default until the admin sets real banners.
  static List<HomeBanner> homeBanners = [
    const HomeBanner(id: 'demo-welcome', title: 'Welcome to Mizo Live', subtitle: 'News, events & announcements from the team', target: 'posts'),
  ];

  // ---------------------------------------------------------------
  // Blue-tick verification plans (Batch 2, system 5).
  // ---------------------------------------------------------------

  /// Admin-managed verification plans (GET /config ->
  /// `verification_plans`). These are the LOCAL demo defaults —
  /// the admin panel owns the real prices; the app never
  /// hard-codes a price anywhere else. `durationDays: -1` =
  /// Lifetime (never expires).
  /// Batch 3 (video): buying is OFF — the blue tick is granted by
  /// the admin only. The plans stay defined here as the admin's
  /// reference (durations for grants), but no buy UI reads them.
  static List<VerificationPlanOption> verificationPlans = [
    VerificationPlanOption(id: 'weekly', label: 'Weekly', priceRs: 499, durationDays: 7),
    VerificationPlanOption(id: 'monthly', label: 'Monthly', priceRs: 1499, durationDays: 30),
    VerificationPlanOption(id: 'lifetime', label: 'Lifetime', priceRs: 9999, durationDays: -1),
  ];

  // ---------------------------------------------------------------
  // VIP tiers (Batch 3) — GET /config -> `vip_tiers`.
  // ---------------------------------------------------------------

  /// Admin-managed VIP tiers (same plans as the Premium Club).
  static List<VipTier> vipTiers = [
    const VipTier(id: 'vip-silver', name: 'Silver', priceRs: 299, perks: ['Silver name frame', 'Premium badge on profile', 'Priority in chat']),
    const VipTier(id: 'vip-gold', name: 'Gold', priceRs: 599, perks: ['Golden name frame & entry banner', 'Premium badge + chat bubble style', 'Priority support', 'Exclusive gift discounts']),
    const VipTier(id: 'vip-diamond', name: 'Diamond', priceRs: 1999, perks: ['Diamond frame & animated entry', 'All Gold perks', 'Top placement in rooms', 'Dedicated support line']),
  ];

  // ---------------------------------------------------------------
  // Agencies (Batch 3 — video): the admin-managed agency list.
  // ---------------------------------------------------------------

  /// Agencies listed on the Agency screen (GET /config ->
  /// `agencies`). EMPTY default — the app never invents agencies;
  /// the list appears only when the admin adds one.
  static List<AgencyInfo> agencies = [];

  // ---------------------------------------------------------------
  // VidLive shop + ID transfer (Batch 3).
  // ---------------------------------------------------------------

  /// ID transfer ON/OFF, owned by the admin (GET /config ->
  /// `id_transfer_enabled`). Default ON — the feature ships in
  /// Batch 3 and the admin can switch it off at any time; when
  /// OFF the app shows an honest "turned off by the admin" state.
  static bool idTransferEnabled = true;

  /// The VidLive shop catalogue (GET /config -> `shop_items`).
  /// Built-in defaults below; the admin's list replaces them when
  /// the server sends a non-empty list.
  static List<ShopItem> shopItems = [
    const ShopItem(id: 'frame-gold-7d', name: 'Golden Frame', kind: 'frame', priceCoins: 500, durationDays: 7, icon: 'crown', colors: ['F5B301', 'FFD34D'], description: 'A golden frame around your avatar.'),
    const ShopItem(id: 'frame-diamond-30d', name: 'Diamond Frame', kind: 'frame', priceCoins: 1500, durationDays: 30, icon: 'diamond', colors: ['67E8F9', '2563EB'], description: 'A sparkling diamond frame for a month.'),
    const ShopItem(id: 'frame-royal-perm', name: 'Royal Frame', kind: 'frame', priceCoins: 5000, durationDays: -1, icon: 'castle', colors: ['A855F7', 'EC4899'], description: 'A royal frame, forever yours.'),
    const ShopItem(id: 'banner-gold-7d', name: 'Golden Entry Banner', kind: 'banner', priceCoins: 800, durationDays: 7, icon: 'star', colors: ['F5B301', 'FF7A1A'], description: 'A golden banner when you enter a room.'),
    const ShopItem(id: 'banner-royal-30d', name: 'Royal Entry Banner', kind: 'banner', priceCoins: 2000, durationDays: 30, icon: 'crown', colors: ['A855F7', '6366F1'], description: 'A royal banner for a month of entries.'),
    const ShopItem(id: 'bubble-gold-30d', name: 'Golden Chat Bubble', kind: 'bubble', priceCoins: 600, durationDays: 30, icon: 'heart', colors: ['F5B301', 'FFD34D'], description: 'Your chat messages in gold.'),
    const ShopItem(id: 'bubble-diamond-perm', name: 'Diamond Chat Bubble', kind: 'bubble', priceCoins: 2500, durationDays: -1, icon: 'diamond', colors: ['67E8F9', '2563EB'], description: 'Your chat messages in diamond, forever.'),
    const ShopItem(id: 'pet-dragon', name: 'Baby Fire Dragon', kind: 'pet', priceCoins: 100000, durationDays: -1, icon: 'pet', colors: ['FF4D4D', 'FF7A1A'], isVip: true, description: 'A baby fire dragon pet with emotes and a voice line.', voiceLine: 'Rawr! I breathe fire for you!'),
    const ShopItem(id: 'pet-cat', name: 'Lucky Cat', kind: 'pet', priceCoins: 20000, durationDays: -1, icon: 'pet', colors: ['FFD34D', 'FF8A5B'], description: 'A lucky cat pet with emotes and a voice line.', voiceLine: 'Meow! Good luck follows you!'),
    const ShopItem(id: 'pet-phoenix', name: 'Phoenix', kind: 'pet', priceCoins: 50000, durationDays: -1, icon: 'pet', colors: ['F97316', 'EC4899'], isVip: true, description: 'A phoenix pet with emotes and a voice line.', voiceLine: 'I rise from the flames, just for you!'),
    // Batch 7 (Hamza video — Shop like the reference Store):
    // Cars, Special cards and Backgrounds, each with durations.
    const ShopItem(id: 'car-sport-7d', name: 'Sports Car', kind: 'car', priceCoins: 1200, durationDays: 7, icon: 'car', colors: ['EF4444', 'F97316'], description: 'A sports car entry — drive into the room in style.'),
    const ShopItem(id: 'car-luxury-30d', name: 'Luxury Car', kind: 'car', priceCoins: 4000, durationDays: 30, icon: 'car', colors: ['1F2937', 'F5B301'], description: 'A luxury car entry for a month of grand entrances.'),
    const ShopItem(id: 'card-vip-7d', name: 'VIP Special Card', kind: 'card', priceCoins: 900, durationDays: 7, icon: 'card', colors: ['A855F7', 'EC4899'], description: 'A VIP special card shown on your profile.'),
    const ShopItem(id: 'card-royal-30d', name: 'Royal Special Card', kind: 'card', priceCoins: 3000, durationDays: 30, icon: 'card', colors: ['2563EB', '67E8F9'], description: 'A royal special card for a month.'),
    const ShopItem(id: 'bg-neon-7d', name: 'Neon Background', kind: 'background', priceCoins: 700, durationDays: 7, icon: 'background', colors: ['EC4899', '8B5CF6'], description: 'A neon background behind your profile.'),
    const ShopItem(id: 'bg-galaxy-30d', name: 'Galaxy Background', kind: 'background', priceCoins: 2500, durationDays: 30, icon: 'background', colors: ['0F172A', '6366F1'], description: 'A galaxy background for a month.'),
  ];

  /// A shop item by id, or null when it is not in the catalogue.
  static ShopItem? shopItemById(String id) {
    for (final it in shopItems) {
      if (it.id == id) return it;
    }
    return null;
  }

  /// The VIP tier matching a Premium plan name (case-insensitive),
  /// or null when the account has no VIP.
  static VipTier? vipTierForPlanName(String planName) {
    final clean = planName.trim().toLowerCase();
    if (clean.isEmpty) return null;
    for (final t in vipTiers) {
      if (t.name.toLowerCase() == clean) return t;
    }
    return null;
  }

  // ---------------------------------------------------------------
  // Admin-set gifts + remote images (Batch 3) — GET /config.
  // ---------------------------------------------------------------

  /// Gifts the admin added (`gifts`). Empty = the built-in
  /// catalogue in AppData.gifts. The GiftSheet reads
  /// [effectiveGifts], never this list directly.
  static List<GiftOption> giftCatalog = [];

  // Coin-market sellers (Batch 4B) — GET /config -> `market_sellers`.
  /// Official sellers the admin added (`market_sellers`). Empty =
  /// the built-in DEMO seeds in AppState.marketListings. Each
  /// entry is a MarketListing (seller + offer + badge).
  static List<MarketListing> marketSellers = [];

  /// The gifts the GiftSheet shows: the admin's catalog when the
  /// server sent one, otherwise the built-in gifts.
  static List<GiftItem> effectiveGifts() {
    if (giftCatalog.isEmpty) return AppData.gifts;
    return giftCatalog.map((o) {
      final cols = o.colors.map(_colorFromHex).whereType<Color>().toList();
      return GiftItem(
        id: o.id,
        name: o.name,
        coins: o.coins,
        icon: _iconForName(o.icon),
        colors: cols.isEmpty ? const [Color(0xFF0B7A5C), Color(0xFF0FA47A)] : (cols.length == 1 ? [cols.first, cols.first] : cols),
        tier: _tierForName(o.tier),
        imageUrl: o.imageUrl,
      );
    }).toList();
  }

  static IconData _iconForName(String name) {
    return switch (name.trim().toLowerCase()) {
      'rose' || 'flower' => Icons.local_florist,
      'heart' => Icons.favorite,
      'star' => Icons.star,
      'teddy' || 'toy' => Icons.smart_toy,
      'perfume' || 'spa' => Icons.spa,
      'diamond' || 'gem' => Icons.diamond,
      'crown' => Icons.workspace_premium,
      'car' => Icons.directions_car,
      'rocket' => Icons.rocket_launch,
      'castle' => Icons.castle,
      'yacht' || 'boat' => Icons.sailing,
      'lion' || 'pet' => Icons.pets,
      _ => Icons.card_giftcard,
    };
  }

  static GiftTier _tierForName(String name) {
    return switch (name.trim().toLowerCase()) {
      'grand' => GiftTier.grand,
      'luxury' => GiftTier.luxury,
      _ => GiftTier.classic,
    };
  }

  static Color? _colorFromHex(String raw) {
    var hex = raw.trim().replaceAll('#', '').replaceAll('0x', '');
    if (hex.length == 6) hex = 'FF$hex';
    if (hex.length != 8) return null;
    final v = int.tryParse(hex, radix: 16);
    return v == null ? null : Color(v);
  }

  /// Named remote images the admin set (`remote_images`), e.g.
  /// `checkin_logo`, `entry_banner_1`. The app reads them by name;
  /// a missing name falls back to the bundled art.
  static Map<String, String> remoteImages = {};

  /// Check-in logo URL (`checkin_logo_url`, or
  /// `remote_images['checkin_logo']`). Empty = the built-in icon.
  static String checkInLogoUrl = '';

  /// Entry banners the admin set (`entry_banners`). The three
  /// defaults are bundled-gradient previews, not server data.
  static List<EntryBanner> entryBanners = [
    const EntryBanner(id: 'banner-golden', name: 'Golden Entry'),
    const EntryBanner(id: 'banner-royal', name: 'Royal Purple'),
    const EntryBanner(id: 'banner-emerald', name: 'Emerald Wave'),
  ];

  // ---------------------------------------------------------------
  // Manual payment methods (Batch 3) — GET /config.
  // ---------------------------------------------------------------

  /// The 5 payment accounts the admin set (`payment_methods`).
  /// DEMO default (Boss, 2026-11-17: "demo data add kardo") — 5
  /// clearly fake accounts so the recharge flow can be tested
  /// end-to-end. The numbers are placeholders (0300-1234567,
  /// PK00DEMO…), never real accounts. The admin's real accounts
  /// from GET /config replace them; an empty list from the server
  /// clears them again ("methods not set yet").
  static List<PaymentMethod> paymentMethods = [
    const PaymentMethod(id: 'jazzcash', name: 'JazzCash', accountLabel: 'JazzCash number', accountNumber: '0300-1234567', accountHolder: 'Mizo Live (Demo)', minRs: 100, maxRs: 100000, instructions: 'Demo account for testing. Send the exact amount, then submit your transaction ID. Coins are credited only after the admin confirms.'),
    const PaymentMethod(id: 'easypaisa', name: 'Easypaisa', accountLabel: 'Easypaisa number', accountNumber: '0301-7654321', accountHolder: 'Mizo Live (Demo)', minRs: 100, maxRs: 100000, instructions: 'Demo account for testing. Send the exact amount, then submit your transaction ID. Coins are credited only after the admin confirms.'),
    const PaymentMethod(id: 'ubl', name: 'UBL', accountLabel: 'Bank account (IBAN)', accountNumber: 'PK00DEMO0000000000000001', accountHolder: 'Mizo Live (Demo)', minRs: 100, maxRs: 100000, instructions: 'Demo account for testing. Send the exact amount, then submit your transaction ID. Coins are credited only after the admin confirms.'),
    const PaymentMethod(id: 'hbl', name: 'HBL', accountLabel: 'Bank account (IBAN)', accountNumber: 'PK00DEMO0000000000000002', accountHolder: 'Mizo Live (Demo)', minRs: 100, maxRs: 100000, instructions: 'Demo account for testing. Send the exact amount, then submit your transaction ID. Coins are credited only after the admin confirms.'),
    const PaymentMethod(id: 'meezan', name: 'Meezan Bank', accountLabel: 'Bank account (IBAN)', accountNumber: 'PK00DEMO0000000000000003', accountHolder: 'Mizo Live (Demo)', minRs: 100, maxRs: 100000, instructions: 'Demo account for testing. Send the exact amount, then submit your transaction ID. Coins are credited only after the admin confirms.'),
    // Batch 7 (Boss, 2026-11-22): Binance payment — USDT. The
    // account is a DEMO placeholder until the admin sets the real
    // Binance Pay ID via /config `payment_methods`.
    const PaymentMethod(id: 'binance', name: 'Binance', accountLabel: 'Binance Pay ID', accountNumber: 'DEMO-BINANCE-0000', accountHolder: 'Mizo Live (Demo)', minRs: 100, maxRs: 100000, instructions: 'Demo account for testing. Send the exact amount in USDT, then submit your transaction ID (numbers only) with a payment screenshot. Coins are credited only after the admin confirms.'),
  ];

  // ---------------------------------------------------------------
  // Cash-out + support + calls (Batch 7 — Hamza video).
  // ---------------------------------------------------------------

  /// Cash-out rate: PKR per diamond (admin-set, GET /config ->
  /// `cashout_rate_pkr`). The 1.0 default is a placeholder until
  /// the admin sets the real rate — the Cash-out page always shows
  /// the rate it used, so a wrong default is visible, never hidden.
  static double cashoutRatePkrPerDiamond = 1.0;

  /// Support email for Help Centre / Report a Problem (admin-set,
  /// GET /config -> `support_email`). Empty = the admin has not set
  /// one yet — the app says so honestly instead of inventing one.
  static String supportEmail = '';

  /// Default per-minute call price in coins (admin-set, GET
  /// /config -> `default_call_price_per_min`). 0 = the host sets
  /// their own price (the host's value is the one shown).
  static int defaultCallPricePerMinCoins = 0;

  /// Cash-out payout methods (Batch 7 — Hamza video): all banks +
  /// JazzCash + Easypaisa + SadaPay. SadaPay is a payout method
  /// ONLY because Boss approved it on 2026-11-22 (it was "SadaPay
  /// nahi" before). `logoAsset` is the bundled brand mark in
  /// assets/brand/; `brandColor` is the fallback chip colour.
  static List<PayoutMethod> payoutMethods = [
    const PayoutMethod(id: 'jazzcash', name: 'JazzCash', kind: 'wallet', accountLabel: 'JazzCash number', brandColor: 'E4002B', logoAsset: 'assets/brand/jazzcash.png'),
    const PayoutMethod(id: 'easypaisa', name: 'Easypaisa', kind: 'wallet', accountLabel: 'Easypaisa number', brandColor: '00A651', logoAsset: 'assets/brand/easypaisa.png'),
    const PayoutMethod(id: 'sadapay', name: 'SadaPay', kind: 'wallet', accountLabel: 'SadaPay number', brandColor: 'FF6B35', logoAsset: 'assets/brand/sadapay.png'),
    const PayoutMethod(id: 'bank-meezan', name: 'Meezan Bank', kind: 'bank', accountLabel: 'Bank account number', brandColor: '006B54', logoAsset: 'assets/brand/bank.png'),
    const PayoutMethod(id: 'bank-ubl', name: 'UBL', kind: 'bank', accountLabel: 'Bank account number', brandColor: '0057A8', logoAsset: 'assets/brand/bank.png'),
    const PayoutMethod(id: 'bank-hbl', name: 'HBL', kind: 'bank', accountLabel: 'Bank account number', brandColor: '00843D', logoAsset: 'assets/brand/bank.png'),
    const PayoutMethod(id: 'bank-other', name: 'Other bank', kind: 'bank', accountLabel: 'Bank account number', brandColor: '475569', logoAsset: 'assets/brand/bank.png'),
  ];

  // ---------------------------------------------------------------
  // Coin recharge packages (GET /config -> `coin_packages`).
  // ---------------------------------------------------------------

  /// Coin packages the admin set. The built-in list below is the
  /// default until the server sends a non-empty list (the server
  /// seed matches it coin-for-coin). The Wallet screen reads
  /// [coinPackages], never the catalogue directly.
  static List<CoinPackage> coinPackages = List.of(AppData.coinPackages);

  // ---------------------------------------------------------------
  // Startup enforcement (GET /config -> maintenance_mode,
  // min_app_version, force_update_url, apk_*, home_popup_text).
  // ---------------------------------------------------------------

  /// True = the admin closed the app for maintenance. main.dart
  /// shows the maintenance screen instead of login/home.
  static bool maintenanceMode = false;

  /// Minimum app version the server accepts (semver, e.g.
  /// '1.2.0'). A running app older than this gets the
  /// force-update prompt. Empty = no minimum enforced.
  static String minAppVersion = '';

  /// Where the force-update prompt sends the user (usually the
  /// APK download / store link). Empty = fall back to [apkUrl].
  static String forceUpdateUrl = '';

  /// Latest APK download URL (admin panel APK & Landing).
  static String apkUrl = '';

  /// Latest APK version (semver). Newer than the running app =
  /// "update available" notice. Empty = unknown, no notice.
  static String apkVersion = '';

  /// Latest APK size in bytes (shown in the update notice).
  static int apkSizeBytes = 0;

  /// One-time announcement the admin set. Shown once per distinct
  /// text (main.dart remembers what it already showed).
  static String homePopupText = '';

  /// Support ticket categories (GET /config ->
  /// `support_categories`). The backend does NOT send this key
  /// yet — until it does, the built-in five labels below are the
  /// categories (see SupportService.categories).
  static List<String> supportCategories = const [
    'Account',
    'Payment',
    'Live/PK',
    'Gifts',
    'Other',
  ];

  // ---------------------------------------------------------------
  // Languages (Batch 2, system 6) — GET /config.
  // ---------------------------------------------------------------

  /// Language codes the admin offers in Settings → Language
  /// (`supported_locales`). Default = all 14 built-in languages;
  /// the admin can narrow (or later widen) this list without an
  /// app update. Codes the app does not know are ignored by the
  /// Language screen.
  static List<String> supportedLocales = [
    'en', 'ur', 'hi', 'ar', 'bn', 'zh', 'es', 'fr', 'de', 'tr', 'id', 'pt', 'ru', 'fa',
  ];

  /// Default language for fresh installs (`default_locale`).
  static String defaultLocale = 'en';

  /// Applies server-provided config (admin panel values).
  /// Unknown / missing keys keep the local defaults.
  static void applyFromJson(Map<String, dynamic> j) {
    final logo = j['logo_url'];
    if (logo is String && logo.trim().isNotEmpty) logoUrl = logo.trim();
    // Batch 13 — Agora App ID (active credential from the
    // backend). The key is always present in /config; only assign
    // when present so an old backend never wipes a known value.
    if (j.containsKey('agora_app_id')) {
      final agId = j['agora_app_id'];
      if (agId is String) agoraAppId = agId.trim();
    }
    // Batch 14 — certificate pin + expected APK signature.
    // The pin PEM is learned here too (idempotent — ApiService
    // also learns it from the same map) so every config path
    // bootstraps pinning. `ssl_cert_pem` = the live leaf
    // certificate PEM from the Hostinger cert (admin-set).
    CertificatePinner.learnPin(j['ssl_cert_pem']?.toString());
    final expSig = j['expected_apk_signature_sha256'];
    if (expSig is String) expectedApkSignatureSha256 = expSig.trim();
    // Batch 12 — admin block demo flags (live block /users/me ke
    // `status` se aata hai; ye flags sirf demo/testing ke liye
    // hain taake block flow backend ke baghair bhi check ho sake).
    final demoBlock = j['demo_account_blocked'];
    if (demoBlock is bool) accountBlockedDemo = demoBlock;
    final demoBlockedOpps = j['demo_blocked_opponents'];
    if (demoBlockedOpps is List) {
      demoBlockedOpponentIds = demoBlockedOpps.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
    }
    // Batch 6 — share-links base (admin-changeable).
    final base = j['share_base_url'] ?? j['links_base_url'];
    if (base is String && base.trim().isNotEmpty) {
      final clean = base.trim().replaceAll(RegExp(r'/+$'), '');
      if (clean.startsWith('http')) shareBaseUrl = clean;
    }
    // Batch 6 — admin-set Home banners (replace the DEMO default
    // when the server sends a non-empty list).
    final hb = j['home_banners'];
    if (hb is List && hb.isNotEmpty) {
      final parsed = <HomeBanner>[];
      for (final raw in hb) {
        if (raw is Map) {
          final b = HomeBanner.fromJson(raw.cast<String, dynamic>());
          if (b != null) parsed.add(b);
        }
      }
      if (parsed.isNotEmpty) homeBanners = parsed;
    }
    // Batch 7 — cash-out rate, support email, call price.
    final rate = j['cashout_rate_pkr'];
    if (rate is num && rate.toDouble() > 0) cashoutRatePkrPerDiamond = rate.toDouble();
    final sup = j['support_email'];
    if (sup is String && sup.trim().isNotEmpty) supportEmail = sup.trim();
    final callPrice = j['default_call_price_per_min'];
    if (callPrice is num && callPrice.toInt() >= 0) defaultCallPricePerMinCoins = callPrice.toInt();
    // Batch 6 — admin-set audio seat options.
    final seatOpts = j['audio_seat_options'];
    if (seatOpts is List && seatOpts.isNotEmpty) {
      final parsed = seatOpts.whereType<num>().map((e) => e.toInt()).where((n) => n > 0).toList();
      if (parsed.isNotEmpty) audioSeatOptions = parsed;
    }
    // Live goal bar — admin-managed on/off, cap and presets.
    // No hardcoded money values: every number comes from here.
    final goalOn = j['live_goal_enabled'];
    if (goalOn is bool) liveGoalEnabled = goalOn;
    final goalMax = j['live_goal_max_diamonds'];
    if (goalMax is num && goalMax.toInt() >= 1) liveGoalMaxDiamonds = goalMax.toInt();
    final goalTargets = j['live_goal_default_targets'];
    if (goalTargets is List && goalTargets.isNotEmpty) {
      final parsed = goalTargets.whereType<num>().map((e) => e.toInt()).where((n) => n > 0).toList();
      if (parsed.isNotEmpty) liveGoalDefaultTargets = parsed;
    }
    final plans = j['verification_plans'];
    if (plans is List && plans.isNotEmpty) {
      final parsed = <VerificationPlanOption>[];
      for (final raw in plans) {
        if (raw is Map) {
          final opt = VerificationPlanOption.fromJson(raw.cast<String, dynamic>());
          if (opt != null) parsed.add(opt);
        }
      }
      if (parsed.isNotEmpty) verificationPlans = parsed;
    }
    // Batch 2, system 6 — supported locales + default locale.
    final locales = j['supported_locales'];
    if (locales is List && locales.isNotEmpty) {
      final codes = locales.map((e) => '$e'.trim().toLowerCase()).where((c) => c.isNotEmpty).toList();
      if (codes.isNotEmpty) supportedLocales = codes;
    }
    final defLocale = j['default_locale'];
    if (defLocale is String && defLocale.trim().isNotEmpty) defaultLocale = defLocale.trim().toLowerCase();
    final checkIn = j['checkInRewards'];
    if (checkIn is List && checkIn.isNotEmpty) {
      checkInRewards = checkIn.map((e) => (e as num).toInt()).toList();
    }
    final tasks = j['taskRewards'];
    if (tasks is Map) {
      final parsed = <String, int>{};
      tasks.forEach((k, v) {
        if (v is num) parsed['$k'] = v.toInt();
      });
      if (parsed.isNotEmpty) taskRewards = parsed;
    }
    final terms = j['rewardsTerms'];
    if (terms is String && terms.trim().isNotEmpty) rewardsTerms = terms.trim();
    // Batch 3 — currency + referral reward + agencies (video).
    // Batch 5 — blue-tick plans + plan features (admin decides).
    final cur = j['currency'];
    if (cur is String && cur.trim().isNotEmpty) currency = cur.trim();
    final refReward = j['referral_reward_coins'];
    if (refReward is num && refReward.toInt() >= 0) referralRewardCoins = refReward.toInt();
    final btPlans = j['blue_tick_plans'];
    if (btPlans is List && btPlans.isNotEmpty) {
      final parsed = <BlueTickPlan>[];
      for (final raw in btPlans) {
        if (raw is Map) {
          final kind = '${raw['kind'] ?? ''}';
          final price = (raw['price_rs'] as num?)?.toInt();
          if (kind.isNotEmpty && price != null && price >= 0) parsed.add(BlueTickPlan(kind: kind, priceRs: price));
        }
      }
      if (parsed.isNotEmpty) blueTickPlans = parsed;
    }
    final pf = j['plan_features'];
    if (pf is Map && pf.isNotEmpty) {
      final parsed = <String, List<String>>{};
      pf.forEach((k, v) {
        if (v is List) parsed['$k'] = v.map((e) => '$e').toList();
      });
      if (parsed.isNotEmpty) planFeatures = parsed;
    }
    final ags = j['agencies'];
    if (ags is List) {
      final parsed = <AgencyInfo>[];
      for (final raw in ags) {
        if (raw is Map) {
          final a = AgencyInfo.fromJson(raw.cast<String, dynamic>());
          if (a != null) parsed.add(a);
        }
      }
      agencies = parsed; // replace even with an empty list
    }
    // Batch 3 — VidLive: ID transfer toggle + shop catalogue.
    final idt = j['id_transfer_enabled'];
    if (idt is bool) idTransferEnabled = idt;
    final shop = j['shop_items'];
    if (shop is List) {
      final parsed = <ShopItem>[];
      for (final raw in shop) {
        if (raw is Map) {
          final it = ShopItem.fromJson(raw.cast<String, dynamic>());
          if (it != null) parsed.add(it);
        }
      }
      if (parsed.isNotEmpty) shopItems = parsed;
    }
    final seats = j['audioSeatOptions'];
    if (seats is List && seats.isNotEmpty) {
      // Kept for the admin contract; the option list itself is a
      // fixed product choice (2/4/6/8) and is not overwritten here.
    }
    // Batch 3 — VIP tiers.
    final vip = j['vip_tiers'];
    if (vip is List && vip.isNotEmpty) {
      final parsed = <VipTier>[];
      for (final raw in vip) {
        if (raw is Map) {
          final t = VipTier.fromJson(raw.cast<String, dynamic>());
          if (t != null) parsed.add(t);
        }
      }
      if (parsed.isNotEmpty) vipTiers = parsed;
    }
    // Batch 3 — admin-set gifts (replace the built-in catalogue).
    final gifts = j['gifts'];
    if (gifts is List) {
      final parsed = <GiftOption>[];
      for (final raw in gifts) {
        if (raw is Map) {
          final g = GiftOption.fromJson(raw.cast<String, dynamic>());
          if (g != null) parsed.add(g);
        }
      }
      giftCatalog = parsed;
    }
    // Batch 4B — admin-set coin-market sellers (replace even
    // with an empty list, so the admin can clear them).
    final sellers = j['market_sellers'];
    if (sellers is List) {
      final parsed = <MarketListing>[];
      for (final raw in sellers) {
        if (raw is Map) parsed.add(MarketListing.fromJson(raw.cast<String, dynamic>()));
      }
      marketSellers = parsed;
    }
    // Batch 3 — remote images + check-in logo + entry banners.
    final remote = j['remote_images'];
    if (remote is Map) {
      final parsed = <String, String>{};
      remote.forEach((k, v) {
        if (v is String && v.trim().isNotEmpty) parsed['$k'] = v.trim();
      });
      remoteImages = parsed;
      checkInLogoUrl = parsed['checkin_logo'] ?? checkInLogoUrl;
    }
    final checkInLogo = j['checkin_logo_url'];
    if (checkInLogo is String && checkInLogo.trim().isNotEmpty) checkInLogoUrl = checkInLogo.trim();
    final banners = j['entry_banners'];
    if (banners is List && banners.isNotEmpty) {
      final parsed = <EntryBanner>[];
      for (final raw in banners) {
        if (raw is Map) {
          final b = EntryBanner.fromJson(raw.cast<String, dynamic>());
          if (b != null) parsed.add(b);
        }
      }
      if (parsed.isNotEmpty) entryBanners = parsed;
    }
    // Batch 3 — manual payment methods (replace, even with an empty
    // list, so the admin can withdraw methods without an update).
    final methods = j['payment_methods'];
    if (methods is List) {
      final parsed = <PaymentMethod>[];
      for (final raw in methods) {
        if (raw is Map) {
          final m = PaymentMethod.fromJson(raw.cast<String, dynamic>());
          if (m != null) parsed.add(m);
        }
      }
      paymentMethods = parsed;
    }
    // Agency + payout + admin-control wiring (2026-11-29):
    // coin packages, payout methods, level seat bands and the
    // startup-enforcement keys all come from /config. An empty
    // list from the server means "admin has not set this yet" —
    // the built-in defaults stay (never wipe to empty).
    final pkgs = j['coin_packages'];
    if (pkgs is List && pkgs.isNotEmpty) {
      final parsed = <CoinPackage>[];
      for (final raw in pkgs) {
        if (raw is Map) {
          final p = CoinPackage.fromJson(raw.cast<String, dynamic>());
          if (p != null) parsed.add(p);
        }
      }
      if (parsed.isNotEmpty) coinPackages = parsed;
    }
    final pm = j['payout_methods'];
    if (pm is List && pm.isNotEmpty) {
      final parsed = <PayoutMethod>[];
      for (final raw in pm) {
        if (raw is Map) {
          final m = PayoutMethod.fromJson(raw.cast<String, dynamic>());
          if (m != null) parsed.add(m);
        }
      }
      if (parsed.isNotEmpty) payoutMethods = parsed;
    }
    final bands = j['levels_seats'];
    if (bands is List && bands.isNotEmpty) {
      final parsed = <LevelSeatBand>[];
      for (final raw in bands) {
        if (raw is Map) {
          final b = LevelSeatBand.fromJson(raw.cast<String, dynamic>());
          if (b != null) parsed.add(b);
        }
      }
      if (parsed.isNotEmpty) levelSeatBands = parsed;
    }
    final cats = j['support_categories'];
    if (cats is List && cats.isNotEmpty) {
      final parsed = cats.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
      if (parsed.isNotEmpty) supportCategories = parsed;
    }
    final maint = j['maintenance_mode'];
    if (maint is bool) maintenanceMode = maint;
    if (maint is String) maintenanceMode = maint.trim().toLowerCase() == 'true' || maint.trim() == '1';
    final minVer = j['min_app_version'];
    if (minVer is String) minAppVersion = minVer.trim();
    final forceUrl = j['force_update_url'];
    if (forceUrl is String) forceUpdateUrl = forceUrl.trim();
    final apkU = j['apk_url'];
    if (apkU is String) apkUrl = apkU.trim();
    final apkV = j['apk_version'];
    if (apkV is String) apkVersion = apkV.trim();
    final apkS = j['apk_size_bytes'];
    if (apkS is num) apkSizeBytes = apkS.toInt();
    final popup = j['home_popup_text'];
    if (popup is String) homePopupText = popup.trim();
  }
}
