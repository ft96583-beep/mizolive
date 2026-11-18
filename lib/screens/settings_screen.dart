import 'package:flutter/material.dart';
import '../services/localization.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'language_screen.dart';
import 'legal_screen.dart';

/// Settings: notification & privacy preferences (local device
/// preferences — honestly local), account info from the session,
/// and sign out. Every row animates in with a stagger.
class SettingsScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const SettingsScreen({super.key, required this.onLogout});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _liveAlerts = true;
  bool _giftAlerts = true;
  bool _messageAlerts = true;
  bool _showOnline = true;
  bool _dmFromAnyone = false;
  bool _dataSaver = false;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    var i = 0;
    Widget fade(Widget w) => FadeSlideIn(index: i++, child: w);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('settings.title'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        children: [
          // Batch 3 (Boss: system wala): the theme follows the
          // phone's system setting — no manual switch in the app.
          // The palette code stays for later if it is ever wanted back.
          // Batch 2, system 6 — language applies immediately,
          // no restart; the choice saves to SharedPreferences.
          fade(_sectionLabel(tr('settings.language'))),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: _linkRow(
              tr('settings.language'),
              () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LanguageScreen())),
              trailing: AppLanguages.displayName(s.languageCode),
            ),
          )),
          fade(_sectionLabel(tr('settings.notifications'))),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                _switchRow(Icons.live_tv_outlined, 'Live alerts', 'When a followed host goes live', _liveAlerts, (v) => setState(() => _liveAlerts = v)),
                const Divider(height: 1),
                _switchRow(Icons.card_giftcard, 'Gift alerts', 'When someone sends you a gift', _giftAlerts, (v) => setState(() => _giftAlerts = v)),
                const Divider(height: 1),
                _switchRow(Icons.chat_bubble_outline, 'Message alerts', 'New chat messages', _messageAlerts, (v) => setState(() => _messageAlerts = v)),
              ],
            ),
          )),
          fade(_sectionLabel(tr('settings.privacy'))),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                _switchRow(Icons.visibility_outlined, 'Show online status', 'Others can see when you are online', _showOnline, (v) => setState(() => _showOnline = v)),
                const Divider(height: 1),
                _switchRow(Icons.mail_outline, 'Messages from everyone', 'Allow chats from people you do not follow', _dmFromAnyone, (v) => setState(() => _dmFromAnyone = v)),
              ],
            ),
          )),
          fade(_sectionLabel('Playback')),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: _switchRow(Icons.data_saver_on_outlined, 'Data saver', 'Lower stream quality on mobile data', _dataSaver, (v) => setState(() => _dataSaver = v)),
          )),
          fade(_sectionLabel(tr('settings.account'))),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                _infoRow('Name', s.userName),
                const Divider(height: 1),
                _infoRow('Username', s.userHandle),
                const Divider(height: 1),
                _infoRow('User ID', s.userId),
                const Divider(height: 1),
                _infoRow('Premium status', s.isPremium ? s.premiumPlanName : 'Not active'),
              ],
            ),
          )),
          fade(_sectionLabel(tr('settings.about'))),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                _linkRow(tr('settings.terms'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalScreen(kind: LegalKind.terms)))),
                const Divider(height: 1),
                _linkRow(tr('settings.privacyPolicy'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalScreen(kind: LegalKind.privacy)))),
                const Divider(height: 1),
                _linkRow(tr('settings.faq'), () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalScreen(kind: LegalKind.faq)))),
                const Divider(height: 1),
                _linkRow(tr('settings.appVersion'), null, trailing: '1.2.0'),
              ],
            ),
          )),
          const SizedBox(height: 22),
          fade(
            Pressable(
              onTap: () {
                showDialog<void>(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    title: Text('${tr('auth.signOut')}?', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
                    content: Text('You can sign back in any time with your password.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text(tr('auth.stay'), style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
                      TextButton(
                        onPressed: () {
                          Navigator.of(dctx).pop();
                          widget.onLogout();
                        },
                        child: Text(tr('auth.signOut'), style: ts(13.5, FontWeight.w800, AppColors.rose)),
                      ),
                    ],
                  ),
                );
              },
              child: Container(
                height: 52,
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.rose.withValues(alpha: 0.35))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.logout_rounded, size: 19, color: AppColors.rose),
                    const SizedBox(width: 8),
                    Text(tr('auth.signOut'), style: ts(15, FontWeight.w800, AppColors.rose)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 0, 9),
      child: Text(label.toUpperCase(), style: ts(11.5, FontWeight.w900, AppColors.textMuted, spacing: 1.1)),
    );
  }

  Widget _switchRow(IconData icon, String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 19, color: AppColors.primaryText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                Text(subtitle, style: ts(11.5, FontWeight.w500, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Text(label, style: ts(13.5, FontWeight.w600, AppColors.textSecondary)),
          const Spacer(),
          Text(value, style: ts(13.5, FontWeight.w800, AppColors.textPrimary)),
        ],
      ),
    );
  }

  Widget _linkRow(String label, VoidCallback? onTap, {String? trailing}) {
    return Pressable(
      onTap: onTap,
      scaleTo: 0.98,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            // Fix 2: the label MUST be Expanded. Before, the row was
            // [Text, Spacer(), trailing] — a GestureDetector only
            // reports hits on its children, so the wide empty middle
            // (the Spacer) was dead: taps there did nothing, and only
            // taps exactly on the label text or the arrow worked.
            // (Profile's _menuRow already uses Expanded — that is why
            // its rows worked and these did not.)
            Expanded(child: Text(label, style: ts(13.5, FontWeight.w700, AppColors.textPrimary))),
            if (trailing != null)
              Text(trailing, style: ts(13, FontWeight.w600, AppColors.textMuted))
            else
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
