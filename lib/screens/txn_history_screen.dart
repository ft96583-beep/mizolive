import 'dart:async';

import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../services/api_service.dart';
import '../services/security.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Wallet transaction history as a PROPER PAGE (Batch 8 — Hamza
/// video #6, H-24 / H-27).
///
/// One screen, three uses: Market's "Recent Transactions" (all),
/// Wallet's "Recharge history" (coins only) and Wallet's
/// "Cash-out history" (diamonds only). The rows come from GET
/// /wallet/transactions — empty state until the backend feeds it.
enum TxnHistoryFilter { all, recharge, cashout }

class TxnHistoryScreen extends StatefulWidget {
  final TxnHistoryFilter filter;
  const TxnHistoryScreen({super.key, this.filter = TxnHistoryFilter.all});

  @override
  State<TxnHistoryScreen> createState() => _TxnHistoryScreenState();
}

class _TxnHistoryScreenState extends State<TxnHistoryScreen> {
  List<Txn> _txns = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // Batch 14: financial records must never appear in a
    // screenshot / screen recording.
    unawaited(ScreenSecurity.setSecure(true));
    _load();
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final r = await ApiService.getTransactions();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.isSuccess) {
        final all = r.data ?? <Txn>[];
        _txns = switch (widget.filter) {
          TxnHistoryFilter.all => all,
          TxnHistoryFilter.recharge => all.where((t) => !t.isDiamond).toList(),
          TxnHistoryFilter.cashout => all.where((t) => t.isDiamond).toList(),
        };
      } else {
        _failed = true;
      }
    });
  }

  String get _title => switch (widget.filter) {
        TxnHistoryFilter.all => 'Recent Transactions',
        TxnHistoryFilter.recharge => 'Recharge history',
        TxnHistoryFilter.cashout => 'Cash-out history',
      };

  String get _emptySubtitle => switch (widget.filter) {
        TxnHistoryFilter.all => 'Your coin and diamond history will show here.',
        TxnHistoryFilter.recharge => 'Coin recharges will show here once you recharge.',
        TxnHistoryFilter.cashout => 'Diamond cash-outs will show here once you cash out.',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(_title, style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: CircularProgressIndicator(color: AppColors.primary),
              ),
            )
          : _failed
              ? EmptyStateView(
                  icon: Icons.wifi_off_rounded,
                  title: 'Could not load history',
                  subtitle: 'Something went wrong. Please try again.',
                  actionLabel: 'Retry',
                  onAction: _load,
                  iconSize: 52,
                )
              : _txns.isEmpty
                  ? EmptyStateView(
                      icon: Icons.receipt_long_outlined,
                      title: 'No transactions yet',
                      subtitle: _emptySubtitle,
                      iconSize: 52,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                      itemCount: _txns.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 9),
                      itemBuilder: (context, i) {
                        final t = _txns[i];
                        return FadeSlideIn(
                          index: i,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.border),
                              boxShadow: AppShadows.card,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: t.isDiamond ? const Color(0xFFE0F2FE) : AppColors.goldTint,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    t.isDiamond ? Icons.diamond : Icons.monetization_on_outlined,
                                    size: 19,
                                    color: t.isDiamond ? AppColors.sky : AppColors.goldText,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.title,
                                        style: ts(13.5, FontWeight.w800, AppColors.textPrimary),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${t.subtitle} • ${t.when}',
                                        style: ts(11, FontWeight.w600, AppColors.textMuted),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${t.isCredit ? '+' : '−'}${t.amount}',
                                  style: ts(13.5, FontWeight.w900, t.isCredit ? const Color(0xFF16A34A) : AppColors.textPrimary),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}
