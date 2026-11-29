import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/data/live_goal.dart';
import 'package:mizolive/widgets/live_goal_bar.dart';

/// Live goal bar (2026-11-29, Boss-approved) — unit + widget
/// coverage.
///
/// What is tested here is HONEST: the app displays ONLY the
/// server's numbers (target / earned / remaining / percent from
/// GET /live/goal). There is no local progress calculation to
/// test — a client-side sum would be exactly the fake progress
/// the design forbids. So these tests cover:
///   • parsing the server payload (fromJson),
///   • when the bar shows / hides (showBar),
///   • when the celebration fires (newlyCompleted — the
///     server-reported active -> completed transition only),
///   • the admin config keys (on/off, max, presets),
///   • the bar rendering the server numbers as-is.
/// The server-side progress math itself is covered by
/// backend/tests/test_live_goal.php (42 checks).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const serverGoal = {
    'id': 2,
    'room_id': 'room_abc',
    'target_diamonds': 100,
    'earned_diamonds': 55,
    'remaining_diamonds': 45,
    'percent': 55,
    'status': 'active',
    'started_at': '2026-11-29T11:48:24Z',
    'completed_at': null,
    'cancelled_at': null,
  };

  LiveGoal activeGoal() => LiveGoal.fromJson(Map<String, dynamic>.from(serverGoal))!;
  LiveGoal completedGoal() => LiveGoal.fromJson({
        ...serverGoal,
        'earned_diamonds': 100,
        'remaining_diamonds': 0,
        'percent': 100,
        'status': 'completed',
        'completed_at': '2026-11-29T11:50:00Z',
      })!;

  group('LiveGoal.fromJson — server payload only', () {
    test('parses the full server payload', () {
      final g = activeGoal();
      expect(g.id, 2);
      expect(g.roomId, 'room_abc');
      expect(g.targetDiamonds, 100);
      expect(g.earnedDiamonds, 55);
      expect(g.remainingDiamonds, 45);
      expect(g.percent, 55);
      expect(g.isActive, isTrue);
      expect(g.showBar, isTrue);
    });

    test('null payload -> null goal (no goal set)', () {
      expect(LiveGoal.fromJson(null), isNull);
    });

    test('missing target -> null (never render a goal without one)', () {
      final j = Map<String, dynamic>.from(serverGoal)..remove('target_diamonds');
      expect(LiveGoal.fromJson(j), isNull);
    });

    test('completed goal shows the bar (celebration state)', () {
      final g = completedGoal();
      expect(g.isCompleted, isTrue);
      expect(g.showBar, isTrue);
      expect(g.completedAt, isNotNull);
    });

    test('cancelled goal hides the bar', () {
      final g = LiveGoal.fromJson({
        ...serverGoal,
        'status': 'cancelled',
        'cancelled_at': '2026-11-29T11:49:00Z',
      })!;
      expect(g.isCancelled, isTrue);
      expect(g.showBar, isFalse);
    });
  });

  group('LiveGoal.newlyCompleted — celebration trigger', () {
    test('active -> completed fires', () {
      expect(LiveGoal.newlyCompleted(activeGoal(), completedGoal()), isTrue);
    });

    test('no previous goal (viewer joined late) does NOT fire', () {
      expect(LiveGoal.newlyCompleted(null, completedGoal()), isFalse);
    });

    test('completed -> completed does NOT fire again', () {
      expect(LiveGoal.newlyCompleted(completedGoal(), completedGoal()), isFalse);
    });

    test('active -> active does NOT fire', () {
      expect(LiveGoal.newlyCompleted(activeGoal(), activeGoal()), isFalse);
    });
  });

  group('AppConfig live-goal keys', () {
    // Static state: restore after each test so no other test
    // file sees the values this group sets.
    late bool savedEnabled;
    late int savedMax;
    late List<int> savedTargets;
    setUp(() {
      savedEnabled = AppConfig.liveGoalEnabled;
      savedMax = AppConfig.liveGoalMaxDiamonds;
      savedTargets = AppConfig.liveGoalDefaultTargets;
    });
    tearDown(() {
      AppConfig.liveGoalEnabled = savedEnabled;
      AppConfig.liveGoalMaxDiamonds = savedMax;
      AppConfig.liveGoalDefaultTargets = savedTargets;
    });

    test('defaults are on, max 10000, presets 100/500/1000', () {
      expect(AppConfig.liveGoalEnabled, isTrue);
      expect(AppConfig.liveGoalMaxDiamonds, 10000);
      expect(AppConfig.liveGoalDefaultTargets, [100, 500, 1000]);
    });

    test('applyFromJson reads the admin keys', () {
      AppConfig.applyFromJson({
        'live_goal_enabled': false,
        'live_goal_max_diamonds': 2500,
        'live_goal_default_targets': [50, 200, 750],
      });
      expect(AppConfig.liveGoalEnabled, isFalse);
      expect(AppConfig.liveGoalMaxDiamonds, 2500);
      expect(AppConfig.liveGoalDefaultTargets, [50, 200, 750]);
    });

    test('missing keys keep the previous values', () {
      AppConfig.applyFromJson({'live_goal_enabled': false});
      expect(AppConfig.liveGoalEnabled, isFalse);
      expect(AppConfig.liveGoalMaxDiamonds, 10000);
      expect(AppConfig.liveGoalDefaultTargets, [100, 500, 1000]);
    });

    test('invalid values are ignored (max must be >= 1, targets must be positive)', () {
      AppConfig.applyFromJson({
        'live_goal_max_diamonds': 0,
        'live_goal_default_targets': [0, -5],
      });
      expect(AppConfig.liveGoalMaxDiamonds, 10000);
      expect(AppConfig.liveGoalDefaultTargets, [100, 500, 1000]);
    });
  });

  group('LiveGoalBar widget — renders server numbers as-is', () {
    Future<void> pumpBar(WidgetTester tester, LiveGoal goal, {bool isHost = false, VoidCallback? onSetNewGoal}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveGoalBar(goal: goal, isHost: isHost, onSetNewGoal: onSetNewGoal),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows earned / target, remaining and percent', (tester) async {
      await pumpBar(tester, activeGoal());
      expect(find.text('55 / 100 diamonds'), findsOneWidget);
      expect(find.text('45 more to go'), findsOneWidget);
      expect(find.text('55%'), findsOneWidget);
      expect(find.text('Live goal'), findsOneWidget);
    });

    testWidgets('completed goal shows celebration text, no "more to go"', (tester) async {
      await pumpBar(tester, completedGoal());
      expect(find.text('Goal complete!'), findsOneWidget);
      expect(find.text('0 more to go'), findsNothing);
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('host sees New goal after completion; tapping fires the callback', (tester) async {
      var tapped = false;
      await pumpBar(tester, completedGoal(), isHost: true, onSetNewGoal: () => tapped = true);
      expect(find.text('New goal'), findsOneWidget);
      await tester.tap(find.text('New goal'));
      expect(tapped, isTrue);
    });

    testWidgets('viewer never sees New goal', (tester) async {
      await pumpBar(tester, completedGoal(), isHost: false, onSetNewGoal: () {});
      expect(find.text('New goal'), findsNothing);
    });

    testWidgets('viewer sees the same numbers as the host', (tester) async {
      await pumpBar(tester, activeGoal(), isHost: false);
      expect(find.text('55 / 100 diamonds'), findsOneWidget);
      expect(find.text('45 more to go'), findsOneWidget);
    });
  });
}
