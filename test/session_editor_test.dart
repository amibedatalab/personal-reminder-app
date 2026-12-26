import 'package:roomi/core/platform.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roomi/features/auth/session_gate.dart' show SessionGate;
import 'package:roomi/shared/widgets/task_editor.dart';

void main() {
  test('selection styling and bullets survive reopening', () {
    final d = TaskText('Buy milk\nCall home', null);
    d.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    for (final bit in [1, 2, 4]) {
      d.toggle(bit);
    }
    d.selection = TextSelection(baseOffset: 0, extentOffset: d.text.length);
    d.bullets();
    expect(d.text, '• Buy milk\n• Call home');
    final restored = TaskText(d.text, d.encode());
    expect(restored.marks.sublist(2, 5), [7, 7, 7]);
    expect(restored.marks[6], 0);
    d.dispose();
    restored.dispose();
  });
  testWidgets(
    'login persists, long task and subtask survive editing, logout clears session',
    (t) async {
      bool signed = false;
      Map? saved;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(bridge, (
        call,
      ) async {
        switch (call.method) {
          case 'session':
            return signed;
          case 'setSession':
            signed = call.arguments as bool;
            return null;
          case 'smart':
            return {};
          case 'preferences':
            return 'auto';
          case 'list':
            return [];
          case 'todos':
            return [?saved];
          case 'task':
            saved = call.arguments as Map;
            return null;
          default:
            throw UnsupportedError(call.method);
        }
      });
      Future<void> open() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: SessionGate(),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await open();
      await tap(find.text('Log in'));
      expect(signed, false);
      await t.enterText(find.byType(TextField).first, 'demo');
      await t.enterText(find.byType(TextField).last, 'roomi123');
      await tap(find.text('Log in'));
      expect(signed, true);
      await open();
      await tap(find.text('TODO'));
      await tap(find.text('Task'));
      final long = 'Plan for today. ' * 28;
      await t.enterText(find.byType(TextField).first, long);
      await tap(find.text('Add subtask'));
      await t.enterText(find.byType(TextField).last, 'Call');
      await tap(find.byType(Checkbox).first);
      await tap(find.text('Save task'));
      expect(saved!['title'], long);
      expect(subtasks(saved).single['done'], true);
      await tap(find.text('1 of 1 subtasks done'));
      expect(find.text('Call'), findsOneWidget);
      await tap(find.text('Cancel'));
      await tap(find.byTooltip('Log out'));
      expect(signed, false);
      await open();
      expect(find.text('Log in'), findsOneWidget);
    },
  );
}
