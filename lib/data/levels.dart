/// Level math for Mizo Live's two level tracks:
///  • Wealth Level — grows as a user recharges and sends gifts.
///  • Charm Level  — grows as a host receives gifts and diamonds.
///
/// Level thresholds use a gentle quadratic curve so early levels come
/// fast and later levels feel earned:
///   xp needed to *reach* level L = 50 · L · (L − 1)
///   L1=0, L2=100, L3=300, L4=600, L5=1000, L7=2100, L10=4500, L12=6600…
class LevelInfo {
  final int level;
  final int xp; // total xp on this track
  final int levelStartXp; // xp at which the current level began
  final int nextLevelXp; // xp at which the next level begins
  const LevelInfo({required this.level, required this.xp, required this.levelStartXp, required this.nextLevelXp});

  /// 0.0 – 1.0 progress through the current level.
  double get progress {
    final span = nextLevelXp - levelStartXp;
    if (span <= 0) return 1;
    final p = (xp - levelStartXp) / span;
    return p.clamp(0.0, 1.0).toDouble();
  }

  int get xpToNext => (nextLevelXp - xp).clamp(0, nextLevelXp).toInt();
}

int xpForLevel(int level) {
  if (level <= 1) return 0;
  return 50 * level * (level - 1);
}

LevelInfo levelInfoFor(int xp) {
  final safeXp = xp < 0 ? 0 : xp;
  var level = 1;
  while (xpForLevel(level + 1) <= safeXp) {
    level++;
  }
  return LevelInfo(
    level: level,
    xp: safeXp,
    levelStartXp: xpForLevel(level),
    nextLevelXp: xpForLevel(level + 1),
  );
}
