import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// ============================================================
///  CERTIFICATE PINNING — Batch 14 (APK hardening)
/// ============================================================
/// How pinning actually works in this app (Dart's HttpClient
/// only calls `badCertificateCallback` when the platform
/// REJECTS a chain, so a SHA-256 fingerprint check there can
/// never enforce a pin on a platform-trusted cert — the only
/// real Dart-side mechanism is a [SecurityContext] that trusts
/// ONLY the pinned certificate):
///
///  1. BOOTSTRAP: GET /config is fetched with the platform trust
///     store (the backend is not pinned yet — chicken and egg).
///     The backend returns `ssl_cert_pem` = the PEM of the live
///     leaf certificate (admin sets it from the Hostinger cert).
///  2. LEARN (TOFU): the PEM is validated (must contain a
///     certificate block), kept in memory and persisted in secure
///     storage, so the pin survives restarts. A new config PEM
///     replaces the stored one — certificate rotation works
///     because the bootstrap fetch is never pinned.
///  3. ENFORCE: every later HttpClient is built on a
///     SecurityContext trusting ONLY the pinned PEM, with
///     `badCertificateCallback => false`. Any other chain — even
///     a "valid" one from a public CA — is rejected.
///  4. FAIL-CLOSED: while the backend is configured but NO pin
///     has been learned yet, money-moving calls (top-up, payout,
///     verification buy, KYC submit, payment orders, gift sends)
///     are refused with a clear error instead of silently
///     running on platform trust. Reads (config, rooms, wallet
///     view) still work — they are the bootstrap path.
///     A fake pin is never pasted: an unmatched pin bricks every
///     call, so the PEM must come from the live certificate only.
///
/// The compile-time override [ApiConfig.pinnedCertificatePem]
/// still wins when set (Batch 11 scaffolding) — the learned PEM
/// is used only when it is empty.
/// ============================================================

class CertificatePinner {
  CertificatePinner._();

  static const _storeKey = 'mizolive_ssl_pin_pem';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static String _pem = '';
  static bool _loadedStored = false;

  /// The PEM currently enforced ('' = no pin learned yet).
  static String get pinnedPem => _pem;

  static bool get hasPin => _pem.isNotEmpty;

  /// A PEM is usable only if it actually holds a certificate.
  static bool isValidPem(String pem) {
    final t = pem.trim();
    return t.contains('-----BEGIN CERTIFICATE-----') && t.contains('-----END CERTIFICATE-----');
  }

  /// SHA-256 fingerprint (lowercase hex) of a PEM certificate.
  /// Used to check that the pin the admin set really is the live
  /// Hostinger certificate (`openssl x509 -fingerprint -sha256`
  /// must print the same value). '' when the PEM is unusable.
  static String fingerprintOfPem(String pem) {
    try {
      final body = pem
          .replaceAll('-----BEGIN CERTIFICATE-----', '')
          .replaceAll('-----END CERTIFICATE-----', '')
          .replaceAll(RegExp(r'\s'), '');
      if (body.isEmpty) return '';
      final der = base64Decode(body);
      return sha256.convert(der).toString();
    } catch (_) {
      return '';
    }
  }

  /// Learns a pin from /config. Invalid input is ignored (never
  /// stored, never enforced). The write to secure storage is
  /// fire-and-forget — a busy keystore must not break config.
  static void learnPin(String? pem) {
    if (pem == null) return;
    final clean = pem.trim();
    if (clean.isEmpty || !isValidPem(clean)) return;
    if (clean == _pem) return;
    _pem = clean;
    unawaited(_storage.write(key: _storeKey, value: clean).catchError((_) {}));
  }

  /// Restores a previously learned pin from secure storage.
  /// Called once at startup (ApiService.init). Best-effort.
  static Future<void> loadStoredPin() async {
    if (_loadedStored) return;
    _loadedStored = true;
    try {
      final stored = await _storage.read(key: _storeKey);
      if (stored != null && isValidPem(stored)) _pem = stored.trim();
    } catch (_) {}
  }

  /// Test / rotation helper: forgets the in-memory pin (the
  /// stored copy is left alone unless [clearStored] is set).
  static Future<void> forgetPin({bool clearStored = false}) async {
    _pem = '';
    if (clearStored) {
      try {
        await _storage.delete(key: _storeKey);
      } catch (_) {}
    }
  }

  /// Money-call policy (pure — unit-tested):
  ///  • backend not configured (demo mode): allowed — money
  ///    calls return "unavailable" on their own, nothing moves;
  ///  • configured + pin known: allowed (calls run pinned);
  ///  • configured + NO pin: BLOCKED — fail-closed, the caller
  ///    shows the clear error instead of sending money over
  ///    unpinned trust.
  static bool moneyCallAllowed({required bool backendConfigured, required bool pinKnown}) {
    if (!backendConfigured) return true;
    return pinKnown;
  }

  static const String pinMissingMessage =
      'Secure connection is not set up yet. The server certificate pin is missing — please contact support.';
}
