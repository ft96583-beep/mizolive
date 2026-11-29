import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// ============================================================
///  SECURE LOCAL STORE — Batch 14 (APK hardening)
/// ============================================================
/// A tiny key-value store for the few local records that hold
/// user-sensitive data (pending top-up requests carry the user's
/// transaction IDs). Batch 11 stored them in SharedPreferences
/// (plaintext XML in the app-private sandbox — other apps cannot
/// read it, but a rooted device / backup extraction could).
/// They now live in flutter_secure_storage (AES-256-GCM, key in
/// the Android Keystore) — the same store as the session token.
///
/// Platform calls are best-effort: on web / in tests (no
/// keystore channel) the values fall back to an in-memory map
/// for the session — they simply do not survive a restart there,
/// and nothing throws. The session token store
/// ([SecureTokenStore]) keeps its own strict behaviour.
/// ============================================================

class SecureLocalStore {
  SecureLocalStore._();

  static const FlutterSecureStorage _storage = const FlutterSecureStorage();
  static final Map<String, String> _memoryFallback = {};

  static Future<String?> read(String key) async {
    try {
      final v = await _storage.read(key: key);
      if (v != null) return v;
    } catch (_) {}
    return _memoryFallback[key];
  }

  static Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      _memoryFallback.remove(key);
    } catch (_) {
      _memoryFallback[key] = value;
    }
  }

  static Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
    _memoryFallback.remove(key);
  }
}
