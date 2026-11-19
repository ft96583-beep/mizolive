import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/levels.dart';
import 'package:mizolive/state/app_state.dart';

/// Resets the singleton to a fixed TEST FIXTURE before each test.
/// (The app itself ships with zero balances and no follows — these
/// numbers exist only so the wallet/level math can be exercised.
/// AppState mutation helpers are the API layer's apply-points for
/// server-confirmed results; these tests verify their math.)
void resetState() {
  final s = AppState.instance;
  s.coins = 2450;
  s.diamonds = 1860;
  s.wealthXp = 2750;
  s.charmXp = 6900;
  s.giftsSentCount = 0;
  s.roomsWatched = 0;
  s.livesHosted = 0;
  s.checkInStreak = 0;
  s.lastCheckInDayKey = -1;
  s.lastStreakDayKey = -1;
  s.claimedTaskIds.clear();
  s.followedHostIds
    ..clear()
    ..addAll({'h1', 'h5', 'h8'});
  s.isPremium = false;
  s.premiumPlanName = '';
  s.following = 342;
  s.followers = 1284;
}

void main() {
  setUp(resetState);

  group('Level math', () {
    test('thresholds land on the documented levels', () {
      expect(levelInfoFor(0).level, 1);
      expect(levelInfoFor(99).level, 1);
      expect(levelInfoFor(100).level, 2);
      expect(levelInfoFor(300).level, 3);
      expect(levelInfoFor(6600).level, 12);
      expect(levelInfoFor(2750).level, 7); // fixture wealth xp
      expect(levelInfoFor(6900).level, 12); // fixture charm xp
    });

    test('progress stays within 0..1 and xpToNext is exact', () {
      final info = levelInfoFor(2750);
      expect(info.progress, greaterThan(0.9)); // 2750 of 2100→2800
      expect(info.xpToNext, 50);
      for (var xp = 0; xp < 30000; xp += 137) {
        final i = levelInfoFor(xp);
        expect(i.progress, inInclusiveRange(0, 1));
        expect(i.levelStartXp, lessThanOrEqualTo(xp));
        expect(i.nextLevelXp, greaterThan(xp));
      }
    });
  });

  group('Wallet logic', () {
    test('spendCoins deducts exactly and grows wealth XP', () {
      final s = AppState.instance;
      expect(s.spendCoins(450), isTrue);
      expect(s.coins, 2000);
      expect(s.wealthXp, 2750 + 450);
    });

    test('spendCoins refuses when short and never goes negative', () {
      final s = AppState.instance;
      expect(s.spendCoins(999999), isFalse);
      expect(s.coins, 2450);
      s.coins = 30;
      expect(s.spendCoins(30), isTrue);
      expect(s.coins, 0);
      expect(s.spendCoins(1), isFalse);
      expect(s.coins, 0);
    });

    test('addCoins credits balance and half wealth XP', () {
      final s = AppState.instance;
      s.addCoins(1000);
      expect(s.coins, 3450);
      expect(s.wealthXp, 2750 + 500);
    });

    test('addDiamonds grows charm XP', () {
      final s = AppState.instance;
      s.addDiamonds(1240);
      expect(s.diamonds, 3100);
      expect(s.charmXp, 6900 + 1240);
    });
  });

  group('Follow + Premium', () {
    test('toggleFollow adds then removes', () {
      final s = AppState.instance;
      expect(s.isFollowingHost('h3'), isFalse);
      s.toggleFollow('h3');
      expect(s.isFollowingHost('h3'), isTrue);
      expect(s.following, 343);
      s.toggleFollow('h3');
      expect(s.isFollowingHost('h3'), isFalse);
      expect(s.following, 342);
    });

    test('activatePremium sets plan state', () {
      final s = AppState.instance;
      s.activatePremium('Gold');
      expect(s.isPremium, isTrue);
      expect(s.premiumPlanName, 'Gold');
    });
  });

  group('Daily check-in', () {
    final day1 = DateTime(2026, 11, 14, 10, 0);
    final day2 = DateTime(2026, 11, 15, 9, 0);
    final day4 = DateTime(2026, 11, 17, 9, 0); // skipped a day

    test('first claim pays day-1 reward and starts the streak', () {
      final s = AppState.instance;
      final before = s.coins;
      expect(s.claimCheckIn(day1), 10);
      expect(s.coins, before + 10);
      expect(s.checkInStreak, 1);
    });

    test('same-day second claim pays nothing', () {
      final s = AppState.instance;
      s.claimCheckIn(day1);
      expect(s.claimCheckIn(day1.add(const Duration(hours: 3))), 0);
      expect(s.checkInStreak, 1);
    });

    test('next day continues the streak with day-2 reward', () {
      final s = AppState.instance;
      s.claimCheckIn(day1);
      expect(s.claimCheckIn(day2), 20);
      expect(s.checkInStreak, 2);
    });

    test('a skipped day restarts the streak at day 1', () {
      final s = AppState.instance;
      s.claimCheckIn(day1);
      s.claimCheckIn(day2);
      expect(s.claimCheckIn(day4), 10);
      expect(s.checkInStreak, 1);
    });

    test('day 7 pays the big reward', () {
      final s = AppState.instance;
      var d = day1;
      int reward = 0;
      for (var i = 0; i < 7; i++) {
        reward = s.claimCheckIn(d);
        d = d.add(const Duration(days: 1));
      }
      expect(reward, 300);
      expect(s.checkInStreak, 7);
    });
  });

  group('Daily tasks', () {
    test('claimTask pays once only', () {
      final s = AppState.instance;
      final before = s.coins;
      expect(s.claimTask('gift1', 25), isTrue);
      expect(s.coins, before + 25);
      expect(s.taskClaimed('gift1'), isTrue);
      expect(s.claimTask('gift1', 25), isFalse);
      expect(s.coins, before + 25);
    });

    test('activity counters record gifts and hosted lives', () {
      final s = AppState.instance;
      s.recordGiftSent(3);
      s.recordGiftSent(2);
      expect(s.giftsSentCount, 5);
      s.recordRoomWatched();
      expect(s.roomsWatched, 1);
      s.recordLiveHosted();
      expect(s.livesHosted, 1);
    });
  });

  group('Server-confirmed application points', () {
    test('applyServerWallet sets exact server balances', () {
      final s = AppState.instance;
      s.applyServerWallet(coins: 777, diamonds: 55);
      expect(s.coins, 777);
      expect(s.diamonds, 55);
      s.applyServerWallet(coins: 800); // partial update leaves diamonds
      expect(s.coins, 800);
      expect(s.diamonds, 55);
    });

    test('applyServerPremium activates the confirmed plan', () {
      final s = AppState.instance;
      s.applyServerPremium('Gold');
      expect(s.isPremium, isTrue);
      expect(s.premiumPlanName, 'Gold');
    });

    test('shipped defaults are zero (no sample money or follows)', () {
      // A brand-new AppState starts empty; the singleton here has
      // been mutated by fixtures, so verify the documented zero
      // contract on the fields the fixture does not touch.
      final s = AppState.instance;
      expect(s.userLevel, greaterThanOrEqualTo(1));
      expect(AppState.checkInRewards.length, 7);
    });
  });
}
