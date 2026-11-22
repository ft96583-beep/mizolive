/// One manual top-up request (Batch 3).
///
/// The user pays on the payment app (JazzCash/EasyPaisa/bank) and
/// submits the transaction ID (numbers only) + a required screenshot. The request
/// goes to the admin for verification — coins are added ONLY after
/// the admin confirms the payment. The status is `pending` until
/// the server says otherwise; the app never marks it paid itself.
class TopUpRequest {
  final String id;
  final String methodId;
  final String methodName;
  final int amountRs;
  final int coins;
  final String transactionId;
  final bool hasScreenshot;
  final String status; // 'pending' | 'approved' | 'rejected'
  /// What the payment is for (Batch 5): 'recharge' | 'vip' |
  /// 'blue-tick'. The wallet list shows the item, not just an amount.
  final String purpose;
  final String itemTitle;
  final DateTime createdAt;
  const TopUpRequest({
    required this.id,
    required this.methodId,
    required this.methodName,
    required this.amountRs,
    required this.coins,
    required this.transactionId,
    this.hasScreenshot = false,
    this.status = 'pending',
    this.purpose = 'recharge',
    this.itemTitle = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'method_id': methodId,
        'method_name': methodName,
        'amount_rs': amountRs,
        'coins': coins,
        'transaction_id': transactionId,
        'has_screenshot': hasScreenshot,
        'status': status,
        'purpose': purpose,
        'item_title': itemTitle,
        'created_at': createdAt.toIso8601String(),
      };

  static TopUpRequest? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}';
    final methodId = '${j['method_id'] ?? ''}';
    final methodName = '${j['method_name'] ?? ''}';
    final amount = (j['amount_rs'] as num?)?.toInt();
    final coins = (j['coins'] as num?)?.toInt();
    final tid = '${j['transaction_id'] ?? ''}';
    final created = DateTime.tryParse('${j['created_at'] ?? ''}');
    if (id.isEmpty || methodId.isEmpty || amount == null || coins == null || tid.isEmpty || created == null) return null;
    return TopUpRequest(
      id: id,
      methodId: methodId,
      methodName: methodName,
      amountRs: amount,
      coins: coins,
      transactionId: tid,
      hasScreenshot: j['has_screenshot'] == true,
      status: '${j['status'] ?? 'pending'}',
      purpose: '${j['purpose'] ?? 'recharge'}',
      itemTitle: '${j['item_title'] ?? ''}',
      createdAt: created,
    );
  }
}
