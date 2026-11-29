import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/services/certificate_pinning.dart';
import 'package:mizolive/services/device_integrity.dart';
import 'package:mizolive/services/secure_store.dart';
import 'package:mizolive/services/security.dart';

/// Batch 14 — APK hardening tests (pure logic + channel mocks).
/// Nothing here touches the network, the keystore, or a device.

const _fakePem =
    '-----BEGIN CERTIFICATE-----\nMIIBhTCCASugAwIBAgIUQ3V4YW1wbGUwCgYIKoZIzj0EAwIw\n-----END CERTIFICATE-----';
const _fakePem2 =
    '-----BEGIN CERTIFICATE-----\nMIIBhTCCASugAwIBAgIURGlmZmVyZW50CgYIKoZIzj0EAwIw\n-----END CERTIFICATE-----';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DeviceIntegrity.testOverride = null;
    DeviceIntegrity.clearCache();
    AppConfig.expectedApkSignatureSha256 = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('mizolive/security'), null);
  });

  group('Obfuscated endpoints', () {
    test('decode to the real money paths', () {
      expect(SecureEndpoints.topUpPath, '/wallet/topup-requests');
      expect(SecureEndpoints.payoutPath, '/wallet/payout-request');
      expect(SecureEndpoints.verificationBuyPath, '/verification/buy');
      expect(SecureEndpoints.kycSubmitPath, '/kyc/submit');
      expect(SecureEndpoints.agoraTokenPath, '/agora/token');
    });

    test('encode/decode round-trips', () {
      for (final path in ['/wallet/topup-requests', '/agora/token', '/kyc/submit']) {
        expect(Obfuscated.decode(Obfuscated.encodeForTest(path)), path);
      }
    });

    test('encoded bytes do not contain the plain path', () {
      // A `strings` scan of the APK must not find the path.
      const bytes = SecureEndpoints.topUp;
      final asText = String.fromCharCodes(bytes);
      expect(asText.contains('/wallet/topup-requests'), isFalse);
      expect(asText.contains('topup'), isFalse);
    });
  });

  group('Signature checks', () {
    test('normalize strips colons/spaces/dashes, lowercases', () {
      expect(DeviceIntegrity.normalizeSignatureHex('AA:BB-cc dd'), 'aabbccdd');
      expect(DeviceIntegrity.normalizeSignatureHex(''), '');
    });

    test('mismatch logic', () {
      // Match (different formatting, same value) = no mismatch.
      expect(
        DeviceIntegrity.isSignatureMismatch(expected: 'AA:BB:CC', actual: 'aabbcc'),
        isFalse,
      );
      // Different value = mismatch.
      expect(
        DeviceIntegrity.isSignatureMismatch(expected: 'aabbcc', actual: 'ddeeff'),
        isTrue,
      );
      // No expected value (or no actual) = check skipped, never a mismatch.
      expect(DeviceIntegrity.isSignatureMismatch(expected: '', actual: 'aabbcc'), isFalse);
      expect(DeviceIntegrity.isSignatureMismatch(expected: 'aabbcc', actual: ''), isFalse);
    });
  });

  group('CertificatePinner', () {
    test('PEM validation', () {
      expect(CertificatePinner.isValidPem(_fakePem), isTrue);
      expect(CertificatePinner.isValidPem('not a cert'), isFalse);
      expect(CertificatePinner.isValidPem(''), isFalse);
      expect(CertificatePinner.isValidPem('-----BEGIN CERTIFICATE----- only'), isFalse);
    });

    test('fingerprint is 64 lowercase hex, differs per cert', () {
      final f1 = CertificatePinner.fingerprintOfPem(_fakePem);
      final f2 = CertificatePinner.fingerprintOfPem(_fakePem2);
      expect(f1.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(f1), isTrue);
      expect(f1, isNot(f2));
      expect(CertificatePinner.fingerprintOfPem('garbage'), '');
      expect(CertificatePinner.fingerprintOfPem(''), '');
    });

    test('learnPin accepts only real PEMs', () async {
      await CertificatePinner.forgetPin();
      expect(CertificatePinner.hasPin, isFalse);
      CertificatePinner.learnPin('garbage');
      expect(CertificatePinner.hasPin, isFalse);
      CertificatePinner.learnPin(_fakePem);
      expect(CertificatePinner.hasPin, isTrue);
      expect(CertificatePinner.pinnedPem, _fakePem);
      await CertificatePinner.forgetPin();
      expect(CertificatePinner.hasPin, isFalse);
    });

    test('money-call policy (fail-closed)', () {
      // Demo mode (no backend): allowed — money calls fail on
      // their own with "unavailable", nothing moves.
      expect(CertificatePinner.moneyCallAllowed(backendConfigured: false, pinKnown: false), isTrue);
      expect(CertificatePinner.moneyCallAllowed(backendConfigured: false, pinKnown: true), isTrue);
      // Live backend + pin known: allowed (calls run pinned).
      expect(CertificatePinner.moneyCallAllowed(backendConfigured: true, pinKnown: true), isTrue);
      // Live backend + NO pin: BLOCKED — fail-closed.
      expect(CertificatePinner.moneyCallAllowed(backendConfigured: true, pinKnown: false), isFalse);
    });
  });

  group('DeviceIntegrity via mocked channel', () {
    Future<void> mockChannel({bool rooted = false, bool emulator = false, bool debuggable = false, String signature = ''}) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('mizolive/security'), (MethodCall call) async {
        switch (call.method) {
          case 'isRooted':
            return rooted;
          case 'isEmulator':
            return emulator;
          case 'isDebuggable':
            return debuggable;
          case 'signatureSha256':
            return signature;
          default:
            return null;
        }
      });
    }

    test('clean device reports clean', () async {
      await mockChannel();
      final r = await DeviceIntegrity.assess();
      expect(r.compromised, isFalse);
      expect(r.reasons, isEmpty);
    });

    test('rooted device reports compromised', () async {
      await mockChannel(rooted: true);
      final r = await DeviceIntegrity.assess();
      expect(r.compromised, isTrue);
      expect(r.reasons, contains('rooted device'));
    });

    test('emulator and debuggable report compromised', () async {
      await mockChannel(emulator: true);
      expect((await DeviceIntegrity.assess(forceRefresh: true)).reasons, contains('emulator'));
      await mockChannel(debuggable: true);
      expect((await DeviceIntegrity.assess(forceRefresh: true)).reasons, contains('debuggable build'));
    });

    test('signature mismatch only when an expected value is set', () async {
      await mockChannel(signature: 'aabbccddeeff');
      // No expected value configured = check skipped.
      expect((await DeviceIntegrity.assess()).signatureMismatch, isFalse);
      // Expected value set and different = mismatch.
      AppConfig.expectedApkSignatureSha256 = '001122334455';
      expect((await DeviceIntegrity.assess(forceRefresh: true)).signatureMismatch, isTrue);
      expect((await DeviceIntegrity.assess()).compromised, isTrue);
      // Expected value set and matching = clean.
      AppConfig.expectedApkSignatureSha256 = 'aabbccddeeff';
      final ok = await DeviceIntegrity.assess(forceRefresh: true);
      expect(ok.signatureMismatch, isFalse);
      expect(ok.compromised, isFalse);
    });
  });

  group('SensitiveActionGate', () {
    testWidgets('refuses on a compromised device', (tester) async {
      DeviceIntegrity.testOverride = const IntegrityReport(rooted: true);
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await SensitiveActionGate.requireSafe(context, action: 'Cash-out');
              },
              child: const Text('Go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Action not available'), findsOneWidget);
      expect(find.textContaining('rooted device'), findsOneWidget);
      // The gate only returns once the dialog is dismissed.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('allows on a clean device', (tester) async {
      DeviceIntegrity.testOverride = const IntegrityReport();
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await SensitiveActionGate.requireSafe(context, action: 'Cash-out');
              },
              child: const Text('Go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.text('Action not available'), findsNothing);
    });
  });

  group('SecureLocalStore', () {
    test('write/read round-trip (memory fallback in tests)', () async {
      await SecureLocalStore.write('batch14_test_key', '{"tid":"123456"}');
      expect(await SecureLocalStore.read('batch14_test_key'), '{"tid":"123456"}');
      await SecureLocalStore.delete('batch14_test_key');
      expect(await SecureLocalStore.read('batch14_test_key'), isNull);
    });
  });
}
