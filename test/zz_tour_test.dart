import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/main.dart';
import 'package:mizolive/state/app_state.dart';

Future<void> _loadFonts() async {
  const base = '/home/hatch/workspace/flutter-sdk/flutter/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf']) {
    final bytes = await File('$base/$f').readAsBytes();
    roboto.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons');
  final ib = await File('$base/MaterialIcons-Regular.otf').readAsBytes();
  icons.addFont(Future.value(ByteData.view(ib.buffer)));
  await icons.load();
}

class Tour {
  final WidgetTester tester;
  final String prefix;
  var n = 0;
  Tour(this.tester, this.prefix);

  Future<void> shot() async {
    n++;
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('tour/$prefix${n.toString().padLeft(4, '0')}.png'));
  }

  Future<void> hold(int ms) async {
    var left = ms;
    while (left > 0) {
      final step = left >= 100 ? 100 : left;
      await tester.pump(Duration(milliseconds: step));
      await shot();
      left -= step;
    }
  }

  Future<void> tap(Finder f, {int after = 500}) async {
    try {
      if (f.evaluate().isNotEmpty) {
        await tester.ensureVisible(f.first);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(f.first, warnIfMissed: false);
      }
    } catch (_) {}
    await hold(after);
  }

  Future<void> type(Finder f, String text, {int after = 300}) async {
    try {
      if (f.evaluate().isNotEmpty) await tester.enterText(f.first, text);
    } catch (_) {}
    await hold(after);
  }

  Future<void> scroll({int times = 1}) async {
    for (var i = 0; i < times; i++) {
      try {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -650));
      } catch (_) {}
      await hold(400);
    }
  }

  Future<void> back() async {
    for (final icon in [Icons.arrow_back, Icons.arrow_back_ios_new_rounded, Icons.arrow_back_ios_rounded]) {
      try {
        final f = find.byIcon(icon);
        if (f.evaluate().isNotEmpty) {
          await tester.tap(f.first, warnIfMissed: false);
          await hold(500);
          return;
        }
      } catch (_) {}
    }
    await hold(300);
  }

  Future<void> centerTab() async {
    try {
      await tester.tapAt(const Offset(202, 856));
    } catch (_) {}
    await hold(700);
  }

  Future<void> boot() async {
    tester.view.physicalSize = const Size(810, 1800);
    tester.view.devicePixelRatio = 2.0;
    await tester.pumpWidget(const MizoLiveApp());
    await tester.pump();
    await shot();
  }

  Future<void> loginFast() async {
    await hold(1900); // splash
    await type(find.byType(TextField).at(0), 'rohan_live', after: 200);
    await type(find.byType(TextField).at(1), 'mizolive123', after: 200);
    await tap(find.text('Login'), after: 900);
    await tap(find.text('Music'), after: 200);
    await tap(find.text('Continue'), after: 500);
    await tap(find.text('Continue'), after: 500);
    await tap(find.text('Start watching'), after: 800);
  }
}

