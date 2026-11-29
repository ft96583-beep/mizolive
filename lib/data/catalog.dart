import 'package:flutter/material.dart';

/// Data layer for the Mizo Live frontend.
///
/// Content collections (hosts, live rooms, chats, notifications,
/// transactions) start EMPTY — they are populated from the backend
/// API (see services/api_service.dart) and every screen renders a
/// professional empty state until real content arrives.
///
/// What lives here permanently is the app's own catalogue data:
/// the gift catalogue, coin packages and browse categories. Those
/// are product configuration, not sample content.

class Host {
  final String id;
  final String name;
  final String username;
  final int level;
  final int followers;
  final int seed;
  final String country;
  final bool verified;
  final String tagline;
  const Host({
    required this.id,
    required this.name,
    required this.username,
    required this.level,
    required this.followers,
    required this.seed,
    required this.country,
    required this.tagline,
    this.verified = false,
  });
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  /// Backend shape: GET /users/:id, nested inside rooms/threads.
  factory Host.fromJson(Map<String, dynamic> j) => Host(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? 'Host'}',
        username: '${j['username'] ?? ''}',
        level: (j['level'] as num?)?.toInt() ?? 1,
        followers: (j['followers'] as num?)?.toInt() ?? 0,
        seed: (j['seed'] as num?)?.toInt() ?? 2,
        country: '${j['country'] ?? 'PK'}',
        tagline: '${j['tagline'] ?? ''}',
        verified: j['verified'] == true,
      );
}

class LiveRoom {
  final String id;
  final Host host;
  final String title;
  final String category;
  final int viewers;
  final bool isAudio;
  final bool isPk;
  final int seed;

  /// Agora RTC channel for this room (Batch 13). The server sets
  /// `agora_channel` (the room id) on create; empty = derive from
  /// the room id. Both hosts of a PK share this ONE channel.
  final String channel;
  const LiveRoom({
    required this.id,
    required this.host,
    required this.title,
    required this.category,
    required this.viewers,
    required this.seed,
    this.isAudio = false,
    this.isPk = false,
    this.channel = '',
  });

  /// The channel the RTC join uses: the server's `agora_channel`
  /// when present, otherwise the room id itself.
  String get agoraChannel => channel.isNotEmpty ? channel : id;

  /// Backend shape: GET /rooms/live items.
  factory LiveRoom.fromJson(Map<String, dynamic> j) => LiveRoom(
        id: '${j['id'] ?? ''}',
        host: Host.fromJson((j['host'] as Map?)?.cast<String, dynamic>() ?? const {}),
        title: '${j['title'] ?? ''}',
        category: '${j['category'] ?? 'Chat'}',
        viewers: (j['viewers'] as num?)?.toInt() ?? 0,
        seed: (j['seed'] as num?)?.toInt() ?? 2,
        isAudio: j['isAudio'] == true,
        isPk: j['isPk'] == true,
        channel: '${j['agora_channel'] ?? j['channel'] ?? ''}',
      );
}

class GiftItem {
  final String id;
  final String name;
  final int coins;
  final IconData icon;
  final List<Color> colors;
  final GiftTier tier;

  /// Remote artwork the admin set for this gift (PNG/JPG/SVG URL).
  /// Null = the built-in icon circle is shown.
  final String? imageUrl;
  const GiftItem({
    required this.id,
    required this.name,
    required this.coins,
    required this.icon,
    required this.colors,
    required this.tier,
    this.imageUrl,
  });
}

enum GiftTier { classic, grand, luxury }

class ChatMsg {
  final String user;
  final String text;
  final int seed;
  final int level;
  final String? giftName;
  const ChatMsg({required this.user, required this.text, required this.seed, this.level = 3, this.giftName});
  bool get isGift => giftName != null;
}

class CoinPackage {
  final int coins;
  final int bonus;
  final int priceRs;
  final bool popular;
  const CoinPackage({required this.coins, required this.priceRs, this.bonus = 0, this.popular = false});

