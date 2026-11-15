import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';

/// OTP verification with dedicated box animations:
///  • each box pops (scale bounce) and tints emerald as it fills,
///  • a soft caret ring pulses on the active box,
///  • a wrong/incomplete attempt shakes the row,
///  • on success all boxes flash emerald and an animated check
///    draws in before entering the app.
/// Verification goes through ApiService.verifyOtp. Per the
/// client's testing rule, while the backend is not connected any
/// COMPLETE 6-digit code is accepted (review mode); once the
/// backend address is configured, the server verifies the code.
class OtpScreen extends StatefulWidget {
  final String target;
  final VoidCallback onVerified;
  const OtpScreen({super.key, required this.target, required this.onVerified});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with TickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final AnimationController _success = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  bool _verifying = false;
  bool _done = false;
  String? _error;
  int _resendIn = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_resendIn <= 1) {
        t.cancel();
        setState(() => _resendIn = 0);
      } else {
        setState(() => _resendIn--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focus.dispose();
    _shake.dispose();
    _success.dispose();
    _pulse.dispose();
    super.dispose();
  }

  String get _code => _controller.text;

  /// Re-opens the keyboard reliably (video issue #28): after the
  /// keyboard is dismissed once, a plain requestFocus() can be a
  /// no-op because the node still reports focused. Unfocusing
  /// first, then focusing on the next frame — plus an explicit
  /// TextInput.show — brings the keyboard back every time.
  void _refocus() {
    _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  Future<void> _verify() async {
    if (_code.length < 6) {
      _shake.forward(from: 0);
      setState(() => _error = 'Please enter the complete 6-digit code.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    final r = await ApiService.verifyOtp(widget.target, _code);
    if (!mounted) return;
    if (r.isSuccess) {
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
    _shake.forward(from: 0);
    HapticFeedback.vibrate();
    setState(() => _error = r.message);
  }

  Future<void> _resend() async {
    final r = await ApiService.requestOtp(widget.target);
    if (!mounted) return;
    if (r.isSuccess) {
      showAppSnack(context, 'A new code was sent to ${widget.target}');
      _controller.clear();
      setState(() {});
      _startResendTimer();
      _refocus();
    } else {
      showAppSnack(context, r.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(leading: IconButton(icon: Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop())),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FadeSlideIn(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icon medallion with a soft pulsing ring.
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, child) {
                      final t = _pulse.value;
                      return SizedBox(
                        width: 74,
                        height: 74,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 58 + t * 14,
                              height: 58 + t * 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.primary.withValues(alpha: 0.35 * (1 - t) + 0.08), width: 2),
                              ),
                            ),
                            child!,
                          ],
                        ),
                      );
                    },
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(19)),
                      child: const Icon(Icons.mark_email_read_outlined, size: 29, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Enter your code', style: ts(24, FontWeight.w900, AppColors.textPrimary)),
                  const SizedBox(height: 7),
                  Text('We sent a 6-digit code to ${widget.target}.', style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                ],
              ),
            ),
            const SizedBox(height: 30),
            // Hidden field captures input; the boxes are the UI.
            // (Video issue #27: the old zero-height field painted a
            // stray line above the boxes — it is now fully
            // offstage, 1×1, with every border disabled and no
            // cursor, so nothing of it can ever paint.)
            Offstage(
              child: Opacity(
                opacity: 0,
                child: SizedBox(
                  width: 1,
                  height: 1,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                    showCursor: false,
                    enableInteractiveSelection: false,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (v) {
                      setState(() => _error = null);
                      if (v.length == 6 && !_verifying && !_done) {
                        Future<void>.delayed(const Duration(milliseconds: 260), () {
                          if (mounted && _code.length == 6) _verify();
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
              index: 1,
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(6, _box),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.error_outline, size: 15, color: AppColors.rose),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_error!, style: ts(12.5, FontWeight.w600, AppColors.rose))),
                ],
              ),
            ],
            const SizedBox(height: 26),
            FadeSlideIn(
              index: 2,
              child: AnimatedSwitcher(
                duration: AppMotion.med,
                child: _done
                    ? Row(
                        key: const ValueKey('done'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ScaleTransition(
                            scale: CurvedAnimation(parent: _success, curve: Curves.elasticOut),
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.primaryGradient),
                              child: const Icon(Icons.check, size: 18, color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('Verified — welcome to Pak Live', style: ts(14, FontWeight.w800, AppColors.primaryText)),
                        ],
                      )
                    : GradientButton(
                        key: const ValueKey('verify'),
                        label: 'Verify & continue',
                        loading: _verifying,
                        onTap: _verifying ? null : _verify,
                      ),
              ),
            ),
            const SizedBox(height: 18),
            FadeSlideIn(
              index: 3,
              child: Center(
                child: _resendIn > 0
                    ? Text('Resend code in ${_resendIn}s', style: ts(13, FontWeight.w600, AppColors.textMuted))
                    : GestureDetector(
                        onTap: _resend,
                        child: Text('Resend code', style: ts(13.5, FontWeight.w900, AppColors.primary)),
                      ),
              ),
            ),
          ],
        ),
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
          final ringAlpha = active ? 0.35 + _pulse.value * 0.4 : 0.0;
          return AnimatedScale(
            scale: filled ? 1.06 : 1.0,
            duration: AppMotion.fast,
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: AppMotion.fast,
              width: 50,
              height: 60,
              decoration: BoxDecoration(
                color: _done ? AppColors.primarySoft : (filled ? AppColors.primarySoft : AppColors.surface),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _done || filled ? AppColors.primary : (active ? AppColors.primary.withValues(alpha: ringAlpha + 0.45) : AppColors.border),
                  width: filled || active || _done ? 1.8 : 1,
                ),
                boxShadow: filled || _done ? AppShadows.card : null,
              ),
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: AppMotion.fast,
                child: filled
                    ? Text(digit, key: ValueKey('d$i-$digit'), style: ts(23, FontWeight.w900, AppColors.primaryText))
                    : (active
                        ? Container(key: ValueKey('caret$i'), width: 2.5, height: 26, decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.55 + _pulse.value * 0.45), borderRadius: BorderRadius.circular(2)))
                        : const SizedBox(key: ValueKey('empty'), width: 2.5, height: 26)),
              ),
            ),
          );
        },
      ),
    );
  }
}
