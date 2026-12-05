import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../services/connectivity_service.dart';
import '../services/device_integrity.dart';
import '../services/localization.dart';
import '../services/security.dart';
import 'otp_screen.dart';
import '../data/app_config.dart';
import '../widgets/app_logo.dart';
import '../widgets/common.dart';
import 'register_screen.dart';
import 'legal_screen.dart';

/// Login — deep emerald brand band on top, the sign-in card
/// overlapping it (new identity), password sign-in and Google.
/// (Video issues #1–#3: the OTP-code tab, the Phone/Email switch
/// with the mobile-number field, and Facebook login were removed —
/// phone verification is not offered yet, and Google is the only
/// social sign-in.)
class LoginScreen extends StatefulWidget {
  final VoidCallback onSignedIn;
  final VoidCallback onRegistered;
  const LoginScreen({super.key, required this.onSignedIn, required this.onRegistered});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _showPw = false;
  bool _sending = false;
  final _id = TextEditingController();
  final _pw = TextEditingController();
  String? _error;

  /// Batch 11 (APK hardening): 5 failed sign-ins → 60-second
  /// lockout. The server is the real gate once the backend is
  /// connected; this only slows local guessing.
  final _throttle = AttemptThrottle();

  @override
  void initState() {
    super.initState();
    // Batch 11: no screenshots / screen recording while signing in.
    unawaited(ScreenSecurity.setSecure(true));
    // Batch 12 — app khulte hi internet check: offline ho to
    // foran popup (aage kuch nahi hoga jab tak internet na aaye).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ConnectivityService.instance.gateOnOpen(context));
    });
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  /// Clear, specific validation (video issue #31) — the user is
  /// told exactly what is wrong instead of a generic error.
  String? _validate() {
    final id = _id.text.trim();
    if (id.length < 3) return 'Please enter your username or email.';
    if (id.contains('@') && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(id)) {
      return 'That email address does not look right — please check it.';
    }
    if (_pw.text.isEmpty) return 'Please enter your password.';
    return null;
  }

  Future<void> _loginPassword() async {
    // Batch 12 — offline gate: internet nahi hai to popup,
    // request bheji hi na jaye (demo login bhi nahi).
    if (!await ConnectivityService.instance.requireOnline(context)) return;
    if (!mounted) return;
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): sign-in is refused; the app itself keeps
    // working.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Sign-in')) return;
    if (!mounted) return;
    // Batch 11: locked out after repeated failures.
    if (_throttle.isLocked) {
      setState(() => _error = 'Too many failed sign-ins. Try again in ${_throttle.lockoutSecondsLeft} seconds.');
      return;
    }
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final r = await ApiService.loginWithPassword(_id.text, _pw.text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (r.isUnavailable) {
      showAppSnack(context, r.message);
      return;
    }
    if (r.isError) {
      // Unverified account: send a fresh code and open the OTP
      // screen — the account cannot be used until verified.
      final target = ApiService.pendingVerificationTarget;
      if (target != null && target.isNotEmpty) {
        ApiService.pendingVerificationTarget = null;
        final otp = await ApiService.requestOtp(target);
        if (!mounted) return;
        if (otp.isSuccess) {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => OtpScreen(target: target, onVerified: widget.onSignedIn),
          ));
          return;
        }
      }
      _throttle.recordFailure();
      setState(() => _error = r.message);
      return;
    }
    _throttle.reset();
    HapticFeedback.mediumImpact();
    widget.onSignedIn();
  }


  Future<void> _loginGoogle() async {
    if (_sending) return;
    if (!AppConfig.googleLoginEnabled || AppConfig.googleWebClientId.isEmpty) {
      setState(() => _error = 'Google sign-in is not set up yet. Use email login.');
      return;
    }
    if (!await ConnectivityService.instance.requireOnline(context)) return;
    if (!mounted) return;
    if (!await SensitiveActionGate.requireSafe(context, action: 'Sign-in')) return;
    if (!mounted) return;
    setState(() { _sending = true; _error = null; });
    try {
      final google = GoogleSignIn(scopes: const ['email', 'profile'], serverClientId: AppConfig.googleWebClientId);
      final account = await google.signIn();
      if (account == null) { if (mounted) setState(() => _sending = false); return; }
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) throw Exception('missing token');
      final r = await ApiService.loginWithGoogle(idToken);
      if (!mounted) return;
      setState(() => _sending = false);
      if (r.isUnavailable) { showAppSnack(context, r.message); return; }
      if (r.isError) { setState(() => _error = r.message); return; }
      HapticFeedback.mediumImpact();
      if (r.data == true) { widget.onRegistered(); } else { widget.onSignedIn(); }
    } catch (_) {
      if (mounted) setState(() { _sending = false; _error = 'Google sign-in failed. Try again.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: AppColors.premiumGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 58),
                  child: FadeSlideIn(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(15), boxShadow: AppShadows.card),
                              child: const AppLogo(width: 46, height: 46, borderRadius: 15),
                            ),
                            const SizedBox(width: 12),
                            Text('Mizo Live', style: ts(22, FontWeight.w900, Colors.white)),
                          ],
                        ),
                        const SizedBox(height: 22),
                        Text("Pakistan's stage\nis live.", style: ts(27, FontWeight.w900, Colors.white, height: 1.18)),
                        const SizedBox(height: 8),
                        Text("Watch live shows, join audio rooms and meet Pakistan's favourite hosts.", style: ts(13.5, FontWeight.w500, AppColors.onMediaMuted, height: 1.45)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -36),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: FadeSlideIn(
                  index: 1,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(26), border: Border.all(color: AppColors.border), boxShadow: AppShadows.raised),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(tr('auth.welcomeBack'), style: ts(19, FontWeight.w900, AppColors.textPrimary)),
                        const SizedBox(height: 4),
                        Text('Sign in with your password.', style: ts(13, FontWeight.w500, AppColors.textSecondary)),
                        const SizedBox(height: 18),
                        TextField(
                          controller: _id,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          enableSuggestions: false,
                          // Batch 11: identifier caps at the longest
                          // real email (254). No counter UI — the
                          // formatter just stops extra input.
                          inputFormatters: [LengthLimitingTextInputFormatter(254)],
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(hintText: 'username or you@example.com', prefixIcon: Icon(Icons.account_circle_outlined, size: 20), labelText: tr('auth.usernameOrEmail')),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _pw,
                          obscureText: !_showPw,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          enableSuggestions: false,
                          // Batch 11: keyboards must never learn a
                          // password; cap at 128 characters.
                          inputFormatters: [LengthLimitingTextInputFormatter(128)],
                          onSubmitted: (_) => _loginPassword(),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Your password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                            labelText: tr('auth.password'),
                            suffixIcon: IconButton(
                              icon: Icon(_showPw ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                              onPressed: () => setState(() => _showPw = !_showPw),
                            ),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.error_outline, size: 15, color: AppColors.rose),
                              const SizedBox(width: 6),
                              Expanded(child: Text(_error!, style: ts(12.5, FontWeight.w600, AppColors.rose))),
                            ],
                          ),
                        ],
                        const SizedBox(height: 18),
                        GradientButton(label: tr('auth.login'), icon: Icons.login_rounded, loading: _sending, onTap: _sending ? null : _loginPassword),
                        const SizedBox(height: 16),
                        // Google button only when the admin enabled it
                        // (web client ID from /v1/config at runtime).
                        if (AppConfig.googleLoginEnabled && AppConfig.googleWebClientId.isNotEmpty) ...[
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Text('or continue with', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _socialButton('Google', Icons.g_mobiledata, _loginGoogle),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Batch 6 (V1-F2): "New to Mizo Live?" text with a
            // SMALL "Create Account" button beside it — one row.
            FadeSlideIn(
              index: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                child: Row(
                  children: [
                    Expanded(child: Text('New to Mizo Live?', style: ts(13.5, FontWeight.w700, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 12),
                    Pressable(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RegisterScreen(onRegistered: widget.onRegistered, onSignedIn: widget.onSignedIn))),
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.primary, width: 1.4)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.person_add_alt_1_rounded, size: 17, color: AppColors.primaryText),
                            const SizedBox(width: 6),
                            Text(tr('auth.createAccount'), style: ts(13.5, FontWeight.w900, AppColors.primary)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FadeSlideIn(
              index: 3,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 26),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalScreen(kind: LegalKind.privacy))),
                        child: Text(tr('settings.privacyPolicy'), style: ts(12, FontWeight.w700, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    Text('  •  ', style: ts(12, FontWeight.w700, AppColors.textMuted)),
                    Flexible(
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalScreen(kind: LegalKind.terms))),
                        child: Text(tr('settings.terms'), style: ts(12, FontWeight.w700, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    Text('  •  ', style: ts(12, FontWeight.w700, AppColors.textMuted)),
                    Flexible(
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LegalScreen(kind: LegalKind.faq))),
                        child: Text(tr('settings.faq'), style: ts(12, FontWeight.w700, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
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

  Widget _socialButton(String label, IconData icon, VoidCallback onTap) {
    return Pressable(
      onTap: _sending ? null : onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppColors.textPrimary),
            const SizedBox(width: 7),
            Flexible(child: Text(label, style: ts(13.5, FontWeight.w700, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}
