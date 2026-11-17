import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Raffle (Batch 3): shows the raffle code this account registered
/// with and whether it counted. The count event is the ACCOUNT
/// CREATION through a raffle link — downloading the app alone never
/// counts, and the app never claims otherwise. The landing page the
/// link opens is admin-selected (AppConfig.raffleLandingUrl).
class RaffleScreen extends StatelessWidget {
  const RaffleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final code = s.raffleCode;
    final counted = s.raffleCounted;
    final landing = AppConfig.raffleLandingUrl;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('raffle.title'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: SurfaceCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(18)),
                      child: const Icon(Icons.confirmation_number_outlined, size: 28, color: Colors.white),
                    ),
                    const SizedBox(height: 14),
                    Text(tr('raffle.code'), style: ts(13, FontWeight.w700, AppColors.textMuted)),
                    const SizedBox(height: 4),
                    Text(code ?? tr('raffle.noCode'), style: ts(22, FontWeight.w900, AppColors.textPrimary)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: counted ? AppColors.pakGreen.withValues(alpha: 0.12) : AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: counted ? AppColors.pakGreen : AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(counted ? Icons.check_circle_rounded : Icons.hourglass_empty_rounded, size: 16, color: counted ? AppColors.pakGreen : AppColors.textMuted),
                          const SizedBox(width: 6),
                          Text(counted ? tr('raffle.counted') : tr('raffle.notCounted'), style: ts(12.5, FontWeight.w800, counted ? AppColors.pakGreen : AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FadeSlideIn(
              index: 1,
              child: SurfaceCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('raffle.howItWorks'), style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                    const SizedBox(height: 8),
                    Text(tr('raffle.howText'), style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FadeSlideIn(
              index: 2,
              child: SurfaceCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('raffle.landing'), style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                    const SizedBox(height: 8),
                    Text(
                      landing.isEmpty ? tr('raffle.landingNotSet') : landing,
                      style: ts(13, FontWeight.w600, landing.isEmpty ? AppColors.textMuted : AppColors.primaryText, height: 1.5),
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
}
