/// Live goal bar (2026-11-29, Boss-approved) — the goal a host
/// sets for a live room, exactly as the SERVER reports it.
///
/// The app displays ONLY these server numbers. It never computes
/// progress from gifts it saw on-device (a tampered client could
/// fake that) and it never sends a progress number to the server:
/// the backend sums verified `gift_sends` rows
/// (`POST /live/goal` / `GET /live/goal` contract in
/// BACKEND-HANDOVER.md §8).
class LiveGoal {
  const LiveGoal({
    required this.id,
    required this.roomId,
    required this.targetDiamonds,
    required this.earnedDiamonds,
    required this.remainingDiamonds,
    required this.percent,
    required this.status,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
  });

  final int id;
  final String roomId;

  /// Goal target, in diamonds (host-set, admin-capped).
  final int targetDiamonds;

  /// Diamonds earned from VERIFIED gifts since the goal started
  /// (server-computed — never trust a local sum).
  final int earnedDiamonds;

  /// Diamonds still needed (`max(0, target - earned)`).
  final int remainingDiamonds;

  /// `min(100, floor(earned * 100 / target))`.
  final int percent;

  /// 'active' | 'completed' | 'cancelled'.
  final String status;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;

  bool get isActive => status == 'active';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';

  /// Show the bar while the goal is running or just completed
  /// (celebration). A cancelled goal hides it.
  bool get showBar => isActive || isCompleted;

  /// Celebration fires exactly on the server-reported transition
  /// active -> completed. A goal that loads already-completed
  /// (viewer joined late) does NOT celebrate — it just shows
  /// the full bar.
  static bool newlyCompleted(LiveGoal? previous, LiveGoal current) =>
      current.isCompleted && previous != null && previous.isActive;

  static LiveGoal? fromJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    final target = j['target_diamonds'];
    if (target is! num) return null;
    return LiveGoal(
      id: (j['id'] as num?)?.toInt() ?? 0,
      roomId: '${j['room_id'] ?? ''}',
      targetDiamonds: target.toInt(),
      earnedDiamonds: (j['earned_diamonds'] as num?)?.toInt() ?? 0,
      remainingDiamonds: (j['remaining_diamonds'] as num?)?.toInt() ?? 0,
      percent: (j['percent'] as num?)?.toInt() ?? 0,
      status: '${j['status'] ?? 'active'}',
      startedAt: DateTime.tryParse('${j['started_at'] ?? ''}'),
      completedAt: DateTime.tryParse('${j['completed_at'] ?? ''}'),
      cancelledAt: DateTime.tryParse('${j['cancelled_at'] ?? ''}'),
    );
  }
}
