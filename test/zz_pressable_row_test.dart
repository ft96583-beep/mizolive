import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/data/app_config.dart';
import 'package:mizolive/widgets/common.dart';

// Regression test for Fix 6A (passes 16-20 defect 1): tapping a
// conversation row's body did nothing — only the avatar opened the
// thread. Root cause: Pressable's GestureDetector deferred to its
// children, so Spacer/padding gaps reported no hit. With
// HitTestBehavior.opaque, every tap zone in the row must fire.
void main() {
  testWidgets('Pressable row: taps on text, avatar and gaps fire onTap',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Pressable(
            onTap: () => taps++,
            scaleTo: 0.98,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                          colors: [Colors.green, Colors.teal]),
                    ),
                    alignment: Alignment.center,
                    child: const Text('AK',
                        style: TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Flexible(
                                child: Text('Ayesha Khan',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                            const Spacer(),
                            const Text('Just now'),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Expanded(
                                child: Text(
                                    'Hi! I saw your profile and wanted to say hello.',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ayesha Khan'));
    await tester.pump();
    await tester.tap(
        find.text('Hi! I saw your profile and wanted to say hello.'));
    await tester.pump();
    await tester.tap(find.text('AK'));
    await tester.pump();
    final nameBox = tester.getCenter(find.text('Ayesha Khan'));
    final timeBox = tester.getCenter(find.text('Just now'));
    await tester
        .tapAt(Offset((nameBox.dx + timeBox.dx) / 2, nameBox.dy));
    await tester.pump();

    expect(taps, 4, reason: 'every tap zone must fire onTap');
  });

  test('AppConfig.money groups thousands (Fix 6C)', () {
    expect(AppConfig.money(99), 'Rs 99');
    expect(AppConfig.money(299), 'Rs 299');
    expect(AppConfig.money(2499), 'Rs 2,499');
    expect(AppConfig.money(4999), 'Rs 4,999');
    expect(AppConfig.money(15000), 'Rs 15,000');
  });
}
