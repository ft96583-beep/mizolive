import 'package:flutter/material.dart';
import '../data/catalog.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Rankings (Batch 3): Top hosts + Top gifters, #1/#2/#3 podium.
///
/// Demo leaderboard until the backend owns it: the seed rows are
/// labelled DEMO (their numbers are sample data) and the "You" row
/// uses the real session counters. The server replaces this whole
/// list once connected — the app never presents sample ranks as
/// real ones.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankEntry {
  final String name;
  final String handle;
  final int score;
  final int seed;
  const _RankEntry({required this.name, required this.handle, required this.score, this.seed = 2});
}

// DEMO seed data — clearly labelled in the UI.
const _demoHosts = [
  _RankEntry(name: 'Ayesha Khan', handle: '@ayesha', score: 12400, seed: 3),
  _RankEntry(name: 'Bilal Ahmed', handle: '@bilal', score: 9800, seed: 5),
  _RankEntry(name: 'Sara Malik', handle: '@sara', score: 7600, seed: 7),
  _RankEntry(name: 'Usman Ali', handle: '@usman', score: 5400, seed: 4),
  _RankEntry(name: 'Hira Shah', handle: '@hira', score: 3200, seed: 6),
];

const _demoGifters = [
  _RankEntry(name: 'Ahmed Raza', handle: '@ahmed', score: 45200, seed: 8),
  _RankEntry(name: 'Fatima Noor', handle: '@fatima', score: 31800, seed: 9),
  _RankEntry(name: 'Zain Malik', handle: '@zain', score: 21400, seed: 10),
  _RankEntry(name: 'Maryam Khan', handle: '@maryam', score: 12900, seed: 11),
  _RankEntry(name: 'Hassan Ali', handle: '@hassan', score: 8600, seed: 12),
];

