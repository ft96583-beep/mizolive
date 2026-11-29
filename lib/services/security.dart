import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common.dart';

/// ============================================================
///  APP SECURITY — central helpers (Batch 11, APK hardening)
/// ============================================================
/// Every place that opens an external URL, stores a token, or
/// accepts a secret goes through here. The rules:
///  • external links: https only + allowlisted host (no
///    `javascript:`, `intent:`, `file:` or open-redirect hosts);
///  • tokens: never in SharedPreferences — secure storage only;
///  • secrets: never logged, never pasted into error messages;
///  • brute force: client-side throttling on login + OTP (the
///    server is the real gate — this only slows local guessing).
/// ============================================================

/// URL allowlist for anything the app opens outside itself.
///
/// `mizolive.store` — the app's own share links (referral / post /
/// profile). `wa.me` — WhatsApp share + profile WhatsApp button.
/// Facebook / Instagram / YouTube — profile social links (typed
/// by the user, opened from another user's profile). JazzCash /
/// EasyPaisa — gateway payment pages (the backend returns the
/// URL; the app never invents one). `api.mizolive.app` — the
/// future backend host (ApiConfig.baseUrl example); harmless
/// until the backend exists.
class SafeLinks {
  SafeLinks._();

  static const Set<String> _exactHosts = {
    'mizolive.store',
    'wa.me',
    'api.whatsapp.com',
    'api.mizolive.app',
  };

  /// Hosts whose subdomains are also trusted (e.g. www. / m.).
  static const Set<String> _subdomainHosts = {
    'facebook.com',
    'fb.com',
    'instagram.com',
    'youtube.com',
    'youtu.be',
    'jazzcash.com.pk',
    'easypaisa.com.pk',
    'mizolive.store',
  };

  static const Set<String> _socialHosts = {
    'facebook.com',
    'www.facebook.com',
    'fb.com',
    'www.fb.com',
    'instagram.com',
    'www.instagram.com',
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'youtu.be',
    'www.youtu.be',
  };

  static bool _hostAllowed(String host) {
    final h = host.toLowerCase();
    if (_exactHosts.contains(h)) return true;
    for (final base in _subdomainHosts) {
      if (h == base || h.endsWith('.$base')) return true;
    }
    return false;
  }

  /// True only for `https://` URLs on an allowlisted host.
  /// Everything else (http, javascript:, intent:, file:, unknown
  /// hosts, userinfo `https://evil@good/` tricks) is rejected.
  static bool isSafeExternalUrl(Uri uri) {
    if (uri.scheme != 'https') return false;
    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    return _hostAllowed(uri.host);
  }

  /// True only for `https://` URLs (any host) — used for media
  /// (post videos). The media CDN host is the backend's, unknown
  /// until it is connected; the scheme gate is what matters here.
  static bool isSafeMediaUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    if (uri.userInfo.isNotEmpty) return false;
    return true;
  }

  /// True for a profile social link: https + Facebook / Instagram
  /// / YouTube host only. Empty counts as valid (the field is
  /// optional — empty means "no link").
  static bool isValidSocialUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return true;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    if (uri.userInfo.isNotEmpty) return false;
    return _socialHosts.contains(uri.host.toLowerCase());
  }

  /// True for a `mailto:` link with a well-formed address.
  static bool isValidMailto(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'mailto') return false;
    final address = uri.path.trim();
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address);
  }

  /// Opens an external URL only after the allowlist check.
  /// Returns true when the OS accepted it. Blocked or failed
  /// opens show an honest message instead of failing silently.
  /// Allowed: https (allowlisted host), sms: (share sheet),
  /// mailto: (validated address).
  static Future<bool> openSafeLink(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) {
      if (context.mounted) showAppSnack(context, 'That link does not look right.');
      return false;
    }
    var allowed = false;
    if (uri.scheme == 'https') {
      allowed = isSafeExternalUrl(uri);
    } else if (uri.scheme == 'sms') {
      allowed = true; // Share sheet only — no host, no payload beyond the app's own link text.
    } else if (uri.scheme == 'mailto') {
      allowed = isValidMailto(rawUrl);
    }
    if (!allowed) {
      if (context.mounted) showAppSnack(context, 'That link was blocked for safety.');
      return false;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) showAppSnack(context, 'Could not open the link.');
      return ok;
    } catch (_) {
      if (context.mounted) showAppSnack(context, 'Could not open the link.');
      return false;
    }
  }
}

/// Client-side brute-force throttle (login + OTP).
///
/// 5 consecutive failures → 60-second lockout. In-memory only:
/// the server is the real gate once the backend is connected;
/// this only stops rapid local guessing (and, in review mode,
/// never triggers — any complete code is accepted there).
class AttemptThrottle {
  final int maxAttempts;
  final Duration lockout;
  int _failures = 0;
  DateTime? _lockedUntil;

  AttemptThrottle({this.maxAttempts = 5, this.lockout = const Duration(seconds: 60)});

