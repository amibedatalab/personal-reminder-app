import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:roomi/features/voice/voice_panel.dart';

void main() {
  testWidgets(
    'Inline mic pulses, shows live amplitude and supports Stop and Cancel',
    (tester) async {
      final meter = VoiceMeter();
      var stops = 0, cancels = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VoicePanel(
              meter: meter,
              hint: 'Ready',
              start: meter.begin,
              stop: () {
                stops++;
                meter.end();
              },
              cancel: () {
                cancels++;
                meter.end();
              },
            ),
          ),
        ),
      );
      final pulse = find
          .descendant(
            of: find.byType(VoicePanel),
            matching: find.byType(ScaleTransition),
          )
          .first;
      final initial = tester.widget<ScaleTransition>(pulse).scale.value;
      await tester.pump(const Duration(milliseconds: 800));
      expect(
        tester.widget<ScaleTransition>(pulse).scale.value,
        greaterThan(initial),
      );
      await tester.tap(find.text('Speak'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Stop'), findsOneWidget);
      final bar = find.byKey(const ValueKey('wave-true-0'));
      final quiet = tester.getSize(bar).height;
      meter.progress('Listening…', 'Remind me');
      meter.level(10);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getSize(bar).height, greaterThan(quiet));
      expect(find.text('Remind me'), findsOneWidget);
      await tester.tap(find.text('Stop'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(stops, 1);
      await tester.tap(find.text('Speak'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(cancels, 1);
      expect(find.text('Speak'), findsOneWidget);
    },
  );
}
