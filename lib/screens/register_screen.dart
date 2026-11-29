import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../state/app_state.dart';
import '../services/api_service.dart';
import '../services/connectivity_service.dart';
import '../services/device_integrity.dart';
import '../services/security.dart';
import '../widgets/common.dart';
import 'otp_screen.dart';

/// Create account: name, email, username, password and an
/// optional referral code — then email OTP verification.
/// (Video issues #2, #4, #5: phone number + phone verification
/// were removed — sign-up is email-only for now. The referral
/// code is accepted and stored locally, and sent with the
/// register payload as `referral_code`; reward rules are
/// admin-managed later. Batch 5 correction: the RAFFLE system
/// is removed — referral stays.)
class RegisterScreen extends StatefulWidget {
  final VoidCallback onRegistered;
  const RegisterScreen({super.key, required this.onRegistered});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _referral = TextEditingController();
  bool _showPw = false;
  bool _showConfirm = false;
  bool _sending = false;
  bool _agreed = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Batch 14: no screenshots / screen recording while the
    // password fields are on screen.
    unawaited(ScreenSecurity.setSecure(true));
    // Batch 12 — screen khulte hi internet check: offline ho to
    // foran popup.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ConnectivityService.instance.gateOnOpen(context));
    });
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _referral.dispose();
    super.dispose();
  }

  String get _emailText => _email.text.trim();

  String? _validate() {
    if (_name.text.trim().length < 3) return 'Please enter your full name (at least 3 characters).';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_emailText)) {
      return 'Please enter a valid email address.';
    }
    if (!RegExp(r'^[a-zA-Z0-9_.]{3,20}$').hasMatch(_username.text.trim())) return 'Choose a username (3–20 characters: letters, numbers, _ or .).';
    if (_password.text.length < 6) return 'Password must be at least 6 characters.';
    if (_confirm.text != _password.text) return 'Passwords do not match — please type the same password twice.';
    final ref = _referral.text.trim();
    if (ref.isNotEmpty && !RegExp(r'^[a-zA-Z0-9]{4,20}$').hasMatch(ref)) {
      return 'Referral code looks wrong — it should be 4–20 letters or numbers.';
    }
    if (!_agreed) return 'Please accept the Terms & Privacy Policy to continue.';
    return null;
  }

  Future<void> _submit() async {
    // Batch 12 — offline gate: internet nahi hai to popup,
    // request bheji hi na jaye.
    if (!await ConnectivityService.instance.requireOnline(context)) return;
    if (!mounted) return;
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): account creation is refused; the app
    // itself keeps working.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Account creation')) return;
    if (!mounted) return;
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final referral = _referral.text.trim();
    final r = await ApiService.registerWithPassword(
      name: _name.text.trim(),
      username: _username.text.trim(),
      contact: _emailText,
      contactIsPhone: false,
      password: _password.text,
      referralCode: referral.isEmpty ? null : referral,
    );
    if (!mounted) return;
    if (r.isUnavailable) {
      setState(() => _sending = false);
      showAppSnack(context, r.message);
      return;
    }
    if (r.isError) {
      setState(() {
        _sending = false;
        _error = r.message;
      });
      return;
    }
    // Account ban gaya — ab email OTP verification lazmi hai. Code
    // usi email par jata hai jo user ne diya.
    final otp = await ApiService.requestOtp(_emailText);
    if (!mounted) return;
    setState(() => _sending = false);
    if (!otp.isSuccess) {
      showAppSnack(context, otp.message);
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => OtpScreen(target: _emailText, onVerified: _completeRegistration),
    ));
  }

  /// OTP verified — registration completes: profile apply, the
  /// one-time welcome conversation is created, and setup begins.
  /// (OtpScreen pops the auth stack back to the first route before
  /// calling this.)
  void _completeRegistration() {
    AppState.instance.updateProfile(_name.text.trim(), '@${_username.text.trim()}');
    AppState.instance.completeRegistration(
      referredByCode: _referral.text.trim().isEmpty ? null : _referral.text.trim(),
    );
    widget.onRegistered();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Create your account', style: ts(24, FontWeight.w900, AppColors.textPrimary)),
                  const SizedBox(height: 7),
                  Text('Join Mizo Live in under a minute — watch, chat and go live. We will send a verification code to your email to confirm it is really you.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                ],
              ),
            ),
            const SizedBox(height: 22),
            FadeSlideIn(
              index: 1,
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      // Batch 11: cap lengths (no counter UI).
                      inputFormatters: [LengthLimitingTextInputFormatter(100)],
                      decoration: const InputDecoration(labelText: 'Full name', hintText: 'Your full name', prefixIcon: Icon(Icons.person_outline, size: 20)),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: [LengthLimitingTextInputFormatter(254)],
                      decoration: const InputDecoration(labelText: 'Email address', hintText: 'you@example.com', prefixIcon: Icon(Icons.mail_outline, size: 20)),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _username,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: [LengthLimitingTextInputFormatter(20)],
                      decoration: const InputDecoration(labelText: 'Username', hintText: 'e.g. ayesha_live', prefixIcon: Icon(Icons.alternate_email_rounded, size: 20)),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _password,
                      obscureText: !_showPw,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: [LengthLimitingTextInputFormatter(128)],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        hintText: 'At least 6 characters',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                        suffixIcon: IconButton(
                          icon: Icon(_showPw ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                          onPressed: () => setState(() => _showPw = !_showPw),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Batch 4 (video): re-enter the password — both
                    // must match, and both have an eye button.
                    TextField(
                      controller: _confirm,
                      obscureText: !_showConfirm,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: [LengthLimitingTextInputFormatter(128)],
                      decoration: InputDecoration(
                        labelText: 'Confirm password',
                        hintText: 'Type the same password again',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                        suffixIcon: IconButton(
                          icon: Icon(_showConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                          onPressed: () => setState(() => _showConfirm = !_showConfirm),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _referral,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: [LengthLimitingTextInputFormatter(20)],
                      decoration: const InputDecoration(
                        labelText: 'Referral code (optional)',
                        hintText: 'Code from a friend, if you have one',
                        prefixIcon: Icon(Icons.group_add_outlined, size: 20),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Pressable(
                      onTap: () => setState(() => _agreed = !_agreed),
                      scaleTo: 0.98,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedContainer(
                            duration: AppMotion.fast,
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _agreed ? AppColors.primary : AppColors.surface,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: _agreed ? AppColors.primary : AppColors.border, width: 1.4),
                            ),
                            child: _agreed ? const Icon(Icons.check, size: 15, color: Colors.white) : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('I agree to the Terms of Service and Privacy Policy.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.4)),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(Icons.error_outline, size: 15, color: AppColors.rose),
                          const SizedBox(width: 6),
                          Expanded(child: Text(_error!, style: ts(12.5, FontWeight.w600, AppColors.rose))),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    GradientButton(label: 'Create account', icon: Icons.arrow_forward_rounded, loading: _sending, onTap: _sending ? null : _submit),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.textMuted),
                        const SizedBox(width: 5),
                        Flexible(child: Text('A verification code will be sent to your email to confirm your account.', style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 2)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            FadeSlideIn(
              index: 2,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Already have an account? ', style: ts(13.5, FontWeight.w500, AppColors.textSecondary)),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Text('Sign in', style: ts(13.5, FontWeight.w900, AppColors.primary)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
