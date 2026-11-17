/// VidLive models (Batch 3): profile visitors, coin-market
/// listings and ID transfers. Visitors and market seeds are DEMO
/// data (labelled in the UI) until the backend connects; a user's
/// own market listings and transfers persist on the device.
class ProfileVisitor {
  final String name;
  final String handle;
  final String visitedLabel;
  final bool isDemo;
  const ProfileVisitor({required this.name, required this.handle, required this.visitedLabel, this.isDemo = true});
}

/// One coin-selling listing on the Market. `badge` is 'New',
/// 'Officially' or ''. `isDemo` marks the seeded listings; a
/// listing the user creates has isDemo false.
class MarketListing {
  final String id;
  final String sellerName;
  final String sellerHandle;
  final int coins;
  final int priceRs;
  final String paymentMethod;
  final String badge;
  final bool isDemo;
  const MarketListing({
    required this.id,
    required this.sellerName,
    required this.sellerHandle,
    required this.coins,
    required this.priceRs,
    this.paymentMethod = 'Easypaisa',
    this.badge = '',
    this.isDemo = true,
  });

  factory MarketListing.fromJson(Map<String, dynamic> j) => MarketListing(
        id: '${j['id'] ?? ''}',
        sellerName: '${j['sellerName'] ?? ''}',
        sellerHandle: '${j['sellerHandle'] ?? ''}',
        coins: (j['coins'] as num?)?.toInt() ?? 0,
        priceRs: (j['priceRs'] as num?)?.toInt() ?? 0,
        paymentMethod: '${j['paymentMethod'] ?? 'Easypaisa'}',
        badge: '${j['badge'] ?? ''}',
        isDemo: j['isDemo'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sellerName': sellerName,
        'sellerHandle': sellerHandle,
        'coins': coins,
        'priceRs': priceRs,
        'paymentMethod': paymentMethod,
        'badge': badge,
        'isDemo': isDemo,
      };
}

/// One ID transfer the user sent (coins to another user by ID /
/// username). Recorded on the device; the server confirms real
/// transfers once the backend connects.
class IdTransfer {
  final String id;
  final String recipient;
  final int amountCoins;
  final int createdAtMs;
  const IdTransfer({required this.id, required this.recipient, required this.amountCoins, required this.createdAtMs});

  factory IdTransfer.fromJson(Map<String, dynamic> j) => IdTransfer(
        id: '${j['id'] ?? ''}',
        recipient: '${j['recipient'] ?? ''}',
        amountCoins: (j['amountCoins'] as num?)?.toInt() ?? 0,
        createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'id': id, 'recipient': recipient, 'amountCoins': amountCoins, 'createdAtMs': createdAtMs};
}
