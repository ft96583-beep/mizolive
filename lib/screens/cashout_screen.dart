import 'package:flutter/material.dart';
import '../data/app_config.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/payment_flow.dart';
import 'kyc_screen.dart';

/// Cash out — its OWN page (Batch 7, F-09/F-10 — Hamza video).
///
/// The Wallet used to hold an inline cash-out section; now tapping
/// "Cash out" opens this page: enter diamonds (clamped to the
/// balance, PKR amount shown below) → Request payout → KYC check
/// (not approved → KYC flow; approved → continue) → choose the
/// payment method → form (name + number + account number) →
/// submit → the request goes to the admin. Methods: all banks +
/// JazzCash + Easypaisa + SadaPay (Boss approved SadaPay as a
/// payout method 2026-11-22), each with its brand logo. The PKR
/// rate is the admin's (`cashout_rate_pkr`) and is always shown,
/// so a placeholder rate is visible, never hidden.
class CashoutScreen extends StatefulWidget {
  const CashoutScreen({super.key});

  @override
  State<CashoutScreen> createState() => _CashoutScreenState();
}

class _CashoutScreenState extends State<CashoutScreen> {
  final _diamonds = TextEditingController();
  late final _name = TextEditingController(text: AppState.instance.userName);
  late final _number = TextEditingController(text: AppState.instance.whatsappNumber);
  final _account = TextEditingController();
  PayoutMethod _method = AppConfig.payoutMethods.first;
  bool _busy = false;

  @override
  void dispose() {
    _diamonds.dispose();
    _name.dispose();
    _number.dispose();
    _account.dispose();
    super.dispose();
  }

  int get _diamondValue => int.tryParse(_diamonds.text.trim()) ?? 0;

  int get _pkrValue => (_diamondValue * AppConfig.cashoutRatePkrPerDiamond).round();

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

  Future<void> _requestPayout() async {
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
    if (_name.text.trim().length < 3) {
      showAppSnack(context, 'Please enter your full name.');
      return;
    }
    if (_number.text.trim().length < 10) {
      showAppSnack(context, 'Please enter your mobile number.');
      return;
    }
    if (_account.text.trim().isEmpty) {
      showAppSnack(context, 'Please enter your ${_method.accountLabel.toLowerCase()}.');
      return;
    }
    setState(() => _busy = true);
    final r = await ApiService.requestPayout(diamonds, _method.name);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.isUnavailable) {
      await showServiceUnavailableSheet(
        context,
        title: 'Payouts are not live yet',
        message: 'Cash-outs will be available as soon as payment services are connected. Your diamonds are safe in your wallet.',
        summaryLabel: 'Requested payout',
        summaryValue: '$diamonds diamonds via ${_method.name}',
      );
      return;
    }
    if (r.isError) {
      showAppSnack(context, r.message);
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
    showAppSnack(context, 'Payout request submitted for review.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final diamonds = _diamondValue;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text('Cash out', style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Column(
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
                const SizedBox(height: 18),
                const FadeSlideIn(index: 1, child: SectionHeader(title: 'Payment method')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 2,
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
                const SizedBox(height: 18),
                const FadeSlideIn(index: 3, child: SectionHeader(title: 'Your details')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 4,
                  child: SurfaceCard(
                    child: Column(
                      children: [
                        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline, size: 20))),
                        const SizedBox(height: 14),
                        TextField(controller: _number, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile number', hintText: 'e.g. 03001234567', prefixIcon: Icon(Icons.phone_outlined, size: 20))),
                        const SizedBox(height: 14),
                        TextField(controller: _account, keyboardType: TextInputType.text, decoration: InputDecoration(labelText: _method.accountLabel, hintText: _method.kind == 'bank' ? 'e.g. PK00XXXX0000000000000001' : 'e.g. 03001234567', prefixIcon: const Icon(Icons.account_balance_outlined, size: 20))),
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
                  index: 5,
                  child: GradientButton(label: diamonds > 0 ? 'Request payout • ${AppConfig.money(_pkrValue)}' : 'Request payout', loading: _busy, onTap: _busy ? null : _requestPayout),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
