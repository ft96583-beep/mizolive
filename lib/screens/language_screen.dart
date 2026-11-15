import 'package:flutter/material.dart';

import '../data/app_config.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Settings → Language (Batch 2, system 6).
///
/// Lists every language the admin offers (AppConfig.
/// supportedLocales, default = all 14 built-in languages), with
/// search. Tapping a language applies it to the WHOLE app
/// immediately — no restart: AppState notifies, MaterialApp
/// rebuilds with the new locale, every `tr()` re-reads. The
/// choice is saved in SharedPreferences and survives restarts.
/// The current language always carries a tick, even if the admin
/// later narrows the offered list.
class LanguageScreen extends StatefulWidget {
  const LanguageScreen({super.key});

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  final _query = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Languages to offer: the admin's supported list (known codes
  /// only), with the currently selected language always included
  /// so it never vanishes from its own screen.
  List<AppLanguage> get _offered {
    final codes = AppConfig.supportedLocales.map((c) => c.trim().toLowerCase()).toSet();
    final list = AppLanguages.all.where((l) => codes.contains(l.code)).toList();
    final current = AppState.instance.languageCode;
    if (AppLanguages.byCode(current) != null && !list.any((l) => l.code == current)) {
      list.insert(0, AppLanguages.byCode(current)!);
    }
    final q = _filter.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((l) => l.englishName.toLowerCase().contains(q) || l.nativeName.toLowerCase().contains(q) || l.code.contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final offered = _offered;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('settings.language'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                child: TextField(
                  controller: _query,
                  onChanged: (v) => setState(() => _filter = v),
                  decoration: InputDecoration(
                    hintText: tr('common.search'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _filter.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _query.clear();
                              setState(() => _filter = '');
                            },
                          ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                child: Text(
                  'Applies immediately — no restart needed. More languages can be added later from the admin panel.',
                  style: ts(12, FontWeight.w500, AppColors.textMuted, height: 1.45),
                ),
              ),
              Expanded(
                child: offered.isEmpty
                    ? EmptyStateView(
                        icon: Icons.language_outlined,
                        title: 'No language found',
                        subtitle: 'Try a different search.',
                        iconSize: 52,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(18, 2, 18, 24),
                        itemCount: offered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (context, i) {
                          final lang = offered[i];
                          final selected = lang.code == s.languageCode;
                          return Pressable(
                            onTap: () {
                              s.setLanguage(lang.code);
                              setState(() {});
                            },
                            child: AnimatedContainer(
                              duration: AppMotion.fast,
                              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                              decoration: BoxDecoration(
                                color: selected ? AppColors.primarySoft : AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
                                boxShadow: AppShadows.card,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: selected ? AppColors.primary : AppColors.surfaceAlt,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      lang.code.toUpperCase(),
                                      style: ts(12, FontWeight.w900, selected ? Colors.white : AppColors.textSecondary),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(lang.nativeName, style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                                        const SizedBox(height: 1),
                                        Text(lang.englishName, style: ts(12, FontWeight.w600, AppColors.textMuted)),
                                      ],
                                    ),
                                  ),
                                  if (selected) Icon(Icons.check_circle_rounded, size: 22, color: AppColors.primary),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
