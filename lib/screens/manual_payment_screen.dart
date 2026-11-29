import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../data/app_config.dart';
import '../data/topup_request.dart';
import '../services/api_service.dart';
import '../services/device_integrity.dart';
import '../services/local_files.dart';
import '../services/localization.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/remote_media.dart';

/// Manual payment flow (Batch 3 — the video's flow, replacing the
/// "Payments are not live yet" dialog):
///
///   Recharge → pick one of the admin's methods → the account
///   number + QR show with the amount already set (the user never
///   types an amount) → Pay Now (in their banking app) → the
///   instructions page → submit the transaction ID (NUMBERS ONLY)
///   + a REQUIRED screenshot → the request goes to the admin.
///   (Batch 7, Boss 2026-11-22: TID me sirf number likhe ja
///   sakte hain — koi letter nahi; screenshot optional NAHI,
///   lazmi hai. This also settles the V4 video question.)
///
/// The methods come from GET /config -> `payment_methods` — the
/// app NEVER hard-codes account numbers. When the admin has not
/// set any method yet, the honest "not set yet" state shows.
///
/// NOTHING is credited here: the request stays PENDING until the
/// admin verifies the payment. In demo mode (no backend) the
/// request is stored locally as pending, with the same promise.
enum _Phase { select, pay, proof, sent }

class ManualPaymentScreen extends StatefulWidget {
  final String kind; // 'recharge' | 'vip' | 'blue-tick' (Batch 5)
  final String itemTitle;
  final int amountRs;
  final int coins; // recharge package coins; 0 for VIP
  const ManualPaymentScreen({super.key, required this.kind, required this.itemTitle, required this.amountRs, this.coins = 0});

  /// Returns true when a top-up request was submitted.
  static Future<bool> show(BuildContext context, {required String kind, required String itemTitle, required int amountRs, int coins = 0}) async {
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => ManualPaymentScreen(kind: kind, itemTitle: itemTitle, amountRs: amountRs, coins: coins)),
    );
    return submitted ?? false;
  }

  @override
  State<ManualPaymentScreen> createState() => _ManualPaymentScreenState();
}

class _ManualPaymentScreenState extends State<ManualPaymentScreen> {
  _Phase _phase = _Phase.select;
  PaymentMethod? _method;
  final _tid = TextEditingController();
  String? _proofPath;
  bool _submitting = false;
  String? _error;
  TopUpRequest? _sent;

