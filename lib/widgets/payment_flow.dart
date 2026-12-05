import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_config.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../services/localization.dart';
import '../services/payment_service.dart';
import 'common.dart';

/// Professional "service not connected yet" sheet. Used by every
/// money flow (recharge, Premium, gifts, payout, rewards) while the
/// backend / payment gateway is not connected. It explains the
/// state honestly — it NEVER pretends something succeeded.
Future<void> showServiceUnavailableSheet(
  BuildContext context, {
  required String title,
  required String message,
  String? summaryLabel,
  String? summaryValue,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _SheetShell(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primarySoft,
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.14),
              ),
            ),
            child: Icon(
              Icons.cloud_off_rounded,
              size: 34,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: ts(17.5, FontWeight.w900, AppColors.textPrimary),
          ),
          const SizedBox(height: 7),
          Text(
            message,
            textAlign: TextAlign.center,
            style: ts(
              13.5,
              FontWeight.w500,
              AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          if (summaryLabel != null && summaryValue != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      summaryLabel,
                      style: ts(13, FontWeight.w600, AppColors.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    summaryValue,
                    style: ts(13.5, FontWeight.w900, AppColors.textPrimary),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          GradientButton(
            label: tr('common.gotIt'),
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 4),
        ],
      ),
    ),
  );
}

class _SheetShell extends StatelessWidget {
  final Widget child;
  const _SheetShell({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 4.5,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 18),
            // Scrollable so the sheet can never overflow vertically,
            // even mid-animation or on short screens.
            Flexible(child: SingleChildScrollView(child: child)),
          ],
        ),
      ),
    );
  }
}

/// Runs the full real checkout for one purchase and returns true
/// ONLY when the server confirms the payment as paid.
///
/// Flow: choose gateway (JazzCash / EasyPaisa) → backend creates
/// the order → gateway payment page opens (handoff) → server
/// status check → confirmed. While payments are not connected,
/// the sheet shows the professional unavailable state and nothing
/// is charged or credited.
Future<bool> showCheckoutSheet(
  BuildContext context, {
  required String kind, // 'recharge' | 'vip'
  required String refId,
  required String itemTitle,
  required int amountRs,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _CheckoutSheet(
      kind: kind,
      refId: refId,
      itemTitle: itemTitle,
      amountRs: amountRs,
    ),
  );
  return result ?? false;
}

enum _Phase { gateway, creating, handoff, checking, pending, paid, failed }

class _CheckoutSheet extends StatefulWidget {
  final String kind;
  final String refId;
  final String itemTitle;
  final int amountRs;
  const _CheckoutSheet({
    required this.kind,
    required this.refId,
    required this.itemTitle,
    required this.amountRs,
  });

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet>
    with SingleTickerProviderStateMixin {
  PaymentGateway _gateway = PaymentGateway.jazzcash;
  _Phase _phase = _Phase.gateway;
  String? _orderId;
  String? _paymentUrl;
  String _errorText = '';
  late final AnimationController _checkAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  );

  @override
  void dispose() {
    _checkAnim.dispose();
    super.dispose();
  }

  bool get _paymentsLive =>
      PaymentConfig.anyRouteConfigured && ApiConfig.isConfigured;