  /// Admin shape from GET /config -> `coin_packages`:
  /// {id, coins, bonus, price_rs}. `popular` is a display flag
  /// the admin may send; missing = not popular.
  static CoinPackage? fromJson(Map<String, dynamic> j) {
    final coins = (j['coins'] as num?)?.toInt();
    final price = (j['price_rs'] as num?)?.toInt() ?? (j['priceRs'] as num?)?.toInt();
    if (coins == null || price == null) return null;
    return CoinPackage(
      coins: coins,
      bonus: (j['bonus'] as num?)?.toInt() ?? 0,
      priceRs: price,
      popular: j['popular'] == true,
    );
  }

  Map<String, dynamic> toJson() => {'coins': coins, 'bonus': bonus, 'price_rs': priceRs, 'popular': popular};
}

/// One payout request, as returned by GET /wallet/payouts.
/// Status is the admin's decision: pending | approved |
/// rejected | paid (checker_approved maps to approved here).
class PayoutRequest {
  final String id;
  final int diamonds;
  final double pkrAmount;
  final String method;
  final String status;
  final String createdAt;
  const PayoutRequest({required this.id, required this.diamonds, required this.pkrAmount, required this.method, required this.status, required this.createdAt});

  factory PayoutRequest.fromJson(Map<String, dynamic> j) {
    final rawStatus = '${j['status'] ?? 'pending'}'.trim().toLowerCase();
    return PayoutRequest(
      id: '${j['id'] ?? ''}',
      diamonds: (j['diamonds'] as num?)?.toInt() ?? 0,
      pkrAmount: (j['pkr_amount'] as num?)?.toDouble() ?? (j['pkrAmount'] as num?)?.toDouble() ?? 0,
      method: '${j['method'] ?? ''}',
      status: rawStatus == 'checker_approved' ? 'approved' : rawStatus,
      createdAt: '${j['created_at'] ?? j['createdAt'] ?? ''}',
    );
  }
}

/// My referral stats (GET /referrals/mine) — how many joined,
/// how many counted, and coins earned. The reward amount itself
/// comes from the admin-set referral_reward_coins config key.
class ReferralStats {
  final int total;
  final int counted;
  final int pending;
  final int rejected;
  final int rewardCoinsEach;
  final int rewardTotal;
  const ReferralStats({required this.total, required this.counted, required this.pending, required this.rejected, required this.rewardCoinsEach, required this.rewardTotal});

