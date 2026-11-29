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

/// One coin-selling offer on the Market. `badge` is 'Official',
/// 'New' or 'Old'. `isDemo` marks the seeded listings (Batch 4B:
/// users never post offers — only sellers do).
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

  /// Parses BOTH shapes: the device-local camelCase form
  /// (sellerName / priceRs / paymentMethod, persisted by
  /// AppState) AND the server snake_case form (seller_name /
  /// price_rs / payment_method, from GET /config
  /// `market_sellers` and GET /market/listings). Server rows
  /// are never demo — only an explicit isDemo flag marks one.
  factory MarketListing.fromJson(Map<String, dynamic> j) => MarketListing(
        id: '${j['id'] ?? ''}',
        sellerName: '${j['seller_name'] ?? j['sellerName'] ?? ''}',
        sellerHandle: '${j['seller_handle'] ?? j['sellerHandle'] ?? ''}',
        coins: (j['coins'] as num?)?.toInt() ?? 0,
        priceRs: (j['price_rs'] as num?)?.toInt() ?? (j['priceRs'] as num?)?.toInt() ?? 0,
        paymentMethod: '${j['payment_method'] ?? j['paymentMethod'] ?? 'Easypaisa'}',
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

/// One completed coin trade (Batch 4B, Boss: market history).
/// Trades are recorded here once real trading lands; until then
/// the history stays empty and the screen says so honestly.
class TradeRecord {
  final String id;
  final String sellerName;
  final int coins;
  final int priceRs;
  final int createdAtMs;

  const TradeRecord({required this.id, required this.sellerName, required this.coins, required this.priceRs, required this.createdAtMs});

  Map<String, dynamic> toJson() => {'id': id, 'sellerName': sellerName, 'coins': coins, 'priceRs': priceRs, 'createdAtMs': createdAtMs};

  static TradeRecord? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}';
    if (id.isEmpty) return null;
    return TradeRecord(
      id: id,
      sellerName: '${j['sellerName'] ?? ''}',
      coins: (j['coins'] as num?)?.toInt() ?? 0,
      priceRs: (j['priceRs'] as num?)?.toInt() ?? 0,
      createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}
