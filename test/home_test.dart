import 'package:roomi/core/platform.dart';
import 'package:roomi/utils/command.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roomi/features/home/home.dart';

void main() {
  test('Hinglish spoken numbers and Devanagari time agree', () {
    final now = DateTime(2026, 12, 25, 8);
    for (final phrase in [
      'kal shaam paanch baje call karna',
      'कल शाम पाँच बजे फोन करना',
    ]) {
      expect(parse(phrase, now).time, DateTime(2026, 12, 26, 17));
    }
  });
  testWidgets(
    'Home shows today and open tasks, and supports completion on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var done = false;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        switch (call.method) {
          case 'smart':
            return {};
          case 'preferences':
            return 'auto';
          case 'list':
            return [
              for (final i in [0, 1])
                {
                  'id': i,
                  'title': i == 0 ? 'Attendance' : 'Tomorrow',
                  'time': DateTime.now()
                      .add(Duration(days: i))
                      .millisecondsSinceEpoch,
                  'repeat': 0,
                  'speak': true,
                },
            ];
          case 'todos':
            return [
              {'key': 'a', 'title': 'Buy milk', 'done': done},
            ];
          case 'task':
            done = call.arguments['done'];
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Roomi(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Tomorrow'), findsNothing);
      expect(find.text('Buy milk'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(find.text('Buy milk'), findsNothing);
    },
  );
  testWidgets(
    'Hindi without a time stays a reminder until explicitly using TODO',
    (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        switch (call.method) {
          case 'smart':
            return {};
          case 'preferences':
            return 'auto';
          case 'list':
          case 'todos':
            return [];
          case 'interpretVoice':
            return 'unknown';
          case 'voice':
            return 'मुझे दवा लेनी है';
          default:
            throw UnsupportedError(call.method);
        }
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Roomi(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speak'));
      await tester.pumpAndSettle();
      expect(find.text('New reminder'), findsOneWidget);
      expect(find.text('Add a task'), findsNothing);
      expect(find.textContaining('detect a time'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('TODO'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speak'));
      await tester.pumpAndSettle();
      expect(find.text('Add a task'), findsOneWidget);
    },
  );
  testWidgets('Auto adds a spoken TODO then reads both lists in Hinglish', (
    tester,
  ) async {
    final tasks = <Map>[];
    final replies = <Map>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      switch (call.method) {
        case 'smart':
          return {};
        case 'preferences':
          return 'auto';
        case 'list':
          return [
            {
              'id': 1,
              'title': 'Review report',
              'time': DateTime.now().millisecondsSinceEpoch,
              'repeat': 0,
              'speak': true,
            },
          ];
        case 'todos':
          return tasks;
        case 'task':
          tasks.add(call.arguments as Map);
          return null;
        case 'interpretVoice':
          return tasks.isEmpty ? 'todo' : 'brief';
        case 'voice':
          expect(call.arguments, 'auto');
          return tasks.isEmpty
              ? 'Add buy milk to my todo list'
              : 'Mere commitments kya hain?';
        case 'brief':
          replies.add(call.arguments as Map);
          return null;
        default:
          throw UnsupportedError(call.method);
      }
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Roomi(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['Speak', 'Save task', 'Speak']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(tasks.single['title'], 'buy milk');
    expect(replies.first['language'], 'en-IN');
    expect(replies.last['language'], 'mixed');
    expect(replies.last['text'], contains('buy milk'));
    expect(replies.last['text'], contains('Review report'));
  });

  testWidgets(
    'Hindi agenda excludes completed tasks and edits keep the alarm ID',
    (tester) async {
      final row = {
        'id': 135,
        'title': 'Call',
        'time': DateTime.now()
            .add(const Duration(hours: 25))
            .millisecondsSinceEpoch,
        'repeat': 1,
        'speak': false,
      };
      Map? saved;
      String? spoken;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        switch (call.method) {
          case 'smart':
            return {};
          case 'preferences':
            return 'hi-IN';
          case 'todos':
            return [
              {'key': '1', 'title': 'चाय', 'done': false},
              {'key': '2', 'title': 'Done', 'done': true},
            ];
          case 'list':
            return [row];
          case 'save':
            saved = call.arguments as Map;
            return null;
          case 'interpretVoice':
            return 'unknown';
          case 'voice':
            expect(call.arguments, 'hi-IN');
            return 'आज मुझे क्या करना है';
          case 'brief':
            spoken = call.arguments['text'];
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Roomi(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reminders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Call'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Call home');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saved?['id'], 135);
      expect(saved?['title'], 'Call home');
      expect(saved?['speak'], false);
      await tester.tap(find.text('Speak'));
      await tester.pumpAndSettle();
      expect(spoken, contains('चाय'));
      expect(spoken, isNot(contains('Done')));
      expect(spoken, isNot(contains('Call')));
      expect(find.text('Reminders left today'), findsNothing);
    },
  );
  testWidgets('Review and save a spoken weekday reminder', (tester) async {
    final rows = <Map>[];
    var first = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
      call,
    ) async {
      switch (call.method) {
        case 'smart':
          return {};
        case 'preferences':
          return 'en-IN';
        case 'todos':
          return [];
        case 'list':
          return rows;
        case 'interpretVoice':
          return 'unknown';
        case 'voice':
          if (first) {
            first = false;
            return 'Remind me to mark attendance';
          }
          return 'every weekday at 9:30 am';
        case 'brief':
          return null;
        case 'save':
          rows.add(call.arguments as Map);
          return null;
        default:
          throw UnsupportedError(call.method);
      }
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Roomi(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle();
    expect(find.text('mark attendance'), findsOneWidget);
    expect(rows, isEmpty);
    await tester.tap(find.text('Continue speaking'));
    await tester.pumpAndSettle();
    expect(find.text('mark attendance'), findsOneWidget);
    if (find.text('Move to Monday').evaluate().isNotEmpty) {
      await tester.tap(find.text('Move to Monday'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Save reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reminders'));
    await tester.pumpAndSettle();
    expect(rows.single['repeat'], 2);
    expect(rows.single['speak'], true);
    expect(find.text('mark attendance'), findsOneWidget);
  });
}
