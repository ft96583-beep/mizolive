import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../data/app_config.dart';
import '../data/topup_request.dart';
import '../services/api_service.dart';
import '../services/local_files.dart';
import '../services/localization.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/remote_media.dart';

/// Manual payment flow (Batch 3 — the video's flow, replacing the
/// "Payments are not live yet" dialog):
///
///   Recharge → pick one of the admin's 5 methods → the account
///   number + QR show with the amount already set (the user never
///   types an amount) → Pay Now (in their banking app) → the
///   instructions page → submit the transaction ID + an optional
///   screenshot → the request goes to the admin.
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
  void dispose() {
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
    final tid = _tid.text.trim();
    if (tid.length < 4) {
      setState(() => _error = tr('pay.tidTooShort'));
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
        hasScreenshot: _proofPath != null,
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
                      Expanded(child: Text(methods[i].name, style: ts(14.5, FontWeight.w800, AppColors.textPrimary))),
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
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: tr('pay.transactionId'),
                    hintText: 'e.g. 20261117123456789',
                    prefixIcon: const Icon(Icons.receipt_long_outlined, size: 20),
                  ),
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
                            _proofPath == null ? tr('pay.screenshotOptional') : tr('pay.screenshotAdded'),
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
