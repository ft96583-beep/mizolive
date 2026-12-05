import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../data/app_config.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../services/security.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'language_screen.dart';
import 'legal_screen.dart';
import 'support_screen.dart';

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
  // Agency + payout wiring (2026-11-29): the toggles live in
  // AppState and persist in SharedPreferences — the old local
  // bools were plain setState and vanished when the screen
  // closed. Only Private account / Warn-on-message were
  // persisted before; now all six are.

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
                _switchRow(Icons.live_tv_outlined, 'Live alerts', 'When a followed host goes live', s.liveAlerts, (v) => setState(() => s.setLiveAlerts(v))),
                const Divider(height: 1),
                _switchRow(Icons.card_giftcard, 'Gift alerts', 'When someone sends you a gift', s.giftAlerts, (v) => setState(() => s.setGiftAlerts(v))),
                const Divider(height: 1),
                _switchRow(Icons.chat_bubble_outline, 'Message alerts', 'New chat messages', s.messageAlerts, (v) => setState(() => s.setMessageAlerts(v))),
              ],
            ),
          )),
          fade(_sectionLabel(tr('settings.privacy'))),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                _switchRow(Icons.visibility_outlined, 'Show online status', 'Others can see when you are online', s.showOnline, (v) => setState(() => s.setShowOnline(v))),
                const Divider(height: 1),
                _switchRow(Icons.mail_outline, 'Messages from everyone', 'Allow chats from people you do not follow', s.dmFromAnyone, (v) => setState(() => s.setDmFromAnyone(v))),
                const Divider(height: 1),
                // Batch 7 (F-17 — Hamza video): private account +
                // the "warning" option — warn before a stranger's
                // message request opens. Both persist in AppState.
                _switchRow(Icons.lock_outline_rounded, 'Private account', 'Only approved followers can see your posts', s.isPrivateAccount, (v) => setState(() => s.setPrivateAccount(v))),
                const Divider(height: 1),
                _switchRow(Icons.warning_amber_rounded, 'Warn me about new message requests', 'Ask before opening a chat request from a stranger', s.warnOnNewMessage, (v) => setState(() => s.setWarnOnNewMessage(v))),
              ],
            ),
          )),
          fade(_sectionLabel('Playback')),
          fade(SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: _switchRow(Icons.data_saver_on_outlined, 'Data saver', 'Lower stream quality on mobile data', s.dataSaver, (v) => setState(() => s.setDataSaver(v))),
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
                const Divider(height: 1),
                _linkRow('Delete Account', _confirmDeleteAccount),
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
                // Batch 7 (F-17 — Hamza video): Help Centre +
                // Report a Problem live in Settings.
                _linkRow('Help Centre', _showHelpCentre),
                const Divider(height: 1),
                _linkRow('Report a Problem', _reportProblem),
                const Divider(height: 1),
                // Batch 12+13 build (2026-11-29): Support — tickets
                // go to the admin's Support Queue, plus email.
                _linkRow('Support', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SupportScreen()))),
                const Divider(height: 1),
                _linkRow(tr('settings.appVersion'), null, trailing: '1.2.3'),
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

  /// Help Centre (Batch 7, F-17): a small sheet of the common
  /// topics — each opens a short answer dialog.
  void _showHelpCentre() {
    final topics = <(String, String, String)>[
      ('Getting started', 'Create an account, verify your email with the 4-digit code, and set up your profile — a display photo is optional.', 'Tap the photo in Edit Profile to add one.'),
      ('Coins & payments', 'Buy coins with JazzCash, Easypaisa or bank — the admin confirms your payment within 1–4 hours. Diamonds are earned from gifts and can be cashed out from the Wallet.', 'Nothing is credited until the admin confirms the payment.'),
      ('KYC verification', 'KYC is required before your first live and before any payout. Submit your CNIC details and a selfie — only the last 4 digits of your CNIC are stored.', 'KYC is reviewed by an admin.'),
      ('Live rooms & PK', 'Go live from the Home screen. A PK challenge puts two hosts side by side for 2 minutes — the one with more points wins the round.', 'Opponent video connects with Agora once live streaming is connected.'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bctx) => Container(
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(26))),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 44, height: 4.5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 14),
              Text('Help Centre', style: ts(16, FontWeight.w900, AppColors.textPrimary)),
              const SizedBox(height: 12),
              for (final t in topics)
                Pressable(
                  onTap: () {
                    Navigator.of(bctx).pop();
                    showDialog<void>(
                      context: context,
                      builder: (dctx) => AlertDialog(
                        title: Text(t.$1, style: ts(16, FontWeight.w800, AppColors.textPrimary)),
                        content: Text('${t.$2}\n\n${t.$3}', style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
                        actions: [TextButton(onPressed: () => Navigator.of(dctx).pop(), child: Text('Got it', style: ts(13.5, FontWeight.w800, AppColors.primary)))],
                      ),
                    );
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        Expanded(child: Text(t.$1, style: ts(14, FontWeight.w800, AppColors.textPrimary))),
                        Icon(Icons.arrow_forward_ios_rounded, size: 13, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Report a Problem (Batch 7, F-17): opens the mail app to the
  /// admin's support address. When the admin has not set one yet
  /// the app says so honestly instead of failing silently.
  Future<void> _confirmDeleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text('This permanently deletes your account, coins and data. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(true),
            child: Text('Delete', style: TextStyle(color: AppColors.rose)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // API integration A5 (B6): the backend needs proof — the current
    // password, or a fresh Google sign-in for Google-created accounts
    // (their password is a random hash nobody knows).
    final proof = await showDialog<_DeleteProof>(
      context: context,
      builder: (dctx) {
        final pw = TextEditingController();
        return AlertDialog(
          title: const Text("Confirm it's you"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pw,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current password',
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Signed up with Google instead? Verify with Google below — no password needed.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                final token = await _googleIdTokenForDelete();
                if (!dctx.mounted) return;
                if (token != null) {
                  Navigator.of(dctx).pop(_DeleteProof.google(token));
                }
              },
              child: const Text('Verify with Google'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(dctx).pop(_DeleteProof.password(pw.text)),
              child: Text('Delete', style: TextStyle(color: AppColors.rose)),
            ),
          ],
        );
      },
    );
    if (proof == null || !mounted) return;
    final r = proof.isGoogle
        ? await ApiService.deleteAccount(googleIdToken: proof.value)
        : await ApiService.deleteAccount(password: proof.value);
    if (!mounted) return;
    if (r.isSuccess) {
      widget.onLogout();
      return;
    }
    showAppSnack(
      context,
      r.isUnavailable ? 'Account deletion is not available yet. Please contact support.' : r.message,
    );
  }

  /// Fresh Google ID token for the delete re-auth (same pattern as
  /// the login screen). Returns null when the user cancels or the
  /// token is unavailable.
  Future<String?> _googleIdTokenForDelete() async {
    if (AppConfig.googleWebClientId.isEmpty) {
      if (mounted) {
        showAppSnack(context, 'Google sign-in is not configured yet.');
      }
      return null;
    }
    try {
      final google = GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: AppConfig.googleWebClientId,
      );
      final account = await google.signIn();
      if (account == null) return null;
      final auth = await account.authentication;
      final token = auth.idToken;
      return (token == null || token.isEmpty) ? null : token;
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Google verification failed. Please try again.');
      }
      return null;
    }
  }

  Future<void> _reportProblem() async {
    final email = AppConfig.supportEmail.trim();
    if (email.isEmpty) {
      showAppSnack(context, 'Support email is set by the admin — it is not set yet.');
      return;
    }
    final mailto = 'mailto:$email?subject=Mizo%20Live%20—%20Report%20a%20Problem';
    // Central SafeLinks handles validation + launch + honest errors.
    await SafeLinks.openSafeLink(context, mailto);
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

/// API integration A5: proof for account deletion — either the
/// current password or a fresh Google ID token.
class _DeleteProof {
  final bool isGoogle;
  final String value;
  const _DeleteProof.password(this.value) : isGoogle = false;
  const _DeleteProof.google(this.value) : isGoogle = true;
}