void main() {
  setUpAll(() async {});

  testWidgets('tour part A - splash login home', (tester) async {
    await tester.runAsync(() => _loadFonts());
    final t = Tour(tester, 'a');
    addTearDown(() => tester.view.resetPhysicalSize());
    await t.boot();
    await t.hold(1700);
    // Login screen: password tab default
    await t.hold(400);
    await t.type(find.byType(TextField).at(0), 'rohan_live', after: 400);
    await t.type(find.byType(TextField).at(1), 'mizolive123', after: 400);
    // Password-only login now (video issue #1) — the OTP tab is
    // gone, so the tour logs in straight away.
    await t.type(find.byType(TextField).at(0), 'rohan_live', after: 200);
    await t.type(find.byType(TextField).at(1), 'mizolive123', after: 300);
    await t.tap(find.text('Login'), after: 1100);
    // Onboarding
    await t.tap(find.text('Music'), after: 300);
    await t.tap(find.text('Gaming'), after: 300);
    await t.tap(find.text('Continue'), after: 600);
    await t.tap(find.text('Continue'), after: 600);
    await t.tap(find.text('Start watching'), after: 900);
    // Home
    await t.hold(700);
    await t.scroll(times: 2);
    // Notifications and back
    await t.tap(find.byIcon(Icons.notifications_none_rounded), after: 700);
    await t.back();
    // Search and back
    await t.tap(find.byIcon(Icons.search_rounded), after: 600);
    await t.type(find.byType(TextField).first, 'live', after: 500);
    await t.back();
    // Discover
    await t.tap(find.text('Discover'), after: 800);
    await t.scroll(times: 1);
    await t.hold(300);
    print('PART A FRAMES: ${t.n}');
  });

  testWidgets('tour part B - go live audio room chats', (tester) async {
    await tester.runAsync(() => _loadFonts());
    final t = Tour(tester, 'b');
    addTearDown(() => tester.view.resetPhysicalSize());
    await t.boot();
    await t.loginFast();
    // Batch 2: the first live needs admin approval — the tour
    // host is pre-approved so the room opens directly.
    AppState.instance.liveApprovalStatus = LiveApprovalStatus.approved;
    await t.hold(500);
    // Go Live (centre tab is icon-only -> tap by position)
    await t.centerTab();
    await t.hold(300);
    await t.tap(find.text('Start audio room'), after: 1200);
    await t.hold(900);
    await t.type(find.byType(TextField).last, 'Assalamualaikum everyone', after: 400);
    await t.tap(find.byIcon(Icons.send_rounded), after: 600);
    await t.tap(find.textContaining('End'), after: 600);
    await t.tap(find.text('End stream'), after: 800);
    // Chats
    await t.tap(find.text('Chats'), after: 900);
    await t.hold(500);
    print('PART B FRAMES: ${t.n}');
  });

  testWidgets('tour part C - profile wallet settings logout', (tester) async {
    await tester.runAsync(() => _loadFonts());
    final t = Tour(tester, 'c');
    addTearDown(() => tester.view.resetPhysicalSize());
    await t.boot();
    await t.loginFast();
    await t.hold(400);
    // Profile
    await t.tap(find.text('Profile'), after: 900);
    await t.scroll(times: 1);
    // Wallet via Coins card
    await t.tap(find.text('Coins'), after: 900);
    await t.hold(300);
    await t.tap(find.text('Recharge'), after: 800);
    await t.hold(400);
    await t.tap(find.text('Got it'), after: 600);
    await t.back();
    await t.back();
    await t.tap(find.text('Profile'), after: 700);
    // Settings + legal
    await t.tap(find.text('Settings'), after: 900);
    await t.tap(find.text('Privacy Policy'), after: 800);
    await t.scroll(times: 1);
    await t.back();
    await t.tap(find.text('FAQ'), after: 800);
    await t.back();
    // Logout back to login
    await t.tap(find.textContaining('Sign out'), after: 800);
    await t.tap(find.text('Sign out'), after: 900);
    await t.hold(1000);
    print('PART C FRAMES: ${t.n}');
  });

  testWidgets('tour part D - vip settings legal logout', (tester) async {
    await tester.runAsync(() => _loadFonts());
    final t = Tour(tester, 'd');
    addTearDown(() => tester.view.resetPhysicalSize());
    await t.boot();
    await t.loginFast();
    await t.hold(300);
    await t.tap(find.text('Profile'), after: 800);
    // Premium screen via the Join Premium card
    await t.tap(find.text('Join Premium'), after: 900);
    await t.scroll(times: 1);
    await t.hold(300);
    await t.back();
    // Settings + legal pages
    await t.tap(find.text('Settings'), after: 900);
    await t.tap(find.text('Privacy Policy'), after: 800);
    await t.scroll(times: 1);
    await t.back();
    await t.tap(find.text('FAQ'), after: 800);
    await t.back();
    // Logout back to login
    await t.tap(find.textContaining('Sign out'), after: 800);
    await t.tap(find.text('Sign out'), after: 900);
    await t.hold(1000);
    print('PART D FRAMES: ${t.n}');
  });

  testWidgets('tour part E - settings legal logout', (tester) async {
    await tester.runAsync(() => _loadFonts());
    final t = Tour(tester, 'e');
    addTearDown(() => tester.view.resetPhysicalSize());
    await t.boot();
    await t.loginFast();
    await t.hold(300);
    await t.tap(find.text('Profile'), after: 800);
    await t.tap(find.text('Settings'), after: 1000);
    await t.hold(300);
    await t.tap(find.text('Privacy Policy'), after: 900);
    await t.scroll(times: 1);
    await t.back();
    await t.tap(find.text('FAQ'), after: 900);
    await t.scroll(times: 1);
    await t.back();
    await t.tap(find.textContaining('Sign out'), after: 800);
    await t.tap(find.text('Sign out'), after: 900);
    await t.hold(1100);
    print('PART E FRAMES: ${t.n}');
  });

  testWidgets('tour part F - faq logout', (tester) async {
    await tester.runAsync(() => _loadFonts());
    final t = Tour(tester, 'f');
    addTearDown(() => tester.view.resetPhysicalSize());
    await t.boot();
    await t.loginFast();
    await t.hold(300);
    await t.tap(find.text('Profile'), after: 800);
    await t.tap(find.text('Settings'), after: 1000);
    await t.tap(find.text('FAQ'), after: 900);
    await t.scroll(times: 1);
    // Back via fixed top-left position (the legal screens use a custom back control)
    try { await tester.tapAt(const Offset(24, 50)); } catch (_) {}
    await t.hold(700);
    await t.tap(find.textContaining('Sign out'), after: 800);
    await t.tap(find.text('Sign out'), after: 900);
    await t.hold(1100);
    print('PART F FRAMES: ${t.n}');
  });
}



