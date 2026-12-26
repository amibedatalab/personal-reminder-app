import 'package:roomi/features/schedule/smart_schedule.dart';
import 'package:roomi/core/platform.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roomi/features/home/home.dart';

void main() {
  testWidgets('batch approval creates one named reminder per billing day', (
    t,
  ) async {
    final days = [
      DateTime(DateTime.now().year + 1, 2, 8),
      DateTime(DateTime.now().year + 1, 9, 2),
    ];
    final names = ['Premium Web Hosting expires', '.IN Domain renewal'];
    final entries = [
      for (final (i, date) in days.indexed)
        {
          'key': 'sub-$i',
          'pending': true,
          'subscription': true,
          'dateOnly': true,
          'title': names[i],
          'time': date.millisecondsSinceEpoch,
        },
    ];
    final calls = <Map>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      expect(call.method, 'approveAlert');
      calls.add(call.arguments as Map);
      return null;
    });
    await t.pumpWidget(
      MaterialApp(
        home: SmartPage(
          data: ValueNotifier<Map>({'entries': entries}),
          changed: () async {},
        ),
      ),
    );
    await t.tap(find.text('Set 2 subscription reminders'));
    await t.pumpAndSettle();
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    await t.tap(find.text('Set reminders'));
    await t.pumpAndSettle();
    expect(calls.map((row) => row['title']), names);
    expect(calls.map((row) => row['key']), ['sub-0', 'sub-1']);
    expect(
      calls.map((row) => row['chosen']),
      days.map(
        (day) => day.add(const Duration(hours: 9)).millisecondsSinceEpoch,
      ),
    );
  });
  testWidgets(
    'editing an imported payment updates the existing alarm and Smart Schedule',
    (t) async {
      final time = DateTime.now()
          .add(const Duration(days: 2))
          .millisecondsSinceEpoch;
      final key = 'Payment|$time';
      Map row = {
        'id': 71,
        'time': time,
        'bookingKey': key,
        'title': 'Check payment today',
        'repeat': 0,
        'speak': true,
      };
      var saves = 0;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        switch (call.method) {
          case 'preferences':
            return 'auto';
          case 'smart':
            return {
              'entries': [
                {'key': key, 'title': 'Payment', 'time': time},
              ],
            };
          case 'list':
            return [row];
          case 'todos':
            return [];
          case 'save':
            row = call.arguments as Map;
            saves++;
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
      await t.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Roomi(),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Reminders'));
      await tap(find.byTooltip('Edit reminder'));
      await t.enterText(find.byType(TextField).first, 'Renew web hosting');
      await tap(find.text('Save changes'));
      expect(saves, 1);
      expect(row['id'], 71);
      expect(row['bookingKey'], key);
      expect(row['time'], time);
      expect(row['customTitle'], true);
      await tap(find.byTooltip('Smart Schedule'));
      await t.scrollUntilVisible(find.text('Edit reminder'), 120);
      await t.pumpAndSettle();
      expect(find.text('Renew web hosting'), findsOneWidget);
    },
  );
  testWidgets(
    'Smart Schedule opens the linked reminder and displays its name',
    (t) async {
      final time = DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch;
      final reminder = {
        'id': 47,
        'bookingKey': 'Payment|$time',
        'title': 'Renew web hosting',
        'customTitle': true,
        'time': time,
      };
      final data = linkReminders(
        {
          'entries': [
            {'key': reminder['bookingKey'], 'title': 'Payment', 'time': time},
          ],
        },
        [reminder],
      );
      Map? edited;
      await t.pumpWidget(
        MaterialApp(
          home: SmartPage(
            data: ValueNotifier<Map>(data),
            changed: () async {},
            editReminder: (row) async {
              edited = row;
            },
          ),
        ),
      );
      await t.scrollUntilVisible(find.text('Edit reminder'), 120);
      await t.pumpAndSettle();
      expect(find.text('Renew web hosting'), findsOneWidget);
      await t.tap(find.text('Edit reminder'));
      expect(edited, same(reminder));
    },
  );
  testWidgets('delivery date requires choosing a reminder time', (t) async {
    final day = DateTime.now().add(const Duration(days: 2));
    final state = ValueNotifier<Map>({
      'entries': [
        {
          'pending': true,
          'dateOnly': true,
          'title': 'Delivery',
          'key': 'delivery',
          'time': DateTime(
            day.year,
            day.month,
            day.day,
            23,
            59,
          ).millisecondsSinceEpoch,
        },
      ],
    });
    Map? alert;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      expect(call.method, 'approveAlert');
      alert = call.arguments as Map;
      return null;
    });
    await t.pumpWidget(
      MaterialApp(
        home: SmartPage(data: state, changed: () async {}),
      ),
    );
    await t.tap(find.text('Choose time'));
    await t.pumpAndSettle();
    expect(alert, isNull);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), 'Renew web hosting');
    await t.ensureVisible(find.text('Approve & set reminder'));
    await t.tap(find.text('Approve & set reminder'));
    await t.pumpAndSettle();
    expect(
      alert?['chosen'],
      DateTime(day.year, day.month, day.day, 9).millisecondsSinceEpoch,
    );
    expect(alert?['lead'], 0);
    expect(alert?['title'], 'Renew web hosting');
  });
  testWidgets('automatic alerts opt in at 30 minutes and accept a new lead', (
    t,
  ) async {
    final state = ValueNotifier<Map>({'calendar': true});
    final changes = <Map>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      expect(call.method, 'autoCalendar');
      final args = call.arguments as Map;
      changes.add(args);
      state.value = {
        ...state.value,
        'autoCalendar': args['on'],
        'lead': args['lead'],
      };
      return null;
    });
    await t.pumpWidget(
      MaterialApp(
        home: SmartPage(data: state, changed: () async {}),
      ),
    );
    await t.scrollUntilVisible(find.text('Auto Calendar Reminders'), 150);
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch).last);
    await t.pumpAndSettle();
    expect(changes.single, {'on': true, 'lead': 30});
    await t.ensureVisible(find.text('30 minutes before'));
    await t.pumpAndSettle();
    await t.tap(find.text('30 minutes before'));
    await t.pumpAndSettle();
    await t.tap(find.text('1 hour before').last);
    await t.pumpAndSettle();
    expect(changes.last, {'on': true, 'lead': 60});
  });
  testWidgets('calendar alert uses only a time slot and default lead', (
    t,
  ) async {
    final time = DateTime.now()
        .add(const Duration(days: 2))
        .millisecondsSinceEpoch;
    final state = ValueNotifier<Map>({
      'calendar': true,
      'calendarRows': [
        {
          'calendar': true,
          'time': time,
          'title': 'Calendar event',
          'key': 'Calendar event|$time',
        },
      ],
    });
    Map? alert;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      expect(call.method, 'approveAlert');
      alert = call.arguments as Map;
      return null;
    });
    await t.pumpWidget(
      MaterialApp(
        home: SmartPage(data: state, changed: () async {}),
      ),
    );
    await t.scrollUntilVisible(find.text('Set reminder'), 170);
    await t.pumpAndSettle();
    await t.tap(find.text('Set reminder'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save calendar reminder'));
    await t.pumpAndSettle();
    expect(alert, {'key': 'Calendar event|$time', 'lead': 30, 'speak': true});
  });

  testWidgets('Schedule offers sharing without inbox or notification access', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: SmartPage(data: ValueNotifier<Map>({}), changed: () async {}),
      ),
    );
    expect(find.text('Screenshot'), findsOneWidget);
    expect(find.text('PDF ticket'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Share with Roomi'), 200);
    expect(find.text('Share with Roomi'), findsOneWidget);
    expect(find.text('Scan SMS once'), findsNothing);
    expect(find.text('New notifications'), findsNothing);
  });
  testWidgets(
    'Briefings separate lists, ignore pending bookings and explain empty lists',
    (t) async {
      String speech = '';
      var empty = false;
      final now = DateTime.now().millisecondsSinceEpoch;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        switch (call.method) {
          case 'preferences':
            return 'auto';
          case 'list':
            return empty
                ? []
                : [
                    {
                      'title': 'Call',
                      'id': 1,
                      'repeat': 0,
                      'time': now,
                      'speak': false,
                    },
                  ];
          case 'todos':
            return empty
                ? []
                : [
                    {'title': 'Milk', 'key': 'a', 'done': false},
                  ];
          case 'smart':
            return {
              'entries': [
                {'title': 'Show', 'time': now + 1},
                {'title': 'Train', 'time': now + 2, 'pending': true},
              ],
              'calendarRows': [
                {'title': 'Calendar event', 'time': now + 3, 'calendar': true},
              ],
            };
          case 'brief':
            speech = call.arguments['text'];
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
      await t.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Roomi(),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('Read today aloud'));
      for (final name in ['Milk', 'Call', 'Show', 'Calendar event']) {
        expect(speech, contains(name));
      }
      expect(speech, isNot(contains('Train')));
      await tap(find.text('TODO'));
      expect(find.text('Call'), findsNothing);
      await tap(find.byTooltip('Read tasks aloud'));
      expect(speech, contains('Milk'));
      expect(speech, isNot(contains('Call')));
      await tap(find.text('Reminders'));
      await tap(find.byTooltip('Read reminders aloud'));
      expect(speech, contains('Call'));
      expect(speech, isNot(contains('Milk')));
      empty = true;
      await tap(find.byTooltip('Read reminders aloud'));
      expect(speech, contains('no upcoming reminders'));
      await tap(find.text('TODO'));
      await tap(find.byTooltip('Read tasks aloud'));
      expect(speech, contains('no pending tasks'));
    },
  );
  testWidgets('Long formatted reminder saves its subtask', (t) async {
    Map? saved;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      switch (call.method) {
        case 'preferences':
          return 'auto';
        case 'smart':
          return {};
        case 'list':
        case 'todos':
          return [];
        case 'save':
          saved = call.arguments as Map;
          return null;
        default:
          throw UnsupportedError(call.method);
      }
    });
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Roomi(),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.byTooltip('New reminder'));
    await tap(find.byTooltip('Bold'));
    final body = 'Drink water. ' * 35;
    await t.enterText(find.byType(TextField).first, body);
    await tap(find.text('Add subtask'));
    await t.enterText(find.byType(TextField).last, 'Fill bottle');
    await tap(find.text('Save reminder'));
    expect(saved?['title'], body);
    expect(saved?['styles'], isNot('[]'));
    expect(saved?['steps'], contains('Fill bottle'));
  });
}
