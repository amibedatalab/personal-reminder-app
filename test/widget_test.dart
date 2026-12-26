import 'package:flutter_test/flutter_test.dart';
import 'package:roomi/utils/command.dart';

void main() {
  test('automatic style and task routing', () {
    expect(speechStyle('आज मुझे क्या करना है'), 'hi-IN');
    expect(speechStyle("What's my schedule for today?"), 'en-IN');
    expect(todayQuery("What's my schedule for today?"), isTrue);
    expect(speechStyle("आज मेरी meeting है"), 'mixed');
    expect(spokenTask('मेरी लिस्ट में दूध लाना जोड़ दो'), 'दूध लाना');
    expect(spokenTask('todo list mein call mom add karo'), 'call mom');
  });
  test('Hindi times and agenda requests', () {
    final now = DateTime(2026, 12, 21, 8);
    final p = parse('मुझे कल शाम पाँच बजे दवा लेने की याद दिलाना', now);
    expect(p.title, 'दवा लेने');
    expect(p.time, DateTime(2026, 12, 22, 17));
    expect(
      parse('मुझे दस मिनट बाद पानी पीने की याद दिलाना', now).time,
      now.add(const Duration(minutes: 10)),
    );
    expect(
      parse('हर रोज सुबह साढ़े नौ बजे हाज़िरी', now).time,
      DateTime(2026, 12, 21, 9, 30),
    );
    expect(todayQuery('आज मुझे क्या करना है?'), true);
    expect(todayQuery('What is for today for me?'), true);
    expect(todayQuery('Remind me to read today at 5pm'), false);
  });
  final now = DateTime(2026, 12, 21, 8);
  test('attendance command', () {
    final p = parse(
      'Remind me to mark attendance every weekday at 9:30 AM',
      now,
    );
    expect(p.title, 'mark attendance');
    expect(p.time, DateTime(2026, 12, 21, 9, 30));
    expect(p.repeat, 2);
  });
  test('relative and absolute times', () {
    expect(
      parse('Stretch in 10 minutes', now).time,
      now.add(const Duration(minutes: 10)),
    );
    expect(
      parse('Call tomorrow at 12 pm', now).time,
      DateTime(2026, 12, 22, 12),
    );
    expect(parse('Rest at 12 am', now).time, DateTime(2026, 12, 22));
    expect(parse('Read at 25:15', now).time, isNull);
  });
}
