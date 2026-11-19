import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../widgets/common.dart';

/// Quick setup for new accounts: pick interests, see how follows
/// work, set notification preference — then straight into Home.
/// No sample people are shown: discovery fills from the backend.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _step = 0;
  final Set<String> _picked = {};
  bool _notify = true;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_step >= 2) {
      widget.onDone();
      return;
    }
    _page.nextPage(duration: AppMotion.slow, curve: AppMotion.enter);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.play_arrow_rounded, size: 23, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Text('Quick setup', style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                  const Spacer(),
                  TextButton(
                    onPressed: widget.onDone,
                    child: Text('Skip', style: ts(13.5, FontWeight.w800, AppColors.textSecondary)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Animated progress segments
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                children: List.generate(3, (i) {
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i < 2 ? 8 : 0),
                      child: AnimatedContainer(
                        duration: AppMotion.med,
                        height: 5,
                        decoration: BoxDecoration(
                          color: i <= _step ? AppColors.primary : AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: (i) => setState(() => _step = i),
                children: [_interestsPage(), _followPage(), _notifyPage()],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
              child: GradientButton(
                label: _step >= 2 ? 'Start watching' : 'Continue',
                icon: Icons.arrow_forward_rounded,
                onTap: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageShell({required String title, required String subtitle, required Widget child}) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: ts(23, FontWeight.w900, AppColors.textPrimary, height: 1.2)),
          const SizedBox(height: 7),
          Text(subtitle, style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }

  Widget _interestsPage() {
    // Batch 5 (Boss's video): the old Wrap reflowed on every tap —
    // a selected chip grew (check icon) and every chip jumped to a
    // new place. A fixed grid never moves: each chip owns one cell,
    // and the check lives in a fixed-width slot, so selecting only
    // changes colour, never position or size.
    return _pageShell(
      title: 'What do you enjoy?',
      subtitle: 'Pick a few topics and your feed will be shaped around them.',
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 2.5,
        ),
        itemCount: AppData.interests.length,
        itemBuilder: (context, i) {
          final item = AppData.interests[i];
          final name = item['name'] as String;
          final icon = item['icon'] as IconData;
          final sel = _picked.contains(name);
          return Pressable(
            onTap: () => setState(() => sel ? _picked.remove(name) : _picked.add(name)),
            child: AnimatedContainer(
              duration: AppMotion.fast,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? AppColors.primarySoft : AppColors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: sel ? AppColors.primary : AppColors.border, width: sel ? 1.6 : 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: sel ? AppColors.primaryText : AppColors.textMuted),
                  const SizedBox(width: 6),
                  Flexible(child: Text(name, style: ts(13, FontWeight.w800, sel ? AppColors.primaryText : AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  // Fixed-width check slot: the chip never grows
                  // when selected, so nothing around it moves.
                  SizedBox(
                    width: 20,
                    child: sel ? const Icon(Icons.check_circle, size: 16, color: AppColors.primary) : null,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _followPage() {
    return _pageShell(
      title: 'Follow your favourite hosts',
      subtitle: 'When a host you follow goes live, they appear first in your Following feed.',
      child: const SurfaceCard(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: EmptyStateView(
          icon: Icons.person_search_rounded,
          title: 'Hosts will appear here',
          subtitle: 'As hosts join Mizo Live, you will be able to discover and follow them right from this step.',
          iconSize: 54,
        ),
      ),
    );
  }

  Widget _notifyPage() {
    return _pageShell(
      title: 'Never miss a live show',
      subtitle: 'Get a gentle alert when hosts you follow start streaming.',
      child: Column(
        children: [
          SurfaceCard(
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.notifications_active_outlined, size: 24, color: AppColors.goldText),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Live alerts', style: ts(14.5, FontWeight.w800, AppColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text('One notification per live, never spam.', style: ts(12, FontWeight.w500, AppColors.textSecondary)),
                    ],
                  ),
                ),
                Switch(value: _notify, onChanged: (v) => setState(() => _notify = v)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SurfaceCard(
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined, size: 22, color: AppColors.primary),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Your number or email is used only for sign-in codes.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.textSecondary, height: 1.4)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
