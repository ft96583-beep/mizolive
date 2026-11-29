import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/app_config.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../services/device_integrity.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/payment_flow.dart';
import 'kyc_screen.dart';

/// Cash out — its OWN page (Batch 7, F-09/F-10 — Hamza video).
///
/// Batch 8 (H-28): a STEP WIZARD now — 1 Diamonds → 2 Select
/// method → 3 Details → Request payout. Each step validates
/// before moving on, so the user never fills a long form only to
/// be told the amount was wrong.
///
/// Methods: all banks + JazzCash + Easypaisa + SadaPay (Boss
/// approved SadaPay as a payout method 2026-11-22), each with its
/// brand logo. The PKR rate is the admin's (`cashout_rate_pkr`)
/// and is always shown, so a placeholder rate is visible, never
/// hidden.
///
/// Batch 8 (H-25): the details fields are labelled
/// "Account holder name" and "Account number" (banks: "IBAN").
/// Batch 8 (H-26): banks get a DEDICATED details page — bank
/// name + account holder name + IBAN + phone number, LOLO POPO's
/// "Add Bank Account" style. "Other bank" offers a bank list
/// with a free-text "Other" fallback.
class CashoutScreen extends StatefulWidget {
  const CashoutScreen({super.key});

  @override
  State<CashoutScreen> createState() => _CashoutScreenState();
}

class _CashoutScreenState extends State<CashoutScreen> {
  // Batch 8 (H-28): wizard step — 0 diamonds, 1 method, 2 details.
  int _step = 0;
  final _diamonds = TextEditingController();
  late final _name = TextEditingController(text: AppState.instance.userName);
  late final _number = TextEditingController(text: AppState.instance.whatsappNumber);
  final _account = TextEditingController();
  // Batch 8 (H-26): bank name for the "Other bank" method.
  String _bankName = 'Meezan Bank';
  final _customBank = TextEditingController();
  PayoutMethod _method = AppConfig.payoutMethods.first;
  bool _busy = false;

  // My payouts (GET /wallet/payouts): the admin's decision per
  // request — pending / approved / rejected / paid.
  List<PayoutRequest> _payouts = [];
  bool _payoutsLoading = false;
  String? _payoutsError;
  String? _submittedPayoutId;

  static const _bankNames = [
    'Meezan Bank',
    'UBL',
    'HBL',
    'MCB',
    'Allied Bank',
    'Bank Alfalah',
    'Faysal Bank',
    'Bank of Punjab',
    'National Bank',
    'Askari Bank',
    'JS Bank',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    // Batch 11: no screenshots / screen recording while payout
    // details are on screen.
    unawaited(ScreenSecurity.setSecure(true));
    unawaited(_loadPayouts());
  }

  Future<void> _loadPayouts() async {
    setState(() {
      _payoutsLoading = true;
      _payoutsError = null;
    });
    final r = await ApiService.getMyPayouts();
    if (!mounted) return;
    setState(() {
      _payoutsLoading = false;
      if (r.isSuccess) {
        _payouts = r.data ?? const [];
      } else {
        _payoutsError = r.message;
      }
    });
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _diamonds.dispose();
    _name.dispose();
    _number.dispose();
    _account.dispose();
    _customBank.dispose();
    super.dispose();
  }

  int get _diamondValue => int.tryParse(_diamonds.text.trim()) ?? 0;

  int get _pkrValue => (_diamondValue * AppConfig.cashoutRatePkrPerDiamond).round();

  bool get _isBank => _method.kind == 'bank';

  bool get _isOtherBank => _method.id == 'bank-other';

  /// The bank the payout goes to (H-26): the named method's own
  /// bank, or the picked / typed bank for "Other bank".
  String get _bankDisplayName {
    if (!_isOtherBank) return _method.name;
    return _bankName == 'Other' ? (_customBank.text.trim().isEmpty ? 'Other bank' : _customBank.text.trim()) : _bankName;
  }

