import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

/// Batch 12 — internet gate + config auto-sync.
///
/// Boss ka usool: app OFFLINE kaam nahi karti. Har auth submit
/// (login / register / OTP) se pehle internet check hota hai; agar
/// internet nahi hai to request bheji hi nahi jati — user ko aik
/// acha sa popup dikhta hai ("Internet Connect Nahi Hai") jis mein
/// Retry hota hai.
///
/// Dusra kaam: jab internet disconnect ho kar dobara connect ho,
/// [onReconnected] chalta hai (main.dart is mein /config dobara
/// fetch kar ke apply karta hai) — admin ki har tabdeeli (logo,
/// banners, prices, gifts, payment methods) app mein foran aa
/// jati hai, app restart ya app update ke baghair.
class ConnectivityService {
  ConnectivityService._();

  static final ConnectivityService instance = ConnectivityService._();

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _listening = false;
  bool _wasOffline = false;

  /// Stops listening (tests / app teardown only — the singleton
  /// normally listens for the whole app lifetime).
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    _listening = false;
  }

  /// Fires once when the device comes back online after having
  /// been offline (not on the first listen). Set by main.dart.
  VoidCallback? onReconnected;

  /// Test-only override (Batch 15 test fixes). When non-null,
  /// [isOnline] returns it at once without touching the platform
  /// channel — `connectivity_plus` has no implementation in
  /// flutter_test, so the real check never completes and its
  /// 5-second timeout timer is still pending when the test ends
  /// (the framework then fails the test). The app never sets it,
  /// so production behaviour is unchanged while it stays `null`.
  static bool? testOnline;

  static bool _isOnlineResult(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  /// True when the device has any network (wifi / mobile /
  /// ethernet). A captive portal (wifi connected, no real
  /// internet) yahan true de sakta hai — us surat mein asal API
  /// call apni SocketException se error dikhata hai.
  Future<bool> isOnline() async {
    final test = testOnline;
    if (test != null) return test;
    try {
      final results = await _connectivity.checkConnectivity().timeout(
        const Duration(seconds: 5),
      );
      return _isOnlineResult(results);
    } catch (_) {
      return false;
    }
  }

  /// Starts listening for connectivity changes. Idempotent.
  void startListening() {
    if (_listening) return;
    // Test-only: the platform event stream has no implementation
    // in flutter_test — subscribing throws MissingPluginException
    // while activating the stream. Tests drive connectivity
    // through `testOnline` instead, so there is nothing to listen
    // to. Production never sets `testOnline`, so this changes
    // nothing there.
    if (testOnline != null) return;
    _listening = true;
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      final online = _isOnlineResult(results);
      if (!online) {
        _wasOffline = true;
        return;
      }
      if (_wasOffline) {
        _wasOffline = false;
        onReconnected?.call();
      }
    });
  }

  /// The offline popup: title "Internet Connect Nahi Hai",
  /// message "Internet connect karein phir dobara try karein",
  /// Retry button (dobara check karta hai — internet aa gaya ho
  /// to popup band ho jata hai aur true milta hai; nahi aaya ho
  /// to popup khula rehta hai) aur Band karein button.
  /// Returns true only when the device is back online.
  static Future<bool> showOfflineDialog(BuildContext context) async {
    if (!context.mounted) return false;
    var checking = false;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => StatefulBuilder(
        builder: (bctx, setState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(Icons.wifi_off_rounded, size: 24),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Internet Connect Nahi Hai',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: const Text(
            'Internet connect karein phir dobara try karein.',
            style: TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dctx).pop(false),
              child: const Text('Band karein'),
            ),
            FilledButton(
              onPressed: checking
                  ? null
                  : () async {
                      setState(() => checking = true);
                      final online = await ConnectivityService.instance
                          .isOnline();
                      if (!bctx.mounted) return;
                      if (online) {
                        Navigator.of(dctx).pop(true);
                        return;
                      }
                      setState(() => checking = false);
                      ScaffoldMessenger.of(bctx).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Abhi bhi internet nahi hai — connect kar ke dobara try karein.',
                          ),
                        ),
                      );
                    },
              child: checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Dobara try karein'),
            ),
          ],
        ),
      ),
    );
    return result ?? false;
  }

  /// Gate for auth submits (login / register / OTP): online ho to
  /// true (aage barho); offline ho to popup dikha kar false
  /// (request bheji hi na jaye). Retry se internet aa jaye to
  /// true milta hai aur caller aage barh sakta hai.
  Future<bool> requireOnline(BuildContext context) async {
    if (await isOnline()) return true;
    if (!context.mounted) return false;
    return showOfflineDialog(context);
  }

  /// Gate for screen-open: screen khulte hi agar internet nahi
  /// hai to popup dikhao (user foran samajh jaye ke aage kuch
  /// nahi hoga jab tak internet na aaye). Returns true when
  /// online (or when the user dismissed the dialog after coming
  /// back online); false when still offline.
  Future<bool> gateOnOpen(BuildContext context) async {
    if (await isOnline()) return true;
    if (!context.mounted) return false;
    return showOfflineDialog(context);
  }
}
