import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/screens/support_screen.dart';
import 'package:mizolive/services/api_service.dart';
import 'package:mizolive/services/support_service.dart';

// Batch 12+13 build (2026-11-29): Support screen + top-up
// screenshot file. No network is touched here on purpose — the
// live backend is never called from unit tests.
void main() {
  test('SupportTicket.fromJson parses a full ticket', () {
    final t = SupportTicket.fromJson({
      'id': 'tk_123',
      'category': 'Payment',
      'subject': 'Coins did not arrive',
      'message': 'Paid Rs 55, no coins.',
      'status': 'open',
      'created_at': '2026-11-29T10:00:00Z',
    });
    expect(t.id, 'tk_123');
    expect(t.category, 'Payment');
    expect(t.subject, 'Coins did not arrive');
    expect(t.status, 'open');
    expect(t.createdAt, isNotNull);
  });

  test('SupportTicket.fromJson never crashes on missing fields', () {
    final t = SupportTicket.fromJson({});
    expect(t.id, '');
    expect(t.category, 'Other');
    expect(t.subject, '');
    expect(t.status, 'open');
    expect(t.createdAt, isNull);
  });

  test('Support categories are the five agreed labels', () {
    expect(
      SupportService.categories,
      ['Account', 'Payment', 'Live/PK', 'Gifts', 'Other'],
    );
  });

  test('Top-up without a screenshot file fails before any network call', () async {
    final r = await ApiService.submitTopUpRequest(
      methodId: 'jazzcash',
      amountRs: 55,
      coins: 100,
      transactionId: '123456',
      screenshotPath: null,
    );
    expect(r.isError, isTrue);
    expect(r.message.toLowerCase(), contains('screenshot'));
  });

  testWidgets('Support screen renders the ticket form and email button', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SupportScreen()),
    );
    expect(find.text('Support'), findsOneWidget);
    expect(find.text('New ticket'), findsOneWidget);
    expect(find.text('My tickets'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Subject'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Send ticket'), findsOneWidget);
    expect(find.text('Email support'), findsOneWidget);
    // Tapping My tickets loads from the server; in the test
    // binding every HTTP request returns 400, so the honest
    // error state (with a retry button) is what must show —
    // never a fake empty list, never a crash.
    await tester.tap(find.text('My tickets'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
  });
}