  @override
  void initState() {
    super.initState();
    // Batch 14: payment account numbers + transaction IDs must
    // never appear in a screenshot / screen recording.
    unawaited(ScreenSecurity.setSecure(true));
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _tid.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null || !mounted) return;
    // Batch 3A pattern: copy out of the temp cache dir first.
    final stored = await LocalFiles.copyToAppDir(File(picked.path), 'proof_${DateTime.now().millisecondsSinceEpoch}.jpg');
    if (!mounted) return;
    setState(() => _proofPath = stored);
  }

  Future<void> _submit() async {
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): money-moving actions are refused; the app
    // itself keeps working.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Top-up')) return;
    if (!mounted) return;
    final tid = _tid.text.trim();
    if (tid.length < 4) {
      setState(() => _error = tr('pay.tidTooShort'));
      return;
    }
    // Batch 7 (Boss, 2026-11-22): the Transaction ID accepts
    // NUMBERS ONLY — no letters at all.
    if (!RegExp(r'^[0-9]+$').hasMatch(tid)) {
      setState(() => _error = tr('pay.tidDigitsOnly'));
      return;
    }
    // Batch 7 (Boss, 2026-11-22): the payment screenshot is
    // REQUIRED — the request cannot be submitted without it.
    if (_proofPath == null) {
      setState(() => _error = tr('pay.screenshotRequired'));
      return;
    }
    final m = _method!;
    // One transaction ID = one request (same rule as the top-up
    // form: a duplicate TID is never submitted twice).
    if (AppState.instance.pendingTopUps.any((r) => r.transactionId.toLowerCase() == tid.toLowerCase())) {
      setState(() => _error = tr('pay.tidDuplicate'));
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final r = TopUpRequest(
      id: 'tu_${DateTime.now().millisecondsSinceEpoch}',
      methodId: m.id,
      methodName: m.name,
      amountRs: widget.amountRs,
      coins: widget.coins,
      transactionId: tid,
      hasScreenshot: _proofPath != null,
      purpose: widget.kind,
      itemTitle: widget.itemTitle,
      createdAt: DateTime.now(),
    );
    if (ApiConfig.isConfigured) {
      final res = await ApiService.submitTopUpRequest(
        methodId: m.id,
        amountRs: widget.amountRs,
        coins: widget.coins,
        transactionId: tid,
        // P14 (2026-11-29): the screenshot goes as a real file now
        // — the backend rejects the request (400) without it.
        screenshotPath: _proofPath,
        purpose: widget.kind,
        itemTitle: widget.itemTitle,
      );
      if (!mounted) return;
      if (res.isError) {
        setState(() {
          _submitting = false;
          _error = res.message;
        });
        return;
      }
    }
    AppState.instance.addTopUpRequest(r);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _sent = r;
      _phase = _Phase.sent;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(tr('pay.title'), style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop(false)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
        child: switch (_phase) {
          _Phase.select => _selectView(),
          _Phase.pay => _payView(),
          _Phase.proof => _proofView(),
          _Phase.sent => _sentView(),
        },
      ),
    );
  }

  Widget _selectView() {
    final methods = AppConfig.paymentMethods;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.payments_outlined, size: 21, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.itemTitle, style: ts(14.5, FontWeight.w900, AppColors.textPrimary)),
                      Text('${tr('pay.amountToPay')}: ${AppConfig.money(widget.amountRs)}', style: ts(12.5, FontWeight.w700, AppColors.primaryText)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const SectionHeader(title: 'Payment method'),
        const SizedBox(height: 10),
        if (methods.isEmpty)
          FadeSlideIn(
            index: 1,
            child: SurfaceCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(16)),
                    child: Icon(Icons.cloud_off_rounded, size: 28, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  Text(tr('pay.methodsNotSet'), textAlign: TextAlign.center, style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                  const SizedBox(height: 6),
                  Text(tr('pay.methodsNotSetText'), textAlign: TextAlign.center, style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
                  const SizedBox(height: 16),
                  GradientButton(label: tr('common.gotIt'), onTap: () => Navigator.of(context).pop(false)),
                ],
              ),
            ),
          )
        else
          for (var i = 0; i < methods.length; i++) ...[
            FadeSlideIn(
              index: i + 1,
              child: Pressable(
                onTap: () => setState(() {
                  _method = methods[i];
                  _phase = _Phase.pay;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(13)),
                        child: Icon(Icons.account_balance_wallet_outlined, size: 22, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(methods[i].name, style: ts(14.5, FontWeight.w800, AppColors.textPrimary)),
                            if (methods[i].accountNumber.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                methods[i].accountHolder.isNotEmpty ? '${methods[i].accountNumber} • ${methods[i].accountHolder}' : methods[i].accountNumber,
                                style: ts(11.5, FontWeight.w600, AppColors.textSecondary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            if (methods[i].limitsLine.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(methods[i].limitsLine, style: ts(11, FontWeight.w700, AppColors.textMuted)),
                            ],
                          ],
                        ),
                      ),
                      Icon(Icons.arrow_forward_ios_rounded, size: 15, color: AppColors.textMuted),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _payView() {
    final m = _method!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text(m.name, style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text('${tr('pay.amountToPay')}: ${AppConfig.money(widget.amountRs)}', style: ts(14, FontWeight.w800, AppColors.primaryText)),
                Text(widget.itemTitle, style: ts(12, FontWeight.w600, AppColors.textMuted)),
                if (m.qrImageUrl.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  RemoteMedia(url: m.qrImageUrl, size: 190, borderRadius: 16),
                  const SizedBox(height: 8),
                  Text(tr('pay.scanQr'), style: ts(12, FontWeight.w600, AppColors.textMuted)),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.accountLabel, style: ts(11.5, FontWeight.w700, AppColors.textMuted)),
                            const SizedBox(height: 2),
                            Text(m.accountNumber.isEmpty ? '—' : m.accountNumber, style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                            // Batch 6 (V4-F1): account holder name
                            // + min/max limits, right under the number.
                            if (m.accountHolder.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text('Account holder: ${m.accountHolder}', style: ts(12, FontWeight.w700, AppColors.textPrimary)),
                            ],
                            if (m.limitsLine.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(m.limitsLine, style: ts(11.5, FontWeight.w700, AppColors.textMuted)),
                            ],
                          ],
                        ),
                      ),
                      if (m.accountNumber.isNotEmpty)
                        Pressable(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: m.accountNumber));
                            showAppSnack(context, tr('pay.copied'));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
                            child: Row(
                              children: [
                                Icon(Icons.copy_rounded, size: 15, color: AppColors.primaryText),
                                const SizedBox(width: 5),
                                Text(tr('pay.copy'), style: ts(12, FontWeight.w800, AppColors.primaryText)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Batch 6 (V4-F2): the selected amount, echoed below —
        // send EXACTLY this amount or the payment is not accepted.
        FadeSlideIn(
          index: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.gold.withValues(alpha: 0.4))),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 19, color: AppColors.goldText),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Send exactly ${AppConfig.money(widget.amountRs)} — a different amount will not be accepted.',
                    style: ts(12.5, FontWeight.w700, AppColors.textPrimary, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Batch 6 (V4-F3): How to pay, step by step.
        FadeSlideIn(
          index: 1,
          child: SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('How to pay', style: ts(14, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 8),
                _howToStep('1', 'Open your ${m.name} app and send exactly ${AppConfig.money(widget.amountRs)} to the account above.'),
                _howToStep('2', 'Copy the Transaction ID from your payment receipt — it is the reference number your app shows after you pay.'),
                _howToStep('3', 'Come back here, tap "I have paid", and paste the Transaction ID (numbers only) with your payment screenshot — the screenshot is required.'),
                _howToStep('4', 'The admin checks your payment, usually within 1–4 hours.'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          index: 1,
          child: Text(
            tr('pay.payHint'),
            textAlign: TextAlign.center,
            style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          index: 2,
          child: GradientButton(
            label: tr('pay.iHavePaid'),
            icon: Icons.check_circle_outline_rounded,
            onTap: () => setState(() => _phase = _Phase.proof),
          ),
        ),
        const SizedBox(height: 10),
        FadeSlideIn(
          index: 3,
          child: Center(
            child: TextButton(
              onPressed: () => setState(() => _phase = _Phase.select),
              child: Text(tr('pay.changeMethod'), style: ts(13, FontWeight.w700, AppColors.textSecondary)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _howToStep(String n, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
            child: Text(n, style: ts(11.5, FontWeight.w900, AppColors.primaryText)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45))),
        ],
      ),
    );
  }

  Widget _proofView() {
    final m = _method!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('pay.instructions'), style: ts(15, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 8),
                Text(
                  m.instructions.isNotEmpty ? m.instructions : tr('pay.defaultInstructions'),
                  style: ts(13, FontWeight.w500, AppColors.textSecondary, height: 1.55),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          index: 1,
          child: SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _tid,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: tr('pay.transactionId'),
                    hintText: 'e.g. 20261117123456789',
                    prefixIcon: const Icon(Icons.receipt_long_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Your Transaction ID is the reference number shown on your payment receipt after you pay — numbers only, no letters.',
                  style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4),
                ),
                const SizedBox(height: 14),
                Pressable(
                  onTap: _pickScreenshot,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                    child: Row(
                      children: [
                        Icon(_proofPath == null ? Icons.add_a_photo_outlined : Icons.check_circle_rounded, size: 21, color: _proofPath == null ? AppColors.textMuted : AppColors.pakGreen),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            _proofPath == null ? tr('pay.screenshotRequiredLabel') : tr('pay.screenshotAdded'),
                            style: ts(13, FontWeight.w700, _proofPath == null ? AppColors.textSecondary : AppColors.textPrimary),
                          ),
                        ),
                        if (_proofPath != null)
                          Pressable(
                            onTap: () => setState(() => _proofPath = null),
                            child: Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                          ),
                      ],
                    ),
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
                GradientButton(label: tr('pay.submitRequest'), icon: Icons.send_rounded, loading: _submitting, onTap: _submitting ? null : _submit),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sentView() {
    final r = _sent!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: AppColors.primaryGradient),
                  child: const Icon(Icons.check_rounded, size: 38, color: Colors.white),
                ),
                const SizedBox(height: 16),
                Text(tr('pay.requestSent'), textAlign: TextAlign.center, style: ts(18, FontWeight.w900, AppColors.textPrimary)),
                const SizedBox(height: 7),
                Text(tr('pay.requestSentText'), textAlign: TextAlign.center, style: ts(13.5, FontWeight.w500, AppColors.textSecondary, height: 1.5)),
                const SizedBox(height: 6),
                Text('The admin usually checks payments within 1–4 hours — your request history shows the status.', textAlign: TextAlign.center, style: ts(12, FontWeight.w600, AppColors.textMuted, height: 1.45)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    children: [
                      _summaryRow(r.methodName, AppConfig.money(r.amountRs)),
                      const SizedBox(height: 8),
                      _summaryRow(tr('pay.transactionId'), r.transactionId),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: Text(tr('pay.status'), style: ts(13, FontWeight.w600, AppColors.textSecondary))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(8)),
                            child: Text(tr('pay.pending'), style: ts(11.5, FontWeight.w900, AppColors.goldText)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        FadeSlideIn(
          index: 1,
          child: GradientButton(label: tr('common.done'), onTap: () => Navigator.of(context).pop(true)),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      children: [
        Expanded(child: Text(label, style: ts(13, FontWeight.w600, AppColors.textSecondary), overflow: TextOverflow.ellipsis)),
        Text(value, style: ts(13.5, FontWeight.w900, AppColors.textPrimary)),
      ],
    );
  }
}
