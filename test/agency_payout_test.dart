import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/data/catalog.dart';
import 'package:mizolive/data/vidlive.dart';
import 'package:mizolive/screens/agency_screen.dart';
import 'package:mizolive/services/api_service.dart';
import 'package:mizolive/services/support_service.dart';

// Agency + payout + admin-control wiring (2026-11-29).
// Pure parsing/config tests on purpose — no network is touched
// here; the live backend is never called from unit tests.
void main() {
  test('coin_packages parse from /config (admin prices win)', () {
    AppConfig.applyFromJson({
      'coin_packages': [
        {'id': 'coins-100', 'coins': 100, 'bonus': 0, 'price_rs': 55},
        {'id': 'coins-1200', 'coins': 1200, 'bonus': 100, 'price_rs': 590},
        {'id': 'coins-9999', 'coins': 9999, 'bonus': 500, 'price_rs': 4999},
      ],
    });
    expect(AppConfig.coinPackages.length, 3);
    expect(AppConfig.coinPackages[2].coins, 9999);
    expect(AppConfig.coinPackages[2].bonus, 500);
    expect(AppConfig.coinPackages[2].priceRs, 4999);
  });

  test('CoinPackage.fromJson rejects rows without coins or price', () {
    expect(CoinPackage.fromJson({'coins': 100}), isNull);
    expect(CoinPackage.fromJson({'price_rs': 55}), isNull);
    expect(CoinPackage.fromJson({'coins': 100, 'price_rs': 55})?.coins, 100);
  });

  test('payout_methods parse from /config (admin methods win)', () {
    AppConfig.applyFromJson({
      'payout_methods': [
        {'id': 'jazzcash', 'name': 'JazzCash', 'kind': 'wallet', 'account_label': 'JazzCash number', 'brand_color': 'E4002B', 'logo_asset': 'assets/brand/jazzcash.png'},
        {'id': 'bank-meezan', 'name': 'Meezan Bank', 'kind': 'bank', 'account_label': 'Bank account number', 'brand_color': '006B54', 'logo_asset': 'assets/brand/bank.png'},
      ],
    });
    expect(AppConfig.payoutMethods.length, 2);
    expect(AppConfig.payoutMethods.first.id, 'jazzcash');
    expect(AppConfig.payoutMethods.last.kind, 'bank');
  });

  test('PayoutMethod.fromJson defaults unknown kind to wallet', () {
    final m = PayoutMethod.fromJson({'id': 'x', 'name': 'X', 'kind': 'crypto'});
    expect(m?.kind, 'wallet');
    expect(PayoutMethod.fromJson({'id': '', 'name': 'X'}), isNull);
  });

  test('vip_tiers parse from /config (server prices, not 299/599)', () {
    AppConfig.applyFromJson({
      'vip_tiers': [
        {'id': 'vip-silver', 'name': 'Silver', 'price_rs': 499, 'perks': ['Silver frame', 'Profile badge']},
        {'id': 'vip-gold', 'name': 'Gold', 'price_rs': 999, 'perks': ['Gold frame']},
        {'id': 'vip-diamond', 'name': 'Diamond', 'price_rs': 1999, 'perks': ['Diamond frame']},
      ],
    });
    expect(AppConfig.vipTiers.map((t) => t.priceRs).toList(), [499, 999, 1999]);
    expect(AppConfig.vipTiers.first.perks, contains('Silver frame'));
  });

  test('levels_seats parse from /config and drive seatsForLevel', () {
    AppConfig.applyFromJson({
      'levels_seats': [
        {'min_level': 1, 'max_level': 9, 'seats': 2},
        {'min_level': 10, 'max_level': 19, 'seats': 4},
        {'min_level': 20, 'max_level': 29, 'seats': 8},
        {'min_level': 30, 'max_level': 39, 'seats': 16},
        {'min_level': 40, 'max_level': 999, 'seats': 32},
      ],
    });
    expect(AppConfig.seatsForLevel(1), 2);
    expect(AppConfig.seatsForLevel(15), 4);
    expect(AppConfig.seatsForLevel(25), 8);
    expect(AppConfig.seatsForLevel(35), 16);
    expect(AppConfig.seatsForLevel(50), 32);
  });

  test('startup-enforcement keys parse from /config', () {
    AppConfig.applyFromJson({
      'maintenance_mode': true,
      'min_app_version': '1.3.0',
      'force_update_url': 'https://mizolive.store/app.apk',
      'apk_url': 'https://mizolive.store/app.apk',
      'apk_version': '1.3.0',
      'apk_size_bytes': 24300000,
      'home_popup_text': 'Welcome back!',
    });
    expect(AppConfig.maintenanceMode, isTrue);
    expect(AppConfig.minAppVersion, '1.3.0');
    expect(AppConfig.forceUpdateUrl, 'https://mizolive.store/app.apk');
    expect(AppConfig.apkUrl, 'https://mizolive.store/app.apk');
    expect(AppConfig.apkVersion, '1.3.0');
    expect(AppConfig.apkSizeBytes, 24300000);
    expect(AppConfig.homePopupText, 'Welcome back!');
    // Reset so later tests in this file see maintenance off.
    AppConfig.applyFromJson({'maintenance_mode': false, 'home_popup_text': ''});
    expect(AppConfig.maintenanceMode, isFalse);
  });

  test('support_categories fall back to the five labels without the key', () {
    // The backend does not send support_categories yet, so the
    // built-in list must stay the agreed five.
    expect(SupportService.categories, ['Account', 'Payment', 'Live/PK', 'Gifts', 'Other']);
    AppConfig.applyFromJson({
      'support_categories': ['Account', 'Billing', 'Other'],
    });
    expect(SupportService.categories, ['Account', 'Billing', 'Other']);
  });

  test('PayoutRequest.fromJson parses status incl. checker_approved', () {
    final p = PayoutRequest.fromJson({
      'id': 'pay_abc',
      'diamonds': 500,
      'pkr_amount': 500.0,
      'method': 'jazzcash',
      'status': 'checker_approved',
      'created_at': '2026-11-29T10:00:00Z',
    });
    expect(p.id, 'pay_abc');
    expect(p.diamonds, 500);
    expect(p.method, 'jazzcash');
    expect(p.status, 'approved');
    final pending = PayoutRequest.fromJson({'id': 'pay_x', 'diamonds': 100, 'method': 'easypaisa', 'status': 'pending'});
    expect(pending.status, 'pending');
    expect(pending.pkrAmount, 0);
  });

  test('Txn.fromJson keeps an optional status field', () {
    final t = Txn.fromJson({'title': 'Payout requested', 'subtitle': '', 'amount': 100, 'isCredit': false, 'isDiamond': true, 'when': 'today', 'status': 'pending'});
    expect(t.status, 'pending');
    expect(t.isDiamond, isTrue);
    expect(Txn.fromJson({'title': 'Gift sent', 'amount': 5}).status, '');
  });

  test('MarketListing.fromJson reads the server snake_case shape', () {
    final m = MarketListing.fromJson({
      'id': 'ml_1',
      'seller_name': 'Official Seller',
      'seller_handle': '@official',
      'coins': 1000,
      'price_rs': 550,
      'payment_method': 'Easypaisa',
      'badge': 'Official',
    });
    expect(m.sellerName, 'Official Seller');
    expect(m.sellerHandle, '@official');
    expect(m.priceRs, 550);
    expect(m.paymentMethod, 'Easypaisa');
    expect(m.badge, 'Official');
    // Server rows are real sellers, never demo.
    expect(m.isDemo, isFalse);
  });

  test('MarketListing.fromJson still reads the device camelCase shape', () {
    final m = MarketListing.fromJson({
      'id': 'demo-m1',
      'sellerName': 'Coin Seller PK',
      'sellerHandle': '@coins_pk',
      'coins': 1000,
      'priceRs': 550,
      'paymentMethod': 'Easypaisa',
      'badge': 'Official',
      'isDemo': true,
    });
    expect(m.sellerName, 'Coin Seller PK');
    expect(m.isDemo, isTrue);
  });

  test('AgencyInfo.fromJson reads the server GET /agencies shape', () {
    final a = AgencyInfo.fromJson({'id': 7, 'name': 'Star Hosts', 'owner': 'Ayesha', 'whatsapp': '03001234567', 'code': 'PK-2041'});
    expect(a?.id, '7');
    expect(a?.name, 'Star Hosts');
    expect(a?.code, 'PK-2041');
    expect(AgencyInfo.fromJson({'id': '1', 'name': 'X'}), isNull);
  });

  test('ApiResult reports a 404 so callers can fall back', () {
    final r = ApiResult.error('Not found.', 404);
    expect(r.isError, isTrue);
    expect(r.isNotFound, isTrue);
    expect(ApiResult.error('Boom', 500).isNotFound, isFalse);
  });

  testWidgets('Agency screen renders create + join without faking a result', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AgencyScreen()));
    await tester.pump();
    expect(find.text('My Agency'), findsOneWidget);
    expect(find.text('Create an agency'), findsWidgets);
    expect(find.text('Join an agency'), findsOneWidget);
    expect(find.text('Agency name'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);
    // No fake success anywhere on first paint.
    expect(find.text('You are not in an agency yet'), findsNothing);
  });

  test('ReferralStats.fromJson parses counts + reward total', () {
    final s = ReferralStats.fromJson({
      'total': 5, 'pending': 2, 'counted': 3, 'rejected': 0,
      'reward_coins_each': 50, 'reward_total': 150,
    });
    expect(s.total, 5);
    expect(s.counted, 3);
    expect(s.pending, 2);
    expect(s.rewardCoinsEach, 50);
    expect(s.rewardTotal, 150);
  });

  test('ReferralStats.fromJson tolerates missing fields', () {
    final s = ReferralStats.fromJson({});
    expect(s.total, 0);
    expect(s.rewardTotal, 0);
  });

  test('GiftHistory.fromJson parses items + total coins', () {
    final h = GiftHistory.fromJson({
      'total_coins': 150,
      'items': [
        {'gift_name': 'Rose', 'gift_coins': 1, 'qty': 2, 'total_coins': 2, 'sender_name': 'Ali', 'created_at': '2026-11-29T10:00:00Z'},
        {'gift_name': 'Crown', 'gift_coins': 100, 'qty': 1, 'total_coins': 100, 'sender_username': 'sara', 'created_at': ''},
      ],
    });
    expect(h.totalCoins, 150);
    expect(h.items.length, 2);
    expect(h.items[0].giftName, 'Rose');
    expect(h.items[0].totalCoins, 2);
    expect(h.items[1].senderName, 'sara');
  });

  test('GiftHistory.fromJson tolerates missing items', () {
    final h = GiftHistory.fromJson({});
    expect(h.items, isEmpty);
    expect(h.totalCoins, 0);
  });
}
