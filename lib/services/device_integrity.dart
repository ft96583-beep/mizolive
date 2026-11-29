import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_config.dart';

/// ============================================================
///  DEVICE INTEGRITY — Batch 14 (APK hardening)
/// ============================================================
/// Runtime tamper checks, read from the native side over the
/// `mizolive/security` channel (MainActivity.kt):
///  • rooted — test-keys build, su binaries, Magisk traces,
///    `which su`, ro.debuggable / ro.secure props;
///  • emulator — generic fingerprints / models / hardware;
///  • debuggable — FLAG_DEBUGGABLE on the running APK (a release
///    build must never be debuggable; if it is, the APK was
///    rebuilt / tampered with);
///  • signature — SHA-256 of the APK signing certificate, checked
///    against the admin-set `expected_apk_signature_sha256` from
///    /config (empty = check skipped, e.g. before the fixed
///    release keystore exists).
///
/// A compromised device NEVER locks the app: the user can still
/// browse, watch and chat. Only money-moving actions (login,
/// top-up, cash-out, KYC submit) are refused, with an honest
/// message — see [SensitiveActionGate]. All native calls are
/// best-effort: a missing channel (web harness / tests) simply
/// reports "clean", so nothing breaks outside Android.
/// ============================================================

/// The result of one integrity assessment. Cached for the app
/// run — the native signals do not change while the app runs.
class IntegrityReport {
  final bool rooted;
  final bool emulator;
  final bool debuggable;
  final String signatureSha256;

  /// True when the APK signature was checked against an expected
  /// value and did NOT match (re-signed / tampered APK).
  final bool signatureMismatch;

  const IntegrityReport({
    this.rooted = false,
    this.emulator = false,
    this.debuggable = false,
    this.signatureSha256 = '',
    this.signatureMismatch = false,
  });

  bool get compromised => rooted || emulator || debuggable || signatureMismatch;

  /// Human-readable reasons (English — the app is English-first).
  List<String> get reasons {
    final out = <String>[];
    if (rooted) out.add('rooted device');
    if (emulator) out.add('emulator');
    if (debuggable) out.add('debuggable build');
    if (signatureMismatch) out.add('app signature mismatch');
    return out;
  }
}

class DeviceIntegrity {
  DeviceIntegrity._();

  static const MethodChannel _channel = MethodChannel('mizolive/security');

  static IntegrityReport? _cached;

  /// Test hook: when set, [assess] returns this instead of
  /// calling the native channel.
  @visibleForTesting
  static IntegrityReport? testOverride;

  static void clearCache() => _cached = null;

  /// Normalises a signature fingerprint for comparison:
  /// lowercase hex, colons / spaces / dashes stripped.
  static String normalizeSignatureHex(String raw) {
    return raw.toLowerCase().replaceAll(RegExp(r'[^0-9a-f]'), '');
  }

  /// True when an expected fingerprint is configured AND the
  /// running APK's fingerprint differs from it. Empty expected
  /// (or empty actual) = check skipped, never a mismatch.
  static bool isSignatureMismatch({required String expected, required String actual}) {
    final e = normalizeSignatureHex(expected);
    final a = normalizeSignatureHex(actual);
    if (e.isEmpty || a.isEmpty) return false;
    return e != a;
  }

  static Future<bool> _boolMethod(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> _stringMethod(String method) async {
    try {
      return await _channel.invokeMethod<String>(method) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Assesses the device once per app run (cached). Pass
  /// `forceRefresh: true` to re-check (used by tests).
  static Future<IntegrityReport> assess({bool forceRefresh = false}) async {
    if (testOverride != null) return testOverride!;
    if (_cached != null && !forceRefresh) return _cached!;
    final rooted = await _boolMethod('isRooted');
    final emulator = await _boolMethod('isEmulator');
    final debuggable = await _boolMethod('isDebuggable');
    final signature = await _stringMethod('signatureSha256');
    final mismatch = isSignatureMismatch(
      expected: AppConfig.expectedApkSignatureSha256,
      actual: signature,
    );
    _cached = IntegrityReport(
      rooted: rooted,
      emulator: emulator,
      debuggable: debuggable,
      signatureSha256: signature,
      signatureMismatch: mismatch,
    );
    return _cached!;
  }
}

/// Gate for money-moving actions. Returns true when the device
/// is clean; on a compromised device it shows an honest dialog
/// explaining why and returns false — the caller must abort the
/// action. The app itself is never locked: browsing, watching
/// and chatting keep working.
class SensitiveActionGate {
  SensitiveActionGate._();

  static Future<bool> requireSafe(BuildContext context, {String action = 'This action'}) async {
    final report = await DeviceIntegrity.assess();
    if (!report.compromised) return true;
    if (!context.mounted) return false;
    final reasons = report.reasons.join(', ');
    await showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Action not available'),
        content: Text(
          '$action is not available on this device ($reasons). '
          'For your safety, payments, cash-out and verification are blocked '
          'on rooted, emulated or modified devices. Please use the app on a '
          'normal Android phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return false;
  }
}
