import 'package:roomi/features/finance/finance.dart';
import 'package:roomi/features/schedule/smart_schedule.dart';
import 'package:roomi/core/platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Booking approval defaults to 30 minutes and hides expired choices',
    (t) async {
      Map? alert;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        expect(call.method, 'approveAlert');
        alert = call.arguments as Map;
        return null;
      });
      final event = {
        'key': 'sample',
        'pending': true,
        'title': 'Show',
        'time': DateTime.now()
            .add(const Duration(minutes: 45))
            .millisecondsSinceEpoch,
      };
      final state = ValueNotifier<Map>({
        'entries': [event],
      });
      await t.pumpWidget(
        MaterialApp(
          home: SmartPage(data: state, changed: () async {}),
        ),
      );
      await t.tap(find.text('Approve'));
      await t.pumpAndSettle();
      expect(find.text('1 hour'), findsNothing);
      expect(
        t
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '30 min'))
            .selected,
        true,
      );
      await t.tap(find.text('Approve & set reminder'));
      await t.pumpAndSettle();
      expect(alert?['lead'], 30);
      expect(alert?['key'], 'sample');
    },
  );
  testWidgets('Finance needs consent and clears its report', (t) async {
    var calls = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      expect(call.method, 'finance');
      calls++;
      return {
        'from': 1,
        'until': 2,
        'count': 1,
        'groups': [],
        'total': [99950, 0, 99950, 0],
        'skipped': 0,
      };
    });
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: FinancePage())));
    Future<void> tap(String name) async {
      await t.tap(find.text(name));
      await t.pumpAndSettle();
    }

    await tap('Paste alerts');
    await tap('Cancel');
    expect(calls, 0);
    await tap('Paste alerts');
    await t.enterText(find.byType(TextField), 'HDFC UPI debited INR 999.50');
    await tap('Review');
    expect(calls, 1);
    expect(find.text('₹999.50'), findsNWidgets(2));
    await tap('Clear report');
    expect(find.text('₹999.50'), findsNothing);
  });
}
