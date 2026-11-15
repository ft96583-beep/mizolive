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
  static const List<int> audioSeatOptions = [2, 4, 6, 8];

  /// Default seat count for a new audio room.
  static const int defaultAudioSeats = 8;

  /// Seats a host may open, by host level. Seats grow with level
  /// (admin-managed rule — the admin panel edits these bands).
  static int seatsForLevel(int level) {
    if (level >= 30) return 8;
    if (level >= 20) return 6;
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
  // Remote logo (Batch 2, system 1) — admin-selected app logo.
  // ---------------------------------------------------------------

  /// Logo URL the admin panel set (GET /config -> `logo_url`).
  /// Empty = use the bundled `assets/logo.png`. The AppLogo widget
  /// falls back to the bundled asset whenever this is empty, the
  /// download fails, or the device is offline.
  static String logoUrl = '';

  // ---------------------------------------------------------------
  // Blue-tick verification plans (Batch 2, system 5).
  // ---------------------------------------------------------------

  /// Admin-managed verification plans (GET /config ->
  /// `verification_plans`). These are the LOCAL demo defaults —
  /// the admin panel owns the real prices; the app never
  /// hard-codes a price anywhere else. `durationDays: -1` =
  /// Lifetime (never expires).
  static List<VerificationPlanOption> verificationPlans = [
    VerificationPlanOption(id: 'weekly', label: 'Weekly', priceRs: 499, durationDays: 7),
    VerificationPlanOption(id: 'monthly', label: 'Monthly', priceRs: 1499, durationDays: 30),
    VerificationPlanOption(id: 'lifetime', label: 'Lifetime', priceRs: 9999, durationDays: -1),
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
    final seats = j['audioSeatOptions'];
    if (seats is List && seats.isNotEmpty) {
      // Kept for the admin contract; the option list itself is a
      // fixed product choice (2/4/6/8) and is not overwritten here.
    }
  }
}