  /// Clamp the diamonds field to the balance as the user types
  /// (Batch 7, H-10) — the field never accepts more than owned.
  void _onDiamondsChanged(String v) {
    final n = int.tryParse(v.trim()) ?? 0;
    final max = AppState.instance.diamonds;
    if (n > max) {
      _diamonds.text = '$max';
      _diamonds.selection = TextSelection.fromPosition(TextPosition(offset: _diamonds.text.length));
    }
    setState(() {});
  }

  Color _brandColor(String hex) {
    final v = int.tryParse('FF$hex', radix: 16);
    return v == null ? AppColors.primary : Color(v);
  }

  Widget _methodLogo(PayoutMethod m) {
    return Image.asset(
      m.logoAsset,
      width: 30,
      height: 30,
      errorBuilder: (_, __, ___) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: _brandColor(m.brandColor), borderRadius: BorderRadius.circular(9)),
        alignment: Alignment.center,
        child: Text(m.name.characters.first.toUpperCase(), style: ts(14, FontWeight.w900, Colors.white)),
      ),
    );
  }

  /// Step 1 → 2: the amount must be real and owned.
  void _nextFromDiamonds() {
    final diamonds = _diamondValue;
    if (diamonds <= 0) {
      showAppSnack(context, 'Enter the number of diamonds to cash out.');
      return;
    }
    if (diamonds > AppState.instance.diamonds) {
      showAppSnack(context, 'You do not have that many diamonds.');
      return;
    }
    setState(() => _step = 1);
  }

  Future<void> _requestPayout() async {
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): cash-out is refused; the app itself keeps
    // working.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Cash-out')) return;
    if (!mounted) return;
    // KYC gate (same rule as the old inline flow): payouts need
    // KYC approved — anything else stops here with a clear path.
    if (AppState.instance.kycStatus != KycStatus.approved) {
      final go = await showDialog<bool>(
        context: context,
        builder: (dctx) => AlertDialog(
          title: Text('KYC verification required', style: ts(16.5, FontWeight.w800, AppColors.textPrimary)),
          content: Text(
            AppState.instance.kycStatus == KycStatus.pending
                ? 'Your KYC is under review. An admin verifies it manually — payouts unlock as soon as it is approved.'
                : 'Withdrawals need KYC verification (CNIC + selfie). Please verify your identity first.',
            style: ts(13.5, FontWeight.w500, AppColors.textSecondary),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: Text('Cancel', style: ts(13.5, FontWeight.w700, AppColors.textSecondary))),
            TextButton(
              onPressed: () => Navigator.of(dctx).pop(true),
              child: Text(AppState.instance.kycStatus == KycStatus.pending ? 'View KYC status' : 'Verify KYC', style: ts(13.5, FontWeight.w800, AppColors.primary)),
            ),
          ],
        ),
      );
      if (go == true && mounted) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KycScreen()));
      }
      return;
    }
    final diamonds = _diamondValue;
    if (diamonds <= 0) {
      showAppSnack(context, 'Enter the number of diamonds to cash out.');
      return;
    }
    if (diamonds > AppState.instance.diamonds) {
      showAppSnack(context, 'You do not have that many diamonds.');
      return;
    }
    // Batch 8 (H-26): "Other bank" needs a bank name.
    if (_isOtherBank && _bankName == 'Other' && _customBank.text.trim().isEmpty) {
      showAppSnack(context, 'Please enter your bank name.');
      return;
    }
    if (_name.text.trim().length < 3) {
      showAppSnack(context, 'Please enter the account holder name.');
      return;
    }
    // Batch 11: phone = digits only, 10–15 digits.
    final phoneDigits = _number.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (phoneDigits.length < 10 || phoneDigits.length > 15) {
      showAppSnack(context, 'Please enter a valid phone number.');
      return;
    }
    // Batch 11: bank → IBAN must be PK + 22 alphanumerics
    // (24 chars); wallet → account number, digits only, 10–15.
    final account = _account.text.trim().toUpperCase();
    if (_isBank) {
      if (!RegExp(r'^PK[0-9]{2}[A-Z0-9]{20}$').hasMatch(account)) {
        showAppSnack(context, 'Please enter a valid IBAN (PK followed by 22 letters or numbers).');
        return;
      }
    } else {
      final digits = account.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length < 10 || digits.length > 15 || digits != account) {
        showAppSnack(context, 'Please enter a valid account number (digits only).');
        return;
      }
    }
    if (_account.text.trim().isEmpty) {
      showAppSnack(context, _isBank ? 'Please enter your IBAN.' : 'Please enter your account number.');
      return;
    }
    setState(() => _busy = true);
    // The account details go to the server now (holder name,
    // phone, account number / IBAN, bank). `method` is the
    // method ID — the server rejects unknown ids, and the old
    // call sent the display name.
    final r = await ApiService.requestPayout(
      diamonds: diamonds,
      method: _method.id,
      holderName: _name.text.trim(),
      phone: _number.text.trim(),
      accountNumber: _account.text.trim(),
      bankName: _isBank ? _bankDisplayName : null,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.isUnavailable) {
      await showServiceUnavailableSheet(
        context,
        title: 'Payouts are not live yet',
        message: 'Cash-outs will be available as soon as payment services are connected. Your diamonds are safe in your wallet.',
        summaryLabel: 'Requested payout',
        summaryValue: '$diamonds diamonds via ${_isBank ? _bankDisplayName : _method.name}',
      );
      return;
    }
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    // Success: the server accepted the request (status
    // 'pending'). Show it in My payouts below instead of just
    // closing — the user can watch the admin's decision there.
    if (!mounted) return;
    _submittedPayoutId = '${r.data?['id'] ?? ''}';
    unawaited(ApiService.getWallet());
    unawaited(_loadPayouts());
    setState(() => _step = 0);
    _diamonds.clear();
    showAppSnack(context, 'Payout request submitted for review — status: pending.');
  }

  Color _payoutStatusColor(String status) {
    return switch (status) {
      'approved' || 'paid' => const Color(0xFF16A34A),
      'rejected' => AppColors.rose,
      _ => AppColors.goldText,
    };
  }

  Widget _payoutsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: SectionHeader(title: 'My payouts')),
            IconButton(icon: const Icon(Icons.refresh_rounded, size: 20), tooltip: 'Refresh payouts', onPressed: _payoutsLoading ? null : () => unawaited(_loadPayouts())),
          ],
        ),
        const SizedBox(height: 10),
        if (_submittedPayoutId != null && _submittedPayoutId!.isNotEmpty)
          FadeSlideIn(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.gold.withValues(alpha: 0.4))),
              child: Text('Your latest request ($_submittedPayoutId) is pending — the admin reviews it, then it becomes approved, rejected or paid here.', style: ts(12.5, FontWeight.w600, AppColors.goldText, height: 1.4)),
            ),
          ),
        if (_submittedPayoutId != null && _submittedPayoutId!.isNotEmpty) const SizedBox(height: 10),
        if (_payoutsLoading && _payouts.isEmpty)
          const SurfaceCard(child: Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 12), child: CircularProgressIndicator())))
        else if (_payoutsError != null && _payouts.isEmpty)
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Could not load payout history.', style: ts(13.5, FontWeight.w800, AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text(_payoutsError!, style: ts(12, FontWeight.w600, AppColors.textMuted, height: 1.4)),
                const SizedBox(height: 10),
                TextButton(onPressed: () => unawaited(_loadPayouts()), child: Text('Try again', style: ts(13, FontWeight.w800, AppColors.primaryText))),
              ],
            ),
          )
        else if (_payouts.isEmpty)
          SurfaceCard(child: Text('No payout requests yet — your requests and their status will show up here.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)))
        else
          SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < _payouts.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(11)),
                          child: Icon(Icons.diamond_outlined, size: 19, color: AppColors.primaryText),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${_payouts[i].diamonds} diamonds • ${_payouts[i].method}', style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(_payouts[i].createdAt.isEmpty ? 'Request ${_payouts[i].id}' : _payouts[i].createdAt, style: ts(11, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(8)),
                          child: Text(_payouts[i].status.toUpperCase(), style: ts(10.5, FontWeight.w900, _payoutStatusColor(_payouts[i].status))),
                        ),
                      ],
                    ),
                  ),
                  if (i < _payouts.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _stepIndicator() {
    const labels = ['Diamonds', 'Method', 'Details'];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= _step ? AppColors.primary : AppColors.surfaceAlt,
                    border: Border.all(color: i <= _step ? AppColors.primary : AppColors.border, width: 1.4),
                  ),
                  alignment: Alignment.center,
                  child: i < _step
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                      : Text('${i + 1}', style: ts(12.5, FontWeight.w900, i <= _step ? Colors.white : AppColors.textMuted)),
                ),
                const SizedBox(height: 5),
                Text(labels[i], style: ts(11, FontWeight.w800, i == _step ? AppColors.primaryText : AppColors.textMuted)),
              ],
            ),
          ),
          if (i < 2)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 22),
                color: i < _step ? AppColors.primary : AppColors.border,
              ),
            ),
        ],
      ],
    );
  }

  Widget _diamondsStep() {
    final s = AppState.instance;
    final diamonds = _diamondValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.diamond, size: 19, color: AppColors.sky),
                    const SizedBox(width: 7),
                    Expanded(child: Text('You have ${s.diamonds} diamonds', style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _diamonds,
                  keyboardType: TextInputType.number,
                  onChanged: _onDiamondsChanged,
                  decoration: const InputDecoration(labelText: 'Diamonds to cash out', hintText: 'e.g. 500'),
                ),
                const SizedBox(height: 8),
                // PKR amount + the rate, always visible.
                Text(
                  diamonds > 0 ? 'You will receive ${AppConfig.money(_pkrValue)}' : 'Enter diamonds to see the amount',
                  style: ts(13.5, FontWeight.w800, AppColors.primaryText, height: 1.4),
                ),
                Text(
                  'Rate: 1 diamond = ${AppConfig.money(AppConfig.cashoutRatePkrPerDiamond.round())} (set by the admin)',
                  style: ts(11.5, FontWeight.w600, AppColors.textMuted, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          index: 1,
          child: GradientButton(label: 'Next', onTap: diamonds > 0 ? _nextFromDiamonds : null),
        ),
      ],
    );
  }

  Widget _methodStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < AppConfig.payoutMethods.length; i++) ...[
                  Pressable(
                    onTap: () => setState(() => _method = AppConfig.payoutMethods[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          _methodLogo(AppConfig.payoutMethods[i]),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(AppConfig.payoutMethods[i].name, style: ts(14, FontWeight.w800, AppColors.textPrimary)),
                                Text(AppConfig.payoutMethods[i].kind == 'bank' ? 'Bank transfer' : 'Mobile wallet', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                              ],
                            ),
                          ),
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _method.id == AppConfig.payoutMethods[i].id ? AppColors.primary : AppColors.surfaceAlt,
                              border: Border.all(color: _method.id == AppConfig.payoutMethods[i].id ? AppColors.primary : AppColors.border, width: 1.4),
                            ),
                            child: _method.id == AppConfig.payoutMethods[i].id ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (i < AppConfig.payoutMethods.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          index: 1,
          child: GradientButton(label: 'Next', onTap: () => setState(() => _step = 2)),
        ),
        const SizedBox(height: 10),
        TextButton(onPressed: () => setState(() => _step = 0), child: Text('Back', style: ts(13.5, FontWeight.w800, AppColors.primaryText))),
      ],
    );
  }

  Widget _detailsStep() {
    final diamonds = _diamondValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FadeSlideIn(
          child: SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Summary of the two steps above.
                Text(
                  '$diamonds diamonds → ${AppConfig.money(_pkrValue)} via ${_isBank ? _bankDisplayName : _method.name}',
                  style: ts(13, FontWeight.w800, AppColors.textPrimary, height: 1.4),
                ),
                const SizedBox(height: 14),
                // Batch 8 (H-26): banks get their own details
                // page — bank name + holder + IBAN + phone.
                if (_isBank) ...[
                  if (_isOtherBank) ...[
                    DropdownButtonFormField<String>(
                      value: _bankName,
                      decoration: const InputDecoration(labelText: 'Bank name', prefixIcon: Icon(Icons.account_balance_outlined, size: 20)),
                      items: _bankNames.map((b) => DropdownMenuItem(value: b, child: Text(b, style: ts(13.5, FontWeight.w700, AppColors.textPrimary)))).toList(),
                      onChanged: (v) => setState(() => _bankName = v ?? 'Meezan Bank'),
                    ),
                    if (_bankName == 'Other') ...[
                      const SizedBox(height: 14),
                      TextField(controller: _customBank, textCapitalization: TextCapitalization.words, inputFormatters: [LengthLimitingTextInputFormatter(60)], decoration: const InputDecoration(labelText: 'Your bank name', hintText: 'e.g. Bank of Khyber', prefixIcon: Icon(Icons.account_balance_outlined, size: 20))),
                    ],
                  ] else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          _methodLogo(_method),
                          const SizedBox(width: 11),
                          Expanded(child: Text(_method.name, style: ts(14, FontWeight.w800, AppColors.textPrimary))),
                          Text('Bank transfer', style: ts(11.5, FontWeight.w600, AppColors.textMuted)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                // Batch 8 (H-25): "Account holder name" /
                // "Account number" (banks: "IBAN").
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  // Batch 11: holder name caps at 100 characters.
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  decoration: const InputDecoration(labelText: 'Account holder name', prefixIcon: Icon(Icons.person_outline, size: 20)),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _account,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.characters,
                  // Batch 11: IBAN is at most 34 chars; wallet
                  // numbers are digits only (validated on submit).
                  inputFormatters: [LengthLimitingTextInputFormatter(34)],
                  decoration: InputDecoration(
                    labelText: _isBank ? 'IBAN' : 'Account number',
                    hintText: _isBank ? 'e.g. PK36SCBL0000001123456702' : 'e.g. 03001234567',
                    prefixIcon: const Icon(Icons.account_balance_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(controller: _number, keyboardType: TextInputType.phone, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)], decoration: const InputDecoration(labelText: 'Phone number', hintText: 'e.g. 03001234567', prefixIcon: Icon(Icons.phone_outlined, size: 20))),
                const SizedBox(height: 8),
                Text(
                  'Your request goes to the admin for review — nothing is paid until they confirm it.',
                  style: ts(11.5, FontWeight.w500, AppColors.textMuted, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          index: 1,
          child: GradientButton(label: diamonds > 0 ? 'Request payout • ${AppConfig.money(_pkrValue)}' : 'Request payout', loading: _busy, onTap: _busy ? null : _requestPayout),
        ),
        const SizedBox(height: 10),
        TextButton(onPressed: () => setState(() => _step = 1), child: Text('Back', style: ts(13.5, FontWeight.w800, AppColors.primaryText))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Cash out', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        // Batch 8 (H-28): the back arrow walks the wizard
        // back a step; only step 1 leaves the page.
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_step > 0) {
              setState(() => _step--);
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return RefreshIndicator(
            onRefresh: _loadPayouts,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _stepIndicator(),
                  const SizedBox(height: 18),
                  if (_step == 0) _diamondsStep() else if (_step == 1) _methodStep() else _detailsStep(),
                  const SizedBox(height: 22),
                  _payoutsSection(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
