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

  /// Applies server-provided config (admin panel values).
  /// Unknown / missing keys keep the local defaults.
  static void applyFromJson(Map<String, dynamic> j) {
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
