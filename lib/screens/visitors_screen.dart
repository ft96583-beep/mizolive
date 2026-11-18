import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'premium_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Profile visitors (Batch 3 — VidLive): who visited this profile.
/// Count + list. DEMO seeds (labelled) until the backend reports
/// real visits.
class VisitorsScreen extends StatelessWidget {
  const VisitorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Visitors', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: SurfaceCard(
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                      child: Icon(Icons.visibility_outlined, size: 24, color: AppColors.primaryText),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s.visitorCount} people visited your profile', style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                          const SizedBox(height: 2),
                          Text('Demo visitors are shown until the backend reports real visits.', style: ts(12, FontWeight.w600, AppColors.textMuted, height: 1.35)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!s.canViewVisitors) ...[
              const SizedBox(height: 18),
              FadeSlideIn(
                index: 1,
                child: SurfaceCard(
                  child: Column(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(16)),
                        child: Icon(Icons.lock_rounded, size: 28, color: AppColors.goldText),
                      ),
                      const SizedBox(height: 14),
                      Text('Visitors is a Premium feature', textAlign: TextAlign.center, style: ts(16, FontWeight.w900, AppColors.textPrimary)),
                      const SizedBox(height: 6),
                      Text('See who visited your profile with a Premium plan. The admin decides which plan includes Visitors.', textAlign: TextAlign.center, style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
                      const SizedBox(height: 16),
                      GradientButton(label: 'View Premium plans', icon: Icons.workspace_premium, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()))),
                    ],
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 18),
              const FadeSlideIn(index: 1, child: SectionHeader(title: 'Recent visitors')),
            const SizedBox(height: 10),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < s.visitors.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(s.visitors[i].handle.hashCode.abs()), begin: Alignment.topLeft, end: Alignment.bottomRight)),
                            alignment: Alignment.center,
                            child: Text(s.visitors[i].name.isNotEmpty ? s.visitors[i].name.characters.first.toUpperCase() : 'P', style: ts(16, FontWeight.w900, Colors.white)),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.visitors[i].name, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                Text(s.visitors[i].handle, style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          if (s.visitors[i].isDemo)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: AppColors.surfaceAlt, border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(7)),
                              child: Text('DEMO', style: ts(9, FontWeight.w900, AppColors.textMuted, spacing: 0.6)),
                            ),
                          const SizedBox(width: 8),
                          Text(s.visitors[i].visitedLabel, style: ts(11, FontWeight.w700, AppColors.textMuted)),
                        ],
                      ),
                    ),
                    if (i < s.visitors.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
            ],
          ],
        ),
      ),
    );
  }
}
