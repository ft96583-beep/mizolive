import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../services/connectivity_service.dart';
import '../services/security.dart';
import '../widgets/common.dart';

/// Email OTP verification — TikTok style (video @learnwithhassan313,
/// "Animated OTP Verification using Reactjs CSS").
///  • System-theme screen, 4 filled rounded boxes (NOT 6), centred.
///    (Batch 3 — Boss: system wala. Light phone = white screen,
///    dark phone = the original dark screen.)
///  • Focused box: red/orange glowing border + red caret.
///  • Auto-advance; the 4th digit AUTO-VERIFIES — there is NO
///    Verify/Submit button anywhere on this screen.
///  • No timer / countdown. Resend is a plain text link:
///    "Didn't receive the code? Resend".
///  • Success flips the screen green: "Email Verified!", big green
///    circled check, the 4 boxes become green checkmarks, the
///    padlock unlocks.
///  • Email (not mobile) — the code goes to the email the user
///    registered with, shown masked on screen.
///  • Animations: digit pop, focus glow sliding box to box,
///    illustration float/pulse, success check scale-in, shake +
///    red boxes on a wrong code.
///  • Backspace empties the previous box, paste fills all 4 boxes
///    (single hidden field captures the input; the boxes are UI).
///  • Video issues #27/#28 kept fixed: the hidden field is fully
///    Offstage (1x1, every border disabled, no cursor — nothing of
///    it can ever paint a stray line), and [_refocus] unfocuses
///    first then focuses on the next frame + TextInput.show so the
///    keyboard reliably reopens after being dismissed.
/// Verification goes through ApiService.verifyOtp. Per the
/// client's testing rule, while the backend is not connected any
/// COMPLETE 4-digit code is accepted (review mode — labelled on
/// screen); once the backend address is configured, the server
/// verifies the code.
class OtpScreen extends StatefulWidget {
  final String target;
  final VoidCallback onVerified;
  const OtpScreen({super.key, required this.target, required this.onVerified});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with TickerProviderStateMixin {
  // TikTok video palette, SYSTEM version (Batch 3 — Boss: system
  // wala): the screen follows the phone's theme. Light values are
  // the Batch-3A white set; dark values are the original TikTok
  // dark set. Same orange/red focus glow, same green success.
  static const Color _bgLight = Color(0xFFFFFFFF);
  static const Color _bgDark = Color(0xFF0B0B0F);
  static const Color _cardLight = Color(0xFFF2F5F3);
  static const Color _cardDark = Color(0xFF141419);
  static const Color _boxFillLight = Color(0xFFFFFFFF);
  static const Color _boxFillDark = Color(0xFF1E1E26);
  static const Color _boxBorderLight = Color(0xFFDDE5E1);
  static const Color _boxBorderDark = Color(0xFF2C2C38);
  static const Color _inkLight = Color(0xFF12211D);
  static const Color _inkDark = Color(0xFFFFFFFF);
  static const Color _mutedLight = Color(0xFF8A9894);
  static const Color _mutedDark = Color(0xFF9C9CA8);

  /// True when the phone is in dark mode — the palette below
  /// follows the system, and flips live if the user changes it.
  bool get _dark => MediaQuery.platformBrightnessOf(context) == Brightness.dark;
  Color get _bg => _dark ? _bgDark : _bgLight;
  Color get _card => _dark ? _cardDark : _cardLight;
  Color get _boxFill => _dark ? _boxFillDark : _boxFillLight;
  Color get _boxBorder => _dark ? _boxBorderDark : _boxBorderLight;
  Color get _ink => _dark ? _inkDark : _inkLight;
  Color get _muted => _dark ? _mutedDark : _mutedLight;
  static const Color _focus = Color(0xFFFF5A1F); // red/orange glow border
  static const Color _focusSoft = Color(0xFFFF7A1A);
  static const Color _lock = Color(0xFFFFA62B); // orange padlock / dots
  static const Color _ok = Color(0xFF22E07A); // video's success green
  static const Color _bad = Color(0xFFFF4D4D);

  static const int _codeLength = 4;

  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final AnimationController _success = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
  bool _verifying = false;
  bool _resending = false;
  bool _done = false;
  String? _error;

  /// Batch 11 (APK hardening): 5 wrong codes → 60-second
  /// lockout; at most 5 resends per 10 minutes. The server is
  /// the real gate once the backend is connected; this only
  /// slows local guessing. The Resend link stays visible (no
  /// countdown UI) — over-limit taps just show a message.
  final _throttle = AttemptThrottle();
  final List<DateTime> _resendTimes = [];

  @override
  void initState() {
    super.initState();
    // Batch 11: no screenshots / screen recording while the OTP
    // code is on screen.
    unawaited(ScreenSecurity.setSecure(true));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusNode.requestFocus());
    // Batch 12 — screen khulte hi internet check: offline ho to
    // foran popup (demo OTP bhi offline accept nahi hota).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ConnectivityService.instance.gateOnOpen(context));
    });
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _controller.dispose();
    _focusNode.dispose();
    _shake.dispose();
    _success.dispose();
    _pulse.dispose();
    _float.dispose();
    super.dispose();
  }

  String get _code => _controller.text;

  /// Masks the email for display: t***@example.com — the user sees
  /// where the code went without the full address on screen.
  String get _maskedEmail {
    final email = widget.target;
    final at = email.indexOf('@');
    if (at <= 0) return email;
    return '${email[0]}***${email.substring(at)}';
  }

  /// Re-opens the keyboard reliably (video issue #28): after the
  /// keyboard is dismissed once, a plain requestFocus() can be a
  /// no-op because the node still reports focused. Unfocusing
  /// first, then focusing on the next frame — plus an explicit
  /// TextInput.show — brings the keyboard back every time.
  void _refocus() {
    _focusNode.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  /// Auto-verify: called once the 4th digit lands. There is no
  /// Verify button on this screen by design (TikTok video).
  Future<void> _verify() async {
    if (_code.length < _codeLength || _verifying || _done) return;
    // Batch 12 — offline gate: internet nahi hai to popup, code
    // verify hi na ho (demo OTP bhi offline accept nahi hota).
    if (!await ConnectivityService.instance.requireOnline(context)) return;
    if (!mounted) return;
    // Batch 11: locked out after repeated wrong codes.
    if (_throttle.isLocked) {
      setState(() => _error = 'Too many wrong codes. Try again in ${_throttle.lockoutSecondsLeft} seconds.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    final r = await ApiService.verifyOtp(widget.target, _code);
    if (!mounted) return;
    if (r.isSuccess) {
      _throttle.reset();
      // Batch 4 (video): the keyboard stayed open on the
      // "Email Verified!" screen — dismiss it at once.
      _focusNode.unfocus();
      SystemChannels.textInput.invokeMethod('TextInput.hide');
      HapticFeedback.heavyImpact();
      setState(() {
        _verifying = false;
        _done = true;
      });
      _success.forward();
      await Future<void>.delayed(const Duration(milliseconds: 950));
      if (!mounted) return;
      // Clear the whole auth stack (OTP + Register if present) so
      // the stage swap underneath lands the user on Home/setup.
      Navigator.of(context).popUntil((route) => route.isFirst);
      widget.onVerified();
      return;
    }
    setState(() => _verifying = false);
    _throttle.recordFailure();
    _shake.forward(from: 0);
    HapticFeedback.vibrate();
    setState(() => _error = _throttle.isLocked ? 'Too many wrong codes. Try again in ${_throttle.lockoutSecondsLeft} seconds.' : r.message);
  }

  /// Resend has NO countdown (TikTok video: the link is always
  /// visible). A tap in flight is ignored so double-taps cannot
  /// spam requests; the server rate-limits once the backend is live.
  Future<void> _resend() async {
    if (_resending || _done) return;
    // Batch 12 — offline gate: internet nahi hai to popup, resend
    // request bheji hi na jaye.
    if (!await ConnectivityService.instance.requireOnline(context)) return;
    if (!mounted) return;
    // Batch 11: at most 5 resends per 10 minutes.
    final now = DateTime.now();
    _resendTimes.removeWhere((t) => now.difference(t) > const Duration(minutes: 10));
    if (_resendTimes.length >= 5) {
      showAppSnack(context, 'Too many resends — please wait a few minutes and try again.');
      return;
    }
    _resendTimes.add(now);
    setState(() => _resending = true);
    final r = await ApiService.requestOtp(widget.target);
    if (!mounted) return;
    setState(() => _resending = false);
    if (r.isSuccess) {
      showAppSnack(context, 'A new code was sent to ${widget.target}');
      _controller.clear();
      setState(() => _error = null);
      _refocus();
    } else {
      showAppSnack(context, r.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: _ink),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(height: 6),
              // Miniature phone illustration (video): envelope on the
              // left, shield on the right, phone with padlock + dots
              // in the middle. Floats gently; the padlock unlocks
              // and the phone outline turns green on success.
              FadeSlideIn(child: _illustration()),
              const SizedBox(height: 26),
              FadeSlideIn(
                index: 1,
                child: AnimatedSwitcher(
                  duration: AppMotion.med,
                  child: _done
                      ? Text('Email Verified!', key: const ValueKey('title-done'), style: ts(26, FontWeight.w900, _ok), textAlign: TextAlign.center)
                      : Text("Let's verify your email", key: const ValueKey('title-form'), style: ts(26, FontWeight.w900, _ink), textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(height: 10),
              FadeSlideIn(
                index: 2,
                child: AnimatedSwitcher(
                  duration: AppMotion.med,
                  child: _done
                      ? Text('Your email has been verified', key: const ValueKey('sub-done'), style: ts(14, FontWeight.w500, _muted, height: 1.5), textAlign: TextAlign.center)
                      : Text("We've sent a 4-digit code to your email.\nIt'll auto-verify once entered.", key: const ValueKey('sub-form'), style: ts(14, FontWeight.w500, _muted, height: 1.5), textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(height: 14),
              // The email the code went to (masked).
              FadeSlideIn(
                index: 3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(999), border: Border.all(color: _boxBorder)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.mail_outline_rounded, size: 15, color: _lock),
                      const SizedBox(width: 7),
                      Text(_maskedEmail, style: ts(13, FontWeight.w700, _ink)),
                    ],
                  ),
                ),
              ),
              if (!ApiConfig.isConfigured) ...[
                const SizedBox(height: 10),
                Text('Demo: any 4-digit code works until the backend is connected.', style: ts(11, FontWeight.w500, _muted), textAlign: TextAlign.center),
              ],
              const SizedBox(height: 30),
              // Big green check, scale-in on success (video).
              AnimatedSwitcher(
                duration: AppMotion.med,
                child: _done
                    ? ScaleTransition(
                        key: const ValueKey('big-check'),
                        scale: CurvedAnimation(parent: _success, curve: Curves.elasticOut),
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: _ok),
                          child: const Icon(Icons.check_rounded, size: 36, color: Colors.white),
                        ),
                      )
                    : const SizedBox(key: ValueKey('no-check'), height: 0),
              ),
              if (_done) const SizedBox(height: 22),
              // Hidden field captures input; the boxes are the UI.
              // (Video issue #27: the old zero-height field painted
              // a stray line above the boxes — it is now fully
              // offstage, 1x1, with every border disabled and no
              // cursor, so nothing of it can ever paint.)
              Offstage(
                child: Opacity(
                  opacity: 0,
                  child: SizedBox(
                    width: 1,
                    height: 1,
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(_codeLength)],
                      showCursor: false,
                      enableInteractiveSelection: false,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (v) {
                        // Backspace empties the previous box, paste
                        // fills all boxes at once — both come through
                        // this single field (digits-only, max 4).
                        setState(() => _error = null);
                        if (v.length == _codeLength && !_verifying && !_done) {
                          Future<void>.delayed(const Duration(milliseconds: 260), () {
                            if (mounted && _code.length == _codeLength) _verify();
                          });
                        }
                      },
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        counterText: '',
                      ),
                    ),
                  ),
                ),
              ),
              FadeSlideIn(
                index: 4,
                child: AnimatedBuilder(
                  animation: _shake,
                  builder: (context, child) {
                    final dx = _shake.isAnimating ? (1 - _shake.value) * 10 * ((_shake.value * 8).truncate().isEven ? 1 : -1) : 0.0;
                    return Transform.translate(offset: Offset(dx, 0), child: child);
                  },
                  child: GestureDetector(
                    // Opaque: a tap anywhere on the row — including
                    // the gaps between boxes — must reopen the
                    // keyboard (video issue #28).
                    behavior: HitTestBehavior.opaque,
                    onTap: _refocus,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (int i = 0; i < _codeLength; i++) ...[
                          if (i > 0) const SizedBox(width: 12),
                          _box(i),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 15, color: _bad),
                    const SizedBox(width: 6),
                    Flexible(child: Text(_error!, style: ts(12.5, FontWeight.w600, _bad))),
                  ],
                ),
              ],
              if (_verifying) ...[
                const SizedBox(height: 20),
                const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: _focus)),
              ],
              const SizedBox(height: 30),
              // Resend — plain text link, NO timer/countdown (video).
              // Batch 4B (Boss): the Resend line STAYS visible after
              // verify — do not hide it.
              FadeSlideIn(
                index: 5,
                child: GestureDetector(
                  onTap: _resend,
                  child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: ts(13.5, FontWeight.w500, _muted),
                      children: [
                        const TextSpan(text: "Didn't receive the code? "),
                        TextSpan(text: _resending ? 'Sending…' : 'Resend', style: ts(13.5, FontWeight.w900, _ink)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Miniature phone illustration from the video: envelope (left),
  /// phone with padlock + 4 dots + Verify/Verified pill (centre),
  /// shield outline (right). Floats up/down gently; on success the
  /// phone outline and padlock turn green and the pill reads
  /// "Verified".
  Widget _illustration() {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        return Transform.translate(offset: Offset(0, -3 + _float.value * 6), child: child);
      },
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.mail_outline_rounded, size: 26, color: Color(0xFFFF6B5E)),
          const SizedBox(width: 18),
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              return Container(
                width: 78,
                height: 128,
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _done ? _ok : _boxBorder, width: 2),
                  boxShadow: [
                    BoxShadow(color: (_done ? _ok : _focus).withValues(alpha: 0.18 + _pulse.value * 0.12), blurRadius: 18, spreadRadius: 1),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_done ? Icons.lock_open_rounded : Icons.lock_rounded, size: 26, color: _done ? _ok : _lock),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _codeLength,
                        (i) => Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: _done ? _ok : _lock),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: _done ? _ok : _lock,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(_done ? 'Verified' : 'Verify', style: ts(10.5, FontWeight.w900, _bg)),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 18),
          const Icon(Icons.shield_outlined, size: 26, color: Color(0xFF38BDF8)),
        ],
      ),
    );
  }

  Widget _box(int i) {
    final filled = i < _code.length;
    final active = i == _code.length && !_done;
    final digit = filled ? _code[i] : '';
    // Staggered entrance: each box pops in ~70ms after the previous
    // one (fade + scale, transform/opacity only).
    return TweenAnimationBuilder<double>(
      key: ValueKey('box-in-$i'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 340 + i * 70),
      curve: AppMotion.enter,
      builder: (context, t, child) {
        final local = ((t * (340 + i * 70) - i * 70) / 340).clamp(0.0, 1.0);
        return Opacity(
          opacity: local,
          child: Transform.scale(scale: 0.55 + 0.45 * Curves.easeOutBack.transform(local), child: child),
        );
      },
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          // Focus glow "slides" box to box: the active box carries
          // the red/orange border + glow, AnimatedContainer eases
          // the change as the active index moves.
          final borderColor = _done
              ? _ok
              : _error != null
                  ? _bad
                  : filled
                      ? _boxBorder
                      : active
                          ? _focus
                          : _boxBorder;
          final glow = active
              ? [
                  BoxShadow(color: _focus.withValues(alpha: 0.45 + _pulse.value * 0.25), blurRadius: 14, spreadRadius: 1),
                  BoxShadow(color: _focusSoft.withValues(alpha: 0.20), blurRadius: 26, spreadRadius: 2),
                ]
              : _done
                  ? [BoxShadow(color: _ok.withValues(alpha: 0.25), blurRadius: 12, spreadRadius: 1)]
                  : null;
          return AnimatedScale(
            // Digit pop: the box scales up briefly as it fills.
            scale: filled ? 1.06 : 1.0,
            duration: AppMotion.fast,
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: AppMotion.fast,
              width: 56,
              height: 64,
              decoration: BoxDecoration(
                color: _boxFill,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor, width: (active || _done || _error != null) ? 2 : 1),
                boxShadow: glow,
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: AppMotion.fast,
                transitionBuilder: (child, animation) => ScaleTransition(scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack), child: child),
                child: _done
                    ? const Icon(Icons.check_rounded, key: ValueKey('ok'), size: 26, color: _ok)
                    : filled
                        ? Text(digit, key: ValueKey('d$i-$digit'), style: ts(24, FontWeight.w900, _ink))
                        : (active
                            ? Container(key: ValueKey('caret$i'), width: 2.5, height: 26, decoration: BoxDecoration(color: _focus.withValues(alpha: 0.55 + _pulse.value * 0.45), borderRadius: BorderRadius.circular(2)))
                            : const SizedBox(key: ValueKey('empty'), width: 2.5, height: 26)),
              ),
            ),
          );
        },
      ),
    );
  }
}