class _RankingsScreenState extends State<RankingsScreen> {
  int _tab = 0; // 0 = Top hosts, 1 = Top gifters
  // Batch 8 (H-37): 0 = Today, 1 = This week, 2 = This month,
  // 3 = All time — picked from a dropdown now, not two pills.
  int _period = 1;
  int _extraVisible = 0; // rows beyond the top 3, revealed by Show more (Batch 4B).

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final entries = _tab == 0 ? _demoHosts : _demoGifters;
    final scoreLabel = _tab == 0 ? tr('rankings.diamonds') : tr('rankings.coinsSpent');
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('rankings.title'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(12)),
                      child: Icon(Icons.info_outline_rounded, size: 20, color: AppColors.goldText),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(tr('rankings.demoNote'), style: ts(12.5, FontWeight.w600, AppColors.textSecondary, height: 1.4))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FadeSlideIn(
              index: 1,
              child: Row(
                children: [
                  Expanded(child: _pill(tr('rankings.topHosts'), _tab == 0, () => setState(() => _tab = 0))),
                  const SizedBox(width: 9),
                  Expanded(child: _pill(tr('rankings.topGifters'), _tab == 1, () => setState(() => _tab = 1))),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Batch 8 (H-37): period dropdown — Today / This
            // week / This month / All time.
            FadeSlideIn(
              index: 2,
              child: Row(
                children: [
                  Icon(Icons.calendar_month_outlined, size: 18, color: AppColors.textMuted),
                  const SizedBox(width: 8),
                  Text('Period', style: ts(13, FontWeight.w800, AppColors.textPrimary)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: _period,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
                        style: ts(13, FontWeight.w800, AppColors.textPrimary),
                        dropdownColor: AppColors.surface,
                        items: [
                          DropdownMenuItem(value: 0, child: Text(tr('rankings.today'))),
                          DropdownMenuItem(value: 1, child: Text(tr('rankings.thisWeek'))),
                          DropdownMenuItem(value: 2, child: Text(tr('rankings.thisMonth'))),
                          DropdownMenuItem(value: 3, child: Text(tr('rankings.allTime'))),
                        ],
                        onChanged: (v) => setState(() => _period = v ?? 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // ---- Podium #1/#2/#3 ----
            FadeSlideIn(
              index: 3,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: _podium(entries[1], 2, scoreLabel)),
                  Expanded(child: _podium(entries[0], 1, scoreLabel)),
                  Expanded(child: _podium(entries[2], 3, scoreLabel)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ---- Rest of the list: hidden behind Show more ----
            // Batch 4B (Boss): only the top 3 show at first; Show
            // more reveals the rest, a few at a time.
            if (_extraVisible > 0)
              FadeSlideIn(
                index: 4,
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(
                    children: [
                      for (var i = 3; i < 3 + _extraVisible && i < entries.length; i++) ...[
                        _row(i + 1, entries[i], scoreLabel),
                        if (i < 3 + _extraVisible - 1 && i < entries.length - 1) const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
              ),
            if (_extraVisible < entries.length - 3) ...[
              const SizedBox(height: 12),
              Pressable(
                onTap: () => setState(() => _extraVisible = (_extraVisible + 5).clamp(0, entries.length - 3)),
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                  alignment: Alignment.center,
                  child: Text('Show more', style: ts(13.5, FontWeight.w800, AppColors.primaryText)),
                ),
              ),
            ],
            const SizedBox(height: 14),
            // ---- You (real session counters) ----
            FadeSlideIn(
              index: 5,
              child: SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const UserAvatar(size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('rankings.you'), style: ts(14.5, FontWeight.w900, AppColors.textPrimary)),
                              Text('${s.userHandle} • ${s.userId}', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(9)),
                          child: Text('—', style: ts(13, FontWeight.w900, AppColors.primaryText)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _stat('${s.livesHosted}', tr('rankings.livesHosted'))),
                        Expanded(child: _stat('${AppData.formatCount(s.totalDiamondsEarned)}', tr('rankings.diamondsEarned'))),
                        Expanded(child: _stat('${s.giftsSentCount}', tr('rankings.giftsSent'))),
                        Expanded(child: _stat('${AppData.formatCount(s.totalCoinsSpent)}', tr('rankings.coinsSpent'))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, bool active, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      scaleTo: 0.98,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          gradient: active ? AppColors.primaryGradient : null,
          color: active ? null : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? Colors.transparent : AppColors.border),
        ),
        alignment: Alignment.center,
        child: Text(label, style: ts(14, FontWeight.w800, active ? Colors.white : AppColors.textPrimary)),
      ),
    );
  }

  Widget _podium(_RankEntry e, int rank, String scoreLabel) {
    final medal = rank == 1
        ? const [Color(0xFFFFD34D), Color(0xFFC07F00)]
        : rank == 2
            ? const [Color(0xFFE5E7EB), Color(0xFF9CA3AF)]
            : const [Color(0xFFF0A35E), Color(0xFFB45309)];
    final tall = rank == 1;
    return Column(
      children: [
        Container(
          width: tall ? 64 : 54,
          height: tall ? 64 : 54,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: medal, begin: Alignment.topLeft, end: Alignment.bottomRight), boxShadow: AppShadows.card),
          alignment: Alignment.center,
          child: Text(e.name.characters.first.toUpperCase(), style: ts(tall ? 26 : 22, FontWeight.w900, Colors.white)),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(8)),
          child: Text('#$rank', style: ts(12, FontWeight.w900, AppColors.primaryText)),
        ),
        const SizedBox(height: 5),
        Text(e.name, style: ts(12.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        Text('${AppData.formatCount(e.score)} $scoreLabel', style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        const SizedBox(height: 3),
        _demoChip(),
      ],
    );
  }

  Widget _row(int rank, _RankEntry e, String scoreLabel) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          SizedBox(width: 26, child: Text('#$rank', style: ts(13.5, FontWeight.w900, AppColors.textMuted))),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(e.seed), begin: Alignment.topLeft, end: Alignment.bottomRight)),
            alignment: Alignment.center,
            child: Text(e.name.characters.first.toUpperCase(), style: ts(16, FontWeight.w900, Colors.white)),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.name, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(e.handle, style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(AppData.formatCount(e.score), style: ts(13.5, FontWeight.w900, AppColors.textPrimary)),
              _demoChip(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _demoChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.border)),
      child: Text('DEMO', style: ts(8.5, FontWeight.w900, AppColors.textMuted, spacing: 0.8)),
    );
  }

  Widget _stat(String value, String label) {
    return Column(
      children: [
        Text(value, style: ts(15.5, FontWeight.w900, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(label, style: ts(10, FontWeight.w600, AppColors.textMuted), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
      ],
    );
  }
}