  bool get isLocked => _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  int get lockoutSecondsLeft {
    if (!isLocked) return 0;
    return _lockedUntil!.difference(DateTime.now()).inSeconds + 1;
  }

  int get failures => _failures;

  void recordFailure() {
    _failures++;
    if (_failures >= maxAttempts) {
      _lockedUntil = DateTime.now().add(lockout);
      _failures = 0;
    }
  }

  void reset() {
    _failures = 0;
    _lockedUntil = null;
  }
}

/// Native screen security via the `mizolive/security` channel
/// (MainActivity.kt): FLAG_SECURE (no screenshots / screen
/// recording while a sensitive screen is on top) and root
/// detection. All calls are best-effort — a missing channel
/// (web test harness) simply does nothing.
class ScreenSecurity {
  ScreenSecurity._();

  static const MethodChannel _channel = MethodChannel('mizolive/security');

  /// Reference-counted FLAG_SECURE: nested secure screens (e.g.
  /// Wallet → Cash-out) each hold one reference; the flag clears
  /// only when the last one leaves, so popping back to another
  /// secure screen never briefly unprotects it.
  static int _secureRefs = 0;

  static Future<void> setSecure(bool secure) async {
    if (secure) {
      _secureRefs++;
    } else {
      _secureRefs = (_secureRefs - 1).clamp(0, 1 << 30);
    }
    try {
      await _channel.invokeMethod('setSecure', {'secure': _secureRefs > 0});
    } catch (_) {
      // Web harness / missing channel — nothing to protect.
    }
  }

  /// True when the device looks rooted (test-keys build, su
  /// binary, Superuser/Magisk traces). Advisory only — the app
  /// warns, it does not lock the user out.
  static Future<bool> isRooted() async {
    try {
      final v = await _channel.invokeMethod<bool>('isRooted');
      return v ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// ============================================================
///  OBFUSCATED ENDPOINTS — Batch 14 (APK hardening)
/// ============================================================
/// Dart/R8 obfuscation hides symbol names but NOT string
/// literals — the money endpoints would sit in libapp.so as
/// plain text for anyone who runs `strings` on the APK. The
/// five money/sensitive paths below are stored XOR-encoded and
/// decoded at runtime, so a plain `strings` scan finds nothing.
/// This is NOT encryption and NOT a substitute for the server
/// checks (the backend enforces every money rule) — it only
/// raises the cost of static APK snooping. The key is a fixed
/// in-code constant: anyone determined enough to decompile the
/// app can find it — which is exactly why no secret ever lives
/// in the APK at all (tokens come from the server, keys stay in
/// the Keystore). Generated with the XOR key 'M1z0-L1v3-S3c'.
class Obfuscated {
  Obfuscated._();

  static const List<int> _key = <int>[77, 49, 122, 48, 45, 76, 49, 118, 51, 45, 83, 51, 99];

  static String decode(List<int> encoded) {
    final out = <int>[];
    for (var i = 0; i < encoded.length; i++) {
      out.add(encoded[i] ^ _key[i % _key.length]);
    }
    return String.fromCharCodes(out);
  }

  /// Test/verification helper: encodes a plain path with the
  /// same key (used only by tests — never in app code).
  static List<int> encodeForTest(String plain) {
    final bytes = plain.codeUnits;
    return <int>[for (var i = 0; i < bytes.length; i++) bytes[i] ^ _key[i % _key.length]];
  }
}

/// Money/sensitive API paths — never written as plain strings
/// in api_service.dart (see [Obfuscated]).
class SecureEndpoints {
  SecureEndpoints._();

  static const topUp = <int>[98, 70, 27, 92, 65, 41, 69, 89, 71, 66, 35, 70, 19, 96, 67, 31, 65, 88, 41, 66, 2, 64];
  static const payout = <int>[98, 70, 27, 92, 65, 41, 69, 89, 67, 76, 42, 92, 22, 57, 28, 8, 85, 92, 57, 84, 5, 71];
  static const verificationBuy = <int>[98, 71, 31, 66, 68, 42, 88, 21, 82, 89, 58, 92, 13, 98, 83, 15, 73];
  static const kycSubmit = <int>[98, 90, 3, 83, 2, 63, 68, 20, 94, 68, 39];
  static const agoraToken = <int>[98, 80, 29, 95, 95, 45, 30, 2, 92, 70, 54, 93];

  static String get topUpPath => Obfuscated.decode(topUp);
  static String get payoutPath => Obfuscated.decode(payout);
  static String get verificationBuyPath => Obfuscated.decode(verificationBuy);
  static String get kycSubmitPath => Obfuscated.decode(kycSubmit);
  static String get agoraTokenPath => Obfuscated.decode(agoraToken);
}

/// NOTE: FLAG_SECURE is applied from each sensitive screen's
/// initState/dispose (login, OTP, KYC, wallet, cash-out) via
/// [ScreenSecurity.setSecure] — a wrapper widget would double
/// the reference count on navigation, so screens call it
/// directly instead.