  Future<void> _createOrder() async {
    setState(() => _phase = _Phase.creating);
    final r = await PaymentService.createOrder(
      kind: widget.kind,
      refId: widget.refId,
      amountRs: widget.amountRs,
      gateway: _gateway,
    );
    if (!mounted) return;
    if (r.isUnavailable) {
      // REAL BUG (found by the Batch 15 test run): the checkout
      // sheet is popped first, so its own context is unmounted by
      // the time the next sheet opens — the "Got it" button inside
      // it calls Navigator.of(that dead context) and throws a null
      // check, so the "Payments are not live yet" sheet never
      // appears at all. The Navigator's own context survives the
      // pop, so the sheet is shown with that instead.
      final liveContext = Navigator.of(context).context;
      Navigator.of(context).pop(false);
      await showServiceUnavailableSheet(
        liveContext,
        title: 'Payments are not live yet',
        message: 'Recharge and purchases will be available as soon as payment services are connected. No amount has been charged.',
        summaryLabel: widget.itemTitle,
        summaryValue: AppConfig.money(widget.amountRs),
      );
      return;
    }
    if (r.isError || r.data == null) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _errorText = r.message;
      });
      return;
    }
    // API integration A3 (B2): the backend answers snake_case
    // {order_id, payment_url, gateway_url} — the old camelCase read
    // (orderId/paymentUrl) was always '' so the gateway page never
    // opened. No gateway merchant keys are configured yet, so the
    // backend honestly returns a null payment_url — treat an empty
    // URL as a failed phase with an honest message instead of
    // stalling on "checking payment status".
    _orderId = '${r.data!['order_id'] ?? ''}';
    _paymentUrl = '${r.data!['payment_url'] ?? r.data!['gateway_url'] ?? ''}';
    if (_paymentUrl!.isEmpty) {
      if (mounted) {
        setState(() {
          _phase = _Phase.failed;
          _errorText =
              'Online payment is not connected yet — please use manual top-up (JazzCash / Easypaisa) instead.';
        });
      }
      return;
    }
    if (mounted) setState(() => _phase = _Phase.handoff);
  }

  Future<void> _openGateway() async {
    HapticFeedback.mediumImpact();
    if (_paymentUrl != null && _paymentUrl!.isNotEmpty) {
      await PaymentService.openPaymentPage(_paymentUrl!);
    }
    if (mounted) setState(() => _phase = _Phase.checking);
  }

  Future<void> _checkStatus() async {
    if (_orderId == null || _orderId!.isEmpty) return;
    setState(() => _phase = _Phase.checking);
    final r = await PaymentService.orderStatus(_orderId!);
    if (!mounted) return;
    if (r.isSuccess && r.data == 'paid') {
      // Server confirmed. Pull the exact new balances from the
      // server, then let the caller finish (e.g. Premium applies the
      // confirmed plan from its own server response).
      await ApiService.refreshWallet();
      if (!mounted) return;
      setState(() => _phase = _Phase.paid);
      _checkAnim.forward();
      HapticFeedback.heavyImpact();
      return;
    }
    if (r.isSuccess && r.data == 'failed') {
      setState(() {
        _phase = _Phase.failed;
        _errorText =
            'The payment was not completed. No amount has been charged.';
      });
      return;
    }
    // pending / expired / unknown — honest "not confirmed" state.
    setState(() => _phase = _Phase.pending);
  }

  @override
  Widget build(BuildContext context) {
    if (!_paymentsLive) {
      // Honest unavailable state — nothing is charged or credited.
      return _SheetShell(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.goldTint,
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.4),
                ),
              ),
              child: Icon(
                Icons.payments_outlined,
                size: 34,
                color: AppColors.goldText,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Payments are not live yet',
              textAlign: TextAlign.center,
              style: ts(17.5, FontWeight.w900, AppColors.textPrimary),
            ),
            const SizedBox(height: 7),
            Text(
              'JazzCash and EasyPaisa payments will be available here as soon as payment services are connected. No amount has been charged.',
              textAlign: TextAlign.center,
              style: ts(
                13.5,
                FontWeight.w500,
                AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.itemTitle,
                      style: ts(13, FontWeight.w600, AppColors.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    AppConfig.money(widget.amountRs),
                    style: ts(13.5, FontWeight.w900, AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            GradientButton(
              label: 'Got it',
              onTap: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(height: 4),
          ],
        ),
      );
    }

    return _SheetShell(
      child: AnimatedSize(
        duration: AppMotion.med,
        curve: AppMotion.enter,
        child: switch (_phase) {
          _Phase.gateway => _gatewayView(),
          _Phase.creating => _workingView('Creating your order…'),
          _Phase.handoff => _handoffView(),
          _Phase.checking => _workingView(
            'Confirming with the server…',
            showCancel: true,
          ),
          _Phase.pending => _pendingView(),
          _Phase.paid => _paidView(),
          _Phase.failed => _failedView(),
        },
      ),
    );
  }

  Widget _gatewayView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose payment method',
          style: ts(17.5, FontWeight.w900, AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          '${widget.itemTitle} • ${AppConfig.money(widget.amountRs)}',
          style: ts(13, FontWeight.w600, AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        for (final g in PaymentGateway.values) ...[
          Pressable(
            onTap: () => setState(() => _gateway = g),
            child: AnimatedContainer(
              duration: AppMotion.fast,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: _gateway == g
                    ? AppColors.primarySoft
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _gateway == g ? AppColors.primary : AppColors.border,
                  width: _gateway == g ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet,
                    size: 21,
                    color: _gateway == g
                        ? AppColors.primary
                        : AppColors.textMuted,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      g.label,
                      style: ts(14.5, FontWeight.w800, AppColors.textPrimary),
                    ),
                  ),
                  AnimatedScale(
                    scale: _gateway == g ? 1 : 0.4,
                    duration: AppMotion.fast,
                    child: Icon(
                      Icons.check_circle,
                      size: 20,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        GradientButton(
          label: 'Continue to payment',
          icon: Icons.lock_outline,
          onTap: _createOrder,
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'Payments are processed securely by ${_gateway.label}.',
            style: ts(11, FontWeight.w500, AppColors.textMuted),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _workingView(String label, {bool showCancel = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              strokeWidth: 3.2,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(label, style: ts(14.5, FontWeight.w700, AppColors.textPrimary)),
          if (showCancel) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: ts(13, FontWeight.w700, AppColors.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _handoffView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primarySoft,
          ),
          child: Icon(
            Icons.open_in_new_rounded,
            size: 30,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Order created',
          style: ts(17, FontWeight.w900, AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          'Complete your payment on the ${_gateway.label} page. Your balance updates only after the payment is confirmed.',
          textAlign: TextAlign.center,
          style: ts(
            13.5,
            FontWeight.w500,
            AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 18),
        GradientButton(
          label: 'Pay with ${_gateway.label}',
          icon: Icons.payments,
          onTap: _openGateway,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel order',
            style: ts(13, FontWeight.w700, AppColors.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _pendingView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.goldTint,
          ),
          child: Icon(
            Icons.hourglass_top_rounded,
            size: 30,
            color: AppColors.goldText,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Payment not confirmed yet',
          style: ts(17, FontWeight.w900, AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          'The server has not confirmed this payment yet. If you have paid, wait a moment and check again — nothing is credited before confirmation.',
          textAlign: TextAlign.center,
          style: ts(
            13.5,
            FontWeight.w500,
            AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 18),
        GradientButton(
          label: 'Check again',
          icon: Icons.refresh,
          onTap: _checkStatus,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Close',
            style: ts(13, FontWeight.w700, AppColors.textSecondary),
          ),
        ),
      ],
    );
  }

  Widget _paidView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: CurvedAnimation(parent: _checkAnim, curve: Curves.elasticOut),
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.primaryGradient,
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 40,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Payment confirmed',
          style: ts(17.5, FontWeight.w900, AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          'Your ${widget.itemTitle} is now active.',
          textAlign: TextAlign.center,
          style: ts(13.5, FontWeight.w500, AppColors.textSecondary),
        ),
        const SizedBox(height: 18),
        GradientButton(
          label: 'Done',
          onTap: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _failedView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.rose.withValues(alpha: 0.10),
          ),
          child: Icon(
            Icons.error_outline_rounded,
            size: 32,
            color: AppColors.rose,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Payment could not be completed',
          style: ts(17, FontWeight.w900, AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          _errorText.isEmpty
              ? 'Something went wrong. No amount has been charged.'
              : _errorText,
          textAlign: TextAlign.center,
          style: ts(
            13.5,
            FontWeight.w500,
            AppColors.textSecondary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 18),
        GradientButton(
          label: 'Try again',
          onTap: () => setState(() => _phase = _Phase.gateway),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Close',
            style: ts(13, FontWeight.w700, AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}
