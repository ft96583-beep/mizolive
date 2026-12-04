import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_config.dart';
import '../data/chat_request.dart';
import '../services/device_integrity.dart';
import '../services/security.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// ID Transfer (Batch 3 — VidLive): send coins to another user
/// by ID / username / name. Suggested users have Send buttons.
/// The admin owns the feature: AppConfig.idTransferEnabled
/// (GET /config -> `id_transfer_enabled`) switches it ON/OFF —
/// when OFF the screen shows an honest off-state instead of a
/// form. A send really deducts the balance and is recorded in
/// the history; demo transfers are local until the backend
/// confirms real ones.
class IdTransferScreen extends StatefulWidget {
  /// Shown in the AppBar. Batch 6: coin sellers open the same
  /// flow as "Coin transfer".
  final String title;
  const IdTransferScreen({super.key, this.title = 'ID Transfer'});

  @override
  State<IdTransferScreen> createState() => _IdTransferScreenState();
}

class _IdTransferScreenState extends State<IdTransferScreen> {
  final _recipient = TextEditingController();
  final _amount = TextEditingController();

  /// Suggested users: accepted chat peers — Send fills the
  /// recipient field.
  List<(String, String)> get _suggested => [
        for (final r in AppState.instance.chatRequests)
          if (r.status == ChatRequestStatus.accepted) (r.peerName, r.peerUsername),
      ];

  @override
  void initState() {
    super.initState();
    // Batch 14: coin-transfer amounts + recipients must never
    // appear in a screenshot / screen recording.
    unawaited(ScreenSecurity.setSecure(true));
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(false));
    _recipient.dispose();
    _amount.dispose();
    super.dispose();
  }

  String _dateLabel(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${d.day}/${d.month}/${d.year}';
  }

  Future<void> _send() async {
    final amount = int.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      showAppSnack(context, 'Please enter the coins to send.');
      return;
    }
    // Batch 14 — tampered device (rooted / emulator / debug /
    // re-signed APK): money-moving actions are refused; the app
    // itself keeps working.
    if (!await SensitiveActionGate.requireSafe(context, action: 'Coin transfer')) return;
    if (!mounted) return;
    final to = _recipient.text.trim();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send coins?'),
        content: Text('Send $amount coins to $to? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Send')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final err = AppState.instance.sendIdTransfer(recipient: to, amountCoins: amount);
    if (!mounted) return;
    if (err != null) {
      showAppSnack(context, err);
      return;
    }
    // This point is unreachable while the backend contract is absent;
    // keep the form contents so the user can retry after deployment.
    showAppSnack(context, 'Transfer was not completed. No coins were deducted.');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(widget.title, style: ts(18, FontWeight.w900, AppColors.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
      ),
      body: AnimatedBuilder(
        animation: s,
        builder: (context, _) {
          // ---- Batch 6 (V1-F12): ID Transfer is only for
          // agency holders / official sellers — everyone else
          // gets an honest explanation, not the form.
          if (!s.canUseIdTransfer) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
              child: SurfaceCard(
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(16)),
                      child: Icon(Icons.swap_horiz_rounded, size: 26, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 13),
                    Text('ID transfer is for agencies & sellers', style: ts(15.5, FontWeight.w900, AppColors.textPrimary), textAlign: TextAlign.center),
                    const SizedBox(height: 6),
                    Text(
                      'Only agency holders and official coin sellers can transfer coins by ID. If you run an agency or sell coins, ask the admin to enable it for your account.',
                      style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }
          // ---- Admin switched it OFF ----
          if (!AppConfig.idTransferEnabled) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 28),
              child: SurfaceCard(
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(16)),
                      child: Icon(Icons.block_rounded, size: 26, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 13),
                    Text('ID transfer is turned off', style: ts(15.5, FontWeight.w900, AppColors.textPrimary)),
                    const SizedBox(height: 6),
                    Text(
                      'The admin has turned off ID transfer. Please check back later — no coins were sent.',
                      style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.5),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FadeSlideIn(
                  child: SurfaceCard(
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: AppColors.goldTint, borderRadius: BorderRadius.circular(12)),
                          child: Icon(Icons.monetization_on_outlined, size: 22, color: AppColors.goldText),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Your coins', style: ts(11.5, FontWeight.w700, AppColors.textMuted)),
                              Text('${s.coins}', style: ts(17, FontWeight.w900, AppColors.textPrimary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 1, child: SectionHeader(title: 'Send coins')),
                const SizedBox(height: 10),
                FadeSlideIn(
                  index: 2,
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _recipient,
                          textCapitalization: TextCapitalization.none,
                          decoration: const InputDecoration(labelText: 'Recipient ID or username', hintText: '@username or ML-10000', prefixIcon: Icon(Icons.person_outline, size: 20)),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _amount,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(labelText: 'Coins to send', hintText: 'e.g. 100', prefixIcon: Icon(Icons.monetization_on_outlined, size: 20)),
                        ),
                        const SizedBox(height: 13),
                        GradientButton(label: 'Send coins', icon: Icons.send_rounded, onTap: _send),
                        const SizedBox(height: 9),
                        Text('Coin transfers are recorded on this device. The backend\'s POST /id-transfers is an ID-ownership request, not a coin transfer, so no coins move on the server yet.', style: ts(11, FontWeight.w600, AppColors.textMuted, height: 1.4)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 3, child: SectionHeader(title: 'Suggested users')),
                const SizedBox(height: 10),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(
                    children: [
                      for (var i = 0; i < _suggested.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: AppColors.paletteFor(_suggested[i].$2.hashCode.abs()), begin: Alignment.topLeft, end: Alignment.bottomRight)),
                                alignment: Alignment.center,
                                child: Text(_suggested[i].$1.characters.first.toUpperCase(), style: ts(15, FontWeight.w900, Colors.white)),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_suggested[i].$1, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text(_suggested[i].$2, style: ts(11.5, FontWeight.w600, AppColors.textMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                              Pressable(
                                onTap: () => setState(() => _recipient.text = _suggested[i].$2),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                                  decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(999)),
                                  child: Text('Send', style: ts(12.5, FontWeight.w800, AppColors.primaryText)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i < _suggested.length - 1) const Divider(height: 1),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const FadeSlideIn(index: 4, child: SectionHeader(title: 'Recent transfers')),
                const SizedBox(height: 10),
                if (s.transferHistory.isEmpty)
                  FadeSlideIn(
                    index: 5,
                    child: SurfaceCard(
                      child: Text('No transfers yet — your sent coins will show up here.', style: ts(12.5, FontWeight.w500, AppColors.textSecondary, height: 1.45)),
                    ),
                  )
                else
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < s.transferHistory.length; i++) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(11)),
                                  child: Icon(Icons.send_rounded, size: 18, color: AppColors.primaryText),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(s.transferHistory[i].recipient, style: ts(13.5, FontWeight.w800, AppColors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      Text(_dateLabel(s.transferHistory[i].createdAtMs), style: ts(11, FontWeight.w600, AppColors.textMuted)),
                                    ],
                                  ),
                                ),
                                Text('-${s.transferHistory[i].amountCoins} coins', style: ts(13, FontWeight.w900, AppColors.textPrimary)),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(7)),
                                  child: Text('SENT', style: ts(9, FontWeight.w900, AppColors.primaryText, spacing: 0.6)),
                                ),
                              ],
                            ),
                          ),
                          if (i < s.transferHistory.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