  factory ReferralStats.fromJson(Map<String, dynamic> j) {
    return ReferralStats(
      total: (j['total'] as num?)?.toInt() ?? 0,
      counted: (j['counted'] as num?)?.toInt() ?? 0,
      pending: (j['pending'] as num?)?.toInt() ?? 0,
      rejected: (j['rejected'] as num?)?.toInt() ?? 0,
      rewardCoinsEach: (j['reward_coins_each'] as num?)?.toInt() ?? 0,
      rewardTotal: (j['reward_total'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One gift I received as a host (GET /gifts/received).
class GiftReceived {
  final String giftName;
  final int giftCoins;
  final int qty;
  final int totalCoins;
  final String senderName;
  final String createdAt;
  const GiftReceived({required this.giftName, required this.giftCoins, required this.qty, required this.totalCoins, required this.senderName, required this.createdAt});

  factory GiftReceived.fromJson(Map<String, dynamic> j) {
    return GiftReceived(
      giftName: '${j['gift_name'] ?? ''}',
      giftCoins: (j['gift_coins'] as num?)?.toInt() ?? 0,
      qty: (j['qty'] as num?)?.toInt() ?? 0,
      totalCoins: (j['total_coins'] as num?)?.toInt() ?? 0,
      senderName: '${j['sender_name'] ?? j['sender_username'] ?? ''}',
      createdAt: '${j['created_at'] ?? ''}',
    );
  }
}

/// My received-gifts history (GET /gifts/received) — items + total.
class GiftHistory {
  final List<GiftReceived> items;
  final int totalCoins;
  const GiftHistory({required this.items, required this.totalCoins});

  factory GiftHistory.fromJson(Map<String, dynamic> j) {
    final raw = j['items'];
    final items = raw is List
        ? raw.whereType<Map>().map((m) => GiftReceived.fromJson(m.cast<String, dynamic>())).toList()
        : <GiftReceived>[];
    return GiftHistory(
      items: items,
      totalCoins: (j['total_coins'] as num?)?.toInt() ?? 0,
    );
  }
}

class Txn {
  final String title;
  final String subtitle;
  final int amount;
  final bool isCredit;
  final bool isDiamond;
  final String when;

  /// Payout / top-up status when the server sends one
  /// (e.g. 'pending' | 'approved' | 'rejected' | 'paid').
  /// Empty for plain ledger rows that carry no status.
  final String status;
  const Txn({required this.title, required this.subtitle, required this.amount, required this.isCredit, required this.when, this.isDiamond = false, this.status = ''});

  /// Backend shape: GET /wallet/transactions items.
  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
        title: '${j['title'] ?? ''}',
        subtitle: '${j['subtitle'] ?? ''}',
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        isCredit: j['isCredit'] == true,
        isDiamond: j['isDiamond'] == true,
        when: '${j['when'] ?? ''}',
        status: '${j['status'] ?? ''}',
      );
}

class AppNotification {
  final String title;
  final String body;
  final String when;
  final IconData icon;
  final Color color;
  final bool unread;
  const AppNotification({required this.title, required this.body, required this.when, required this.icon, required this.color, this.unread = false});

  /// Device-local persistence (Fix 4): the Notifications page
  /// and the bell badge must survive a reload, so local events
  /// are stored as JSON. The icon is stored as a kind string:
  /// IconData's codePoint is @mustBeConst in this Flutter
  /// version, so neither a runtime codePoint nor a const map
  /// keyed by one can build an IconData.
  static String _iconKindFor(IconData icon) {
    if (icon == Icons.waving_hand_outlined) return 'wave';
    if (icon == Icons.chat_bubble_outline) return 'chat';
    if (icon == Icons.live_tv_outlined) return 'live_outlined';
    if (icon == Icons.mic_rounded) return 'mic';
    if (icon == Icons.card_giftcard) return 'gift';
    if (icon == Icons.person_add_alt_1) return 'follow';
    if (icon == Icons.login_rounded) return 'login';
    if (icon == Icons.live_tv) return 'live';
    if (icon == Icons.account_balance_wallet) return 'wallet';
    if (icon == Icons.workspace_premium) return 'vip';
    return 'bell';
  }

  static IconData _iconForKind(String kind) {
    switch (kind) {
      case 'wave':
        return Icons.waving_hand_outlined;
      case 'chat':
        return Icons.chat_bubble_outline;
      case 'live_outlined':
        return Icons.live_tv_outlined;
      case 'mic':
        return Icons.mic_rounded;
      case 'gift':
        return Icons.card_giftcard;
      case 'follow':
        return Icons.person_add_alt_1;
      case 'login':
        return Icons.login_rounded;
      case 'live':
        return Icons.live_tv;
      case 'wallet':
        return Icons.account_balance_wallet;
      case 'vip':
        return Icons.workspace_premium;
      default:
        return Icons.notifications;
    }
  }

  Map<String, dynamic> toJson() => {'title': title, 'body': body, 'when': when, 'icon': _iconKindFor(icon), 'color': color.value, 'unread': unread};

  factory AppNotification.fromLocal(Map<String, dynamic> j) {
    final colorValue = (j['color'] as num?)?.toInt() ?? 0xFF0D9488;
    return AppNotification(
      title: '${j['title'] ?? ''}',
      body: '${j['body'] ?? ''}',
      when: '${j['when'] ?? 'Just now'}',
      icon: _iconForKind('${j['icon'] ?? 'bell'}'),
      color: Color(colorValue),
      unread: j['unread'] == true,
    );
  }

  /// Backend shape: GET /notifications items. `kind` selects the icon.
  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final kind = '${j['kind'] ?? 'info'}';
    final (icon, color) = switch (kind) {
      'live' => (Icons.live_tv, const Color(0xFF00B34D)),
      'gift' => (Icons.card_giftcard, const Color(0xFFF5B301)),
      'follow' => (Icons.person_add_alt_1, const Color(0xFF0B7A5C)),
      'wallet' => (Icons.account_balance_wallet, const Color(0xFF0284C7)),
      'vip' => (Icons.workspace_premium, const Color(0xFF9A6200)),
      _ => (Icons.notifications, const Color(0xFF0D9488)),
    };
    return AppNotification(
      title: '${j['title'] ?? ''}',
      body: '${j['body'] ?? ''}',
      when: '${j['when'] ?? ''}',
      icon: icon,
      color: color,
      unread: j['unread'] == true,
    );
  }
}

class ChatThread {
  final Host peer;
  final String lastMessage;
  final String when;
  final int unread;
  final bool online;
  const ChatThread({required this.peer, required this.lastMessage, required this.when, this.unread = 0, this.online = false});

  /// Backend shape: GET /chats items.
  factory ChatThread.fromJson(Map<String, dynamic> j) => ChatThread(
        peer: Host.fromJson((j['peer'] as Map?)?.cast<String, dynamic>() ?? const {}),
        lastMessage: '${j['lastMessage'] ?? ''}',
        when: '${j['when'] ?? ''}',
        unread: (j['unread'] as num?)?.toInt() ?? 0,
        online: j['online'] == true,
      );
}

/// The official Mizo Live Team identity — sender of the pinned
/// welcome conversation every new account receives.
const Host teamHost = Host(
  id: 'mizolive-team',
  name: 'Mizo Live Team',
  username: '@mizolive',
  level: 50,
  followers: 0,
  seed: 4,
  country: 'PK',
  tagline: 'Official Mizo Live announcements',
  verified: true,
);

/// The pinned system conversation shown at the top of Chats once
/// an account's welcome thread has been created.
const ChatThread welcomeThread = ChatThread(
  peer: teamHost,
  lastMessage: 'Welcome to Mizo Live! Here is how everything works.',
  when: 'Welcome',
  online: true,
);

/// The welcome conversation itself: a greeting plus plain-language
/// instructions for the main things a new user can do. Read-only.
const List<String> welcomeMessages = [
  'Assalam-o-Alaikum, and welcome to Mizo Live! We are happy to have you here. This message explains, in a few short steps, how everything in the app works.',
  'WATCHING: On the Home tab you will find shows that are live right now. Tap any show to join it, chat with everyone, tap the heart to show love, and send gifts to support your favourite hosts. The Discover tab helps you find new hosts and categories.',
  'GOING LIVE: Tap the round green button in the middle of the bottom bar. Audio is selected by default, so you can start a voice-only room without any camera. Choose Video when you want to appear on camera — the app will ask for camera and microphone permission first.',
  'YOUR WALLET: Coins are used to send gifts. Recharge works with JazzCash and EasyPaisa, and coins are added only after your payment is confirmed — the app will always tell you honestly when a service is not connected yet. Hosts earn diamonds from gifts, which can be cashed out from the Wallet tab.',
  'PREMIUM CLUB: Premium members get golden frames, a profile badge, priority entry and priority support. You can see the plans any time from the Premium Club card on Home or your Profile.',
  'YOUR PROFILE: Make Mizo Live yours — open Profile, tap Edit, add your photo from your gallery, your name and a short bio. Stay kind, follow the community rules, and enjoy the shows!',
];

class AppData {
  // ---------- Live content (filled by the backend) ----------

  /// Hosts on the platform. Empty until the backend is connected.
  static const List<Host> hosts = [];

  /// Live rooms on the platform. Empty until the backend is connected.
  static const List<LiveRoom> rooms = [];

  /// The signed-in user's conversations. Empty until the backend
  /// is connected.
  static const List<ChatThread> threads = [];

  /// The signed-in user's notifications. Empty until the backend
  /// is connected.
  static const List<AppNotification> notifications = [];

  /// The signed-in user's wallet history. Real entries are added by
  /// backend wallet calls; nothing is pre-filled.
  static const List<Txn> transactions = [];

  // ---------- Product catalogue (app configuration) ----------

  static const List<String> categories = ['Popular', 'Following', 'New', 'Music', 'Chat', 'PK', 'Audio'];

  /// Browse tiles on Discover: (name, icon) pairs.
  static const List<({String name, IconData icon})> browseCategories = [
    (name: 'Music', icon: Icons.music_note),
    (name: 'Chat', icon: Icons.chat_bubble_outline),
    (name: 'PK Battles', icon: Icons.sports_mma),
    (name: 'Audio Rooms', icon: Icons.headphones),
    (name: 'Comedy', icon: Icons.sentiment_very_satisfied),
    (name: 'Poetry', icon: Icons.auto_stories),
    (name: 'Gaming', icon: Icons.sports_esports),
    (name: 'Dance', icon: Icons.nightlife),
  ];

  static const List<GiftItem> gifts = [
    GiftItem(id: 'g1', name: 'Rose', coins: 1, icon: Icons.local_florist, colors: [Color(0xFFF43F5E), Color(0xFFFB7185)], tier: GiftTier.classic),
    GiftItem(id: 'g2', name: 'Heart', coins: 5, icon: Icons.favorite, colors: [Color(0xFFEC4899), Color(0xFFF43F5E)], tier: GiftTier.classic),
    GiftItem(id: 'g3', name: 'Star', coins: 50, icon: Icons.star, colors: [Color(0xFFF5B301), Color(0xFFFFD34D)], tier: GiftTier.classic),
    GiftItem(id: 'g4', name: 'Teddy', coins: 99, icon: Icons.smart_toy, colors: [Color(0xFF8D6E63), Color(0xFFBCAAA4)], tier: GiftTier.classic),
    GiftItem(id: 'g5', name: 'Perfume', coins: 199, icon: Icons.spa, colors: [Color(0xFF06B6D4), Color(0xFF0FA47A)], tier: GiftTier.grand),
    GiftItem(id: 'g6', name: 'Diamond', coins: 499, icon: Icons.diamond, colors: [Color(0xFF67E8F9), Color(0xFF2563EB)], tier: GiftTier.grand),
    GiftItem(id: 'g7', name: 'Crown', coins: 100, icon: Icons.workspace_premium, colors: [Color(0xFFF5B301), Color(0xFFF59E0B)], tier: GiftTier.grand),
    GiftItem(id: 'g8', name: 'Sports Car', coins: 10, icon: Icons.directions_car, colors: [Color(0xFFF43F5E), Color(0xFFF59E0B)], tier: GiftTier.luxury),
    GiftItem(id: 'g9', name: 'Rocket', coins: 4999, icon: Icons.rocket_launch, colors: [Color(0xFFF59E0B), Color(0xFFE5484D)], tier: GiftTier.luxury),
    GiftItem(id: 'g10', name: 'Castle', coins: 9999, icon: Icons.castle, colors: [Color(0xFFEC4899), Color(0xFFF5B301)], tier: GiftTier.luxury),
    GiftItem(id: 'g11', name: 'Yacht', coins: 7499, icon: Icons.sailing, colors: [Color(0xFF06B6D4), Color(0xFF00B34D)], tier: GiftTier.luxury),
    GiftItem(id: 'g12', name: 'Lion', coins: 5999, icon: Icons.pets, colors: [Color(0xFFF59E0B), Color(0xFFEF4444)], tier: GiftTier.luxury),
  ];

  static const List<CoinPackage> coinPackages = [
    CoinPackage(coins: 100, priceRs: 55),
    CoinPackage(coins: 500, priceRs: 260),
    CoinPackage(coins: 1200, bonus: 100, priceRs: 590, popular: true),
    CoinPackage(coins: 3000, bonus: 400, priceRs: 1450),
    CoinPackage(coins: 6500, bonus: 1200, priceRs: 2990, popular: true),
    CoinPackage(coins: 15000, bonus: 3500, priceRs: 6750),
  ];

  static const List<Map<String, dynamic>> interests = [
    {'name': 'Music', 'icon': Icons.music_note},
    {'name': 'Comedy', 'icon': Icons.sentiment_very_satisfied},
    {'name': 'Poetry', 'icon': Icons.auto_stories},
    {'name': 'Gaming', 'icon': Icons.sports_esports},
    {'name': 'Dance', 'icon': Icons.nightlife},
    {'name': 'Chat', 'icon': Icons.chat_bubble},
    {'name': 'Sports', 'icon': Icons.sports_cricket},
    {'name': 'Fashion', 'icon': Icons.checkroom},
    {'name': 'Food', 'icon': Icons.restaurant},
    {'name': 'Travel', 'icon': Icons.flight},
    {'name': 'Tech', 'icon': Icons.devices},
    {'name': 'Qawwali', 'icon': Icons.library_music},
  ];

  static String formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }
}
