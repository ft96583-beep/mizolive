import 'package:flutter/services.dart';

import 'api_service.dart';
import 'security.dart';

/// ============================================================
///  PAYMENT GATEWAY CONFIG  (merchant keys ki jagah)
/// ============================================================
/// Preferred design: merchant keys SERVER par rehte hain. Backend
/// order create karke `paymentUrl` deta hai aur app sirf us page
/// ko kholti hai — is liye aam tor par yahan kuch dalne ki
/// zaroorat nahi; sirf [ApiConfig.baseUrl] set karna kafi hai.
///
/// Agar gateway integration direct app se karna ho to keys
/// yahan dalein. Jab tak koi gateway configured nahi, payment
/// flows professional "not available yet" state dikhate hain —
/// jhoota success kabhi nahi banta.
/// ============================================================
enum PaymentGateway { jazzcash, easypaisa }

extension PaymentGatewayX on PaymentGateway {
  String get label => this == PaymentGateway.jazzcash ? 'JazzCash' : 'EasyPaisa';
  String get apiName => this == PaymentGateway.jazzcash ? 'jazzcash' : 'easypaisa';
}

class PaymentConfig {
  PaymentConfig._();

  // --- JazzCash merchant credentials (backend/direct use) ---
  static const String jazzcashMerchantId = '';
  static const String jazzcashPassword = '';
  static const String jazzcashIntegritySalt = '';

  // --- EasyPaisa merchant credentials (backend/direct use) ---
  static const String easypaisaStoreId = '';
  static const String easypaisaHashKey = '';

  /// True when this gateway's merchant keys are present.
  static bool gatewayConfigured(PaymentGateway g) => switch (g) {
        PaymentGateway.jazzcash => jazzcashMerchantId.isNotEmpty && jazzcashPassword.isNotEmpty && jazzcashIntegritySalt.isNotEmpty,
        PaymentGateway.easypaisa => easypaisaStoreId.isNotEmpty && easypaisaHashKey.isNotEmpty,
      };

  /// Payments can go live two ways: (a) the backend is connected
  /// and creates gateway orders server-side (preferred), or
  /// (b) a gateway is configured directly here.
  static bool get anyRouteConfigured => ApiConfig.isConfigured || gatewayConfigured(PaymentGateway.jazzcash) || gatewayConfigured(PaymentGateway.easypaisa);
}

/// What a checkout attempt ended as. `paid` is ONLY returned after
/// the server confirms the payment — never on the user's word and
/// never locally.
enum CheckoutOutcome { paid, unavailable, failed, pending, cancelled }

class CheckoutResult {
  final CheckoutOutcome outcome;
  final String message;
  final String? orderId;
  const CheckoutResult(this.outcome, {this.message = '', this.orderId});
}

/// Orchestrates the real payment flow:
///   1. POST /payments/orders  (backend creates the order and
///      returns the gateway payment page URL)
///   2. Gateway handoff — the payment page opens in the user's
///      browser/app via the platform channel (JazzCash/EasyPaisa)
///   3. GET /payments/orders/:id — the app asks the SERVER for
///      the final status; only a server "paid" applies changes.
class PaymentService {
  PaymentService._();

  static const MethodChannel _channel = MethodChannel('mizolive/payment');

  /// Opens the gateway payment page outside the app.
  /// Returns false when the platform could not open it.
  /// Batch 11: the URL is allowlisted first (https + gateway /
  /// own hosts) — a tampered paymentUrl never reaches the OS,
  /// and the native channel checks it again.
  static Future<bool> openPaymentPage(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !SafeLinks.isSafeExternalUrl(uri)) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Creates a payment order on the backend.
  /// Body: { kind, refId, amountRs, gateway }
  /// Returns the order ({orderId, paymentUrl, ...}) on success,
  /// `unavailable` when payments are not connected yet, or
  /// `error` when the backend call failed.
  static Future<ApiResult<Map<String, dynamic>>> createOrder({
    required String kind, // 'recharge' | 'vip' | 'gift'
    required String refId, // package id / plan id / gift id
    required int amountRs,
    required PaymentGateway gateway,
  }) async {
    if (!PaymentConfig.anyRouteConfigured) {
      return ApiResult.unavailable('Payments are not live yet.');
    }
    // Direct-gateway mode without a backend is not used to take
    // money from inside the app: order creation + confirmation
    // must be verifiable server-side, so an unconfigured backend
    // stays honestly unavailable even if keys are pasted here.
    if (!ApiConfig.isConfigured) {
      return ApiResult.unavailable('Payments are not live yet.');
    }
    return ApiService.createPaymentOrder(kind: kind, refId: refId, amountRs: amountRs, gateway: gateway.apiName);
  }

  /// Asks the server for an order's current status:
  /// 'paid' | 'pending' | 'failed' | 'expired'.
  static Future<ApiResult<String>> orderStatus(String orderId) => ApiService.paymentOrderStatus(orderId);
}
