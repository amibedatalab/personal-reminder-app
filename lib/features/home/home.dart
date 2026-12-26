import 'package:roomi/core/theme.dart';
import 'package:roomi/core/platform.dart';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:roomi/shared/widgets/task_editor.dart';
import 'package:roomi/utils/command.dart';
import 'package:roomi/features/voice/voice_panel.dart';

import 'package:roomi/features/schedule/smart_schedule.dart';
import 'package:roomi/features/finance/finance.dart';

const repeats = ['Once', 'Daily', 'Weekdays'];

class Roomi extends StatefulWidget {
  const Roomi({super.key, this.logout});
  final VoidCallback? logout;
  @override
  State<Roomi> createState() => _RoomiState();
}

class _RoomiState extends State<Roomi> {
  List rows = [], tasks = [];
  int tab = 0;
  String mode = 'auto';
  String language = 'en-IN';
  bool get mixed => language == 'mixed';
  bool get hindi => language == 'hi-IN';
  List get today => rows
      .where(
        (r) => DateUtils.isSameDay(
          DateTime.fromMillisecondsSinceEpoch(r['time']),
          DateTime.now(),
        ),
      )
      .toList();
  final smart = ValueNotifier<Map>({});
  List<Map> get schedule => activeEvents(smart.value)
      .where(
        (e) =>
            (e['calendar'] == true &&
                e['time'] <= DateTime.now().millisecondsSinceEpoch) ||
            DateUtils.isSameDay(
              DateTime.now(),
              DateTime.fromMillisecondsSinceEpoch(e['time']),
            ),
      )
      .toList();
  Future<void> loadSmart() async {
    final data = await bridge.invokeMapMethod('smart') ?? {};
    final reminders = await bridge.invokeListMethod('list') ?? [];
    if (!mounted) return;
    setState(() {
      rows = reminders;
      smart.value = linkReminders(data, reminders);
    });
    if ((data['message'] ?? '').isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(data['message']),
          action: ModalRoute.of(context)?.isCurrent == true
              ? SnackBarAction(label: 'Review', onPressed: openSmart)
              : null,
        ),
      );
    }
  }

  void openSmart() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SmartPage(
          data: smart,
          changed: refresh,
          editReminder: (item) => add(false, item),
        ),
      ),
    );
  }

  Future<void> brief([int scope = 0]) async {
    await refresh();
    if (!mounted) return;
    final timed = <Map>[
      if (scope != 2)
        ...(scope == 1 ? rows : today.where((e) => e['bookingKey'] == null)),
      if (scope == 0) ...schedule,
    ]..sort((a, b) => a['time'].compareTo(b['time']));
    final lines = <String>[
      for (final e in timed)
        '${scope == 1 ? stamp(DateTime.fromMillisecondsSinceEpoch(e['time'])) : eventTime(context, e)}. ${e['title']}',
      if (scope != 1)
        for (final t in tasks)
          if (!t['done']) t['title'],
    ];
    final msg = lines.isEmpty && scope != 0
        ? (scope == 2
              ? (hindi || mixed
                    ? 'आपका कोई काम बाकी नहीं है।'
                    : 'You have no pending tasks.')
              : (hindi || mixed
                    ? 'कोई रिमाइंडर नहीं है।'
                    : 'You have no upcoming reminders.'))
        : scope == 1
        ? '${hindi || mixed ? "आपके रिमाइंडर" : "Your upcoming reminders"}. ${lines.join(". ")}'
        : scope == 2
        ? '${hindi || mixed ? "आपके बाकी काम" : "Your pending tasks"}. ${lines.join(". ")}'
        : mixed
        ? (lines.isEmpty
              ? 'आज के लिए आपकी list clear है।'
              : 'ज़रूर, आज का schedule ये है। ${lines.join('. ')}')
        : lines.isEmpty
        ? (hindi
              ? 'आज के लिए आपका कोई काम बाकी नहीं है।'
              : 'You’re all caught up for today.')
        : (hindi
                  ? 'ज़रूर। आज आपके लिए ये काम हैं। '
                  : 'Of course. Here’s what’s left for today. ') +
              lines.join('. ');
    if (lines.isEmpty) notice(msg);
    final summary = msg.length > 3500
        ? '${msg.substring(0, 3450)}… Open Roomi for the full list.'
        : msg;
    try {
      await bridge.invokeMethod('brief', {
        'language': language,
        'text': summary,
      });
    } catch (e) {
      notice(e);
    }
  }

  Future<bool> task(Map data) async {
    try {
      await bridge.invokeMethod('task', data);
      await refresh();
      return true;
    } catch (e) {
      notice(e);
      return false;
    }
  }

  Future<void> confirmVoice(bool todo) async {
    final text = mixed
        ? (todo
              ? 'आपकी list में task add कर दिया है।'
              : 'आपका reminder set हो गया है।')
        : hindi
        ? (todo
              ? 'आपकी सूची में काम जोड़ दिया है।'
              : 'ज़रूर, समय पर याद दिलाऊँगी।')
        : (todo
              ? 'Of course. I’ve added that to your list.'
              : 'Of course. I’ll remind you then.');
    try {
      await bridge.invokeMethod('brief', {'text': text, 'language': language});
    } catch (e) {
      notice(e);
    }
  }

  final meter = VoiceMeter();
  bool recording = false;
  Future<void> control(String method) async {
    try {
      await bridge.invokeMethod(method);
    } catch (e) {
      notice(e);
    }
  }

  Widget continuation(Future<void> Function() start) => ListenableBuilder(
    listenable: meter,
    builder: (context, _) {
      if (!meter.active) {
        return TextButton.icon(
          icon: const Icon(Icons.mic),
          label: const Text('Continue speaking'),
          onPressed: start,
        );
      }
      return Wrap(
        children: [
          FilledButton.icon(
            icon: const Icon(Icons.stop_rounded),
            label: const Text('Stop'),
            onPressed: () => control('stopVoice'),
          ),
          TextButton(
            onPressed: () => control('cancelVoice'),
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
  Future<String?> listen() async {
    if (recording) return null;
    setState(() => recording = true);
    meter.begin();
    try {
      final phrase = await bridge.invokeMethod<String>('voice', mode);
      return phrase == null || phrase.trim().isEmpty ? null : phrase.trim();
    } catch (e) {
      notice(e);
      return null;
    } finally {
      if (mounted) {
        meter.end();
        setState(() => recording = false);
      }
    }
  }

  Future<void> editTask(String initial, [Map? item, bool voice = false]) async {
    final result = await showModalBottomSheet<Map>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xfff5f8f3),
      builder: (c) => TaskEditor(
        initial: initial,
        item: item,
        voice: voice
            ? (draft) => continuation(() async {
                final extra = await listen();
                if (!c.mounted || extra == null) return;
                draft.value = draft.value.copyWith(
                  selection: TextSelection.collapsed(offset: draft.text.length),
                );
                draft.text = '${draft.text} $extra';
              })
            : null,
      ),
    );
    if (result != null) {
      final saved = await task({
        ...result,
        'key': item?['key'] ?? DateTime.now().microsecondsSinceEpoch.toString(),
        'done': item?['done'] ?? false,
      });
      if (voice && saved) await confirmVoice(true);
    }
  }

  Widget agenda() => ListView(
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Today',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            tooltip: 'Read tasks aloud',
            onPressed: recording ? null : () => brief(2),
            icon: const Icon(Icons.volume_up_outlined),
          ),
          TextButton.icon(
            onPressed: () => editTask(''),
            icon: const Icon(Icons.add),
            label: const Text('Task'),
          ),
        ],
      ),
      if (tasks.isEmpty) const Text('No tasks yet. Tap + Task to add one.'),
      for (final item in tasks)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 7),
          leading: Checkbox(
            value: item['done'],
            onChanged: (v) => task({...item, 'done': v}),
          ),
          title: taskLabel(item),
          onTap: () => editTask(item['title'], item),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Edit task',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => editTask(item['title'], item),
              ),
              IconButton(
                tooltip: 'Remove task',
                icon: const Icon(Icons.close),
                onPressed: () async {
                  await task({'key': item['key'], 'delete': true});
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Task removed'),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () => task(item),
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
    ],
  );
  late final AppLifecycleListener listener;
  @override
  void initState() {
    super.initState();
    bridge.setMethodCallHandler((call) async {
      if (call.method == 'smartChanged') {
        await refresh();
        return;
      }
      if (!meter.active) return;
      if (call.method == 'voiceLevel') {
        meter.level((call.arguments as num).toDouble());
      }
      if (call.method == 'voiceProgress') {
        meter.progress(call.arguments['status'], call.arguments['text']);
      }
    });
    listener = AppLifecycleListener(onResume: refresh);
    bridge.invokeMethod<String>('preferences').then((v) {
      if (mounted && v != null) {
        setState(() {
          mode = v;
          if (v != "auto") language = v;
        });
      }
    });
    refresh();
  }

  @override
  void dispose() {
    bridge.setMethodCallHandler(null);
    if (recording) control('cancelVoice');
    smart.dispose();
    meter.dispose();
    listener.dispose();
    super.dispose();
  }

  void notice(Object e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is PlatformException ? e.message ?? e.code : e.toString(),
          ),
        ),
      );
    }
  }

  Future<void> refresh() async {
    try {
      await loadSmart();
      final todos = await bridge.invokeListMethod('todos') ?? [];
      todos.sort((a, b) => a['key'].compareTo(b['key']));
      if (mounted) {
        setState(() {
          tasks = todos;
        });
      }
    } catch (e) {
      notice(e);
    }
  }

  String stamp(DateTime t) =>
      '${MaterialLocalizations.of(context).formatMediumDate(t)}  ·  ${TimeOfDay.fromDateTime(t).format(context)}';
  Future<void> add([bool voice = false, Map? item]) async {
    try {
      final raw = voice ? await listen() : '';
      if (!mounted || raw == null) return;
      final now = DateTime.now();
      final result = parse(raw, now);
      if (voice) {
        setState(() => language = mode == 'auto' ? speechStyle(raw) : mode);
        String? intent;
        try {
          intent = await bridge.invokeMethod<String>('interpretVoice', raw);
        } on MissingPluginException {
          intent = null;
        } on PlatformException {
          intent = null;
        }
        if (!mounted) return;
        final explicit = spokenTask(raw);
        final reminder =
            result.time != null ||
            result.repeat != 0 ||
            RegExp(
              r'remind|याद दिल|yaad dil|रिमाइंडर|अलार्म|alarm',
              caseSensitive: false,
            ).hasMatch(raw);
        final query =
            todayQuery(raw) ||
            (intent == 'brief' &&
                !RegExp(
                  r'कल|tomorrow|\bkal\b',
                  caseSensitive: false,
                ).hasMatch(raw));
        if (explicit == null && !reminder && query) {
          await brief();
          return;
        }
        if (explicit != null ||
            (!reminder &&
                (intent == 'todo' || (tab == 2 && intent != 'reminder')))) {
          setState(() => tab = 2);
          await editTask(explicit ?? raw, null, true);
          return;
        }
      } else if (item == null && tab == 2) {
        await editTask('');
        return;
      }
      var t = item != null
          ? DateTime.fromMillisecondsSinceEpoch(item['time'])
          : result.time ?? now.add(const Duration(minutes: 10));
      var r = item?['repeat'] ?? result.repeat;
      var speak = item?['speak'] ?? true;
      final title = TaskText(item?['title'] ?? result.title, item?['styles']);
      final steps = subtasks(item);
      String? error = voice && result.time == null
          ? "I couldn’t detect a time. Please check the time below."
          : null;
      bool busy = false;
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                22,
                22,
                22,
                MediaQuery.viewInsetsOf(ctx).bottom +
                    MediaQuery.paddingOf(ctx).bottom +
                    24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item == null ? 'New reminder' : 'Edit reminder',
                    style: Theme.of(ctx).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  if (item?['automatic'] == true)
                    const Text(
                      'Changing the time or repeat setting makes this a manual reminder. It will stop following calendar changes.',
                    ),
                  FormattedEntry(
                    draft: title,
                    steps: steps,
                    autofocus: !voice && item == null,
                    reminder: true,
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                  if (voice)
                    continuation(() async {
                      final extra = await listen();
                      if (!ctx.mounted || extra == null) return;
                      final p = parse(
                        '${title.text.trim()} $extra',
                        DateTime.now(),
                      );
                      update(() {
                        title.text = p.title;
                        t = p.time ?? t;
                        if (p.repeat != 0) r = p.repeat;
                        error = null;
                      });
                    }),
                  if (!voice)
                    TextButton(
                      onPressed: () {
                        final p = parse(title.text, DateTime.now());
                        update(() {
                          title.text = p.title;
                          t = p.time ?? t;
                          r = p.repeat;
                          error = p.time == null
                              ? 'Choose the time below'
                              : null;
                        });
                      },
                      child: const Text('Use time and repeat from text'),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.schedule),
                    label: Text(stamp(t)),
                    onPressed: () async {
                      final today = DateTime.now();
                      final date = await showDatePicker(
                        context: ctx,
                        firstDate: today,
                        lastDate: DateTime(today.year + 10),
                        initialDate: t.isBefore(today) ? today : t,
                      );
                      if (date == null || !ctx.mounted) return;
                      final clock = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(t),
                      );
                      if (clock != null && ctx.mounted) {
                        update(() {
                          error = null;
                          t = DateTime(
                            date.year,
                            date.month,
                            date.day,
                            clock.hour,
                            clock.minute,
                          );
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<int>(
                    segments: [
                      for (int i = 0; i < 3; i++)
                        ButtonSegment(value: i, label: Text(repeats[i])),
                    ],
                    selected: {r},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => update(() => r = s.first),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Read aloud'),
                    subtitle: const Text('May be heard while locked'),
                    value: speak,
                    onChanged: (v) => update(() => speak = v),
                  ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            if (title.text.trim().isEmpty ||
                                !t.isAfter(DateTime.now())) {
                              update(
                                () => error =
                                    'Enter a task and choose a future time',
                              );
                              return;
                            }
                            if (r == 2 && t.weekday > 5) {
                              update(
                                () => t = DateTime(
                                  t.year,
                                  t.month,
                                  t.day + 8 - t.weekday,
                                  t.hour,
                                  t.minute,
                                ),
                              );
                              return;
                            }
                            update(() => busy = true);
                            try {
                              await bridge.invokeMethod('save', {
                                if (item != null) 'id': item['id'],
                                if (item?['bookingKey'] != null)
                                  'bookingKey': item!['bookingKey'],
                                if (item?['bookingKey'] != null)
                                  'customTitle':
                                      item?['customTitle'] == true ||
                                      title.text != item?['title'],
                                'language': voice
                                    ? language
                                    : item?['language'] ??
                                          (mode == 'auto'
                                              ? speechStyle(title.text)
                                              : mode),
                                'title': title.text,
                                'styles': title.encode(),
                                'steps': jsonEncode(
                                  steps
                                      .where((s) => s['text'].trim().isNotEmpty)
                                      .toList(),
                                ),
                                'time': t.millisecondsSinceEpoch,
                                'repeat': r,
                                'speak': speak,
                              });
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (voice) await confirmVoice(false);
                            } catch (e) {
                              if (ctx.mounted) {
                                update(() {
                                  busy = false;
                                  error = e is PlatformException
                                      ? e.message
                                      : 'Unable to schedule';
                                });
                              }
                            }
                          },
                    child: Text(
                      r == 2 && t.weekday > 5
                          ? 'Move to Monday'
                          : item == null
                          ? 'Save reminder'
                          : 'Save changes',
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
      await refresh();
    } catch (e) {
      notice(e);
    }
  }

  Widget assistant() => VoicePanel(
    compact: tab != 0,
    meter: meter,
    start: () => add(true),
    stop: () => control('stopVoice'),
    cancel: () => control('cancelVoice'),
    hint: tab == 2
        ? 'Try “Add buy milk to my list”'
        : tab == 1
        ? 'Try “Remind me at 6 PM to call home”'
        : hindi
        ? 'पूछें “आज मुझे क्या करना है?”'
        : 'Try “What’s on my schedule today?”',
  );
  Widget group(String title, int count, VoidCallback create, Widget content) =>
      Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$title  ·  $count',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xff193d36),
                  ),
                ),
              ),
              IconButton(
                tooltip: title == 'To-dos' ? 'Add task' : 'New reminder',
                onPressed: create,
                icon: const Icon(
                  Icons.add_circle_outline_rounded,
                  color: green,
                ),
              ),
            ],
          ),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xffe2ebe4)),
            ),
            child: Material(type: MaterialType.transparency, child: content),
          ),
        ],
      );

  Widget empty(IconData icon, String label) => Padding(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        Icon(icon, color: green),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, style: const TextStyle(color: Color(0xff536b64))),
        ),
      ],
    ),
  );

  Widget dashboard() {
    final now = DateTime.now();
    final period = now.hour < 12
        ? 'morning'
        : now.hour < 17
        ? 'afternoon'
        : 'evening';
    final pending = tasks.where((t) => !t['done']).toList();
    final alarms = today;
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        const SizedBox(height: 8),
        Text(
          MaterialLocalizations.of(context).formatFullDate(now),
          style: const TextStyle(
            color: Color(0xff506c65),
            fontWeight: FontWeight.w500,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Good $period',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 29,
                  letterSpacing: -1,
                  color: Color(0xff123c33),
                ),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Read today aloud',
              onPressed: recording ? null : brief,
              icon: const Icon(Icons.volume_up_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        assistant(),
        if (!recording) ...[
          const SizedBox(height: 12),
          group(
            'Today’s reminders',
            alarms.length,
            () => add(),
            alarms.isEmpty
                ? empty(
                    Icons.notifications_none_rounded,
                    'No more reminders today.',
                  )
                : Column(
                    children: [
                      for (final a in alarms.take(3))
                        ListTile(
                          onTap: () => add(false, a),
                          leading: Icon(
                            a['speak'] ? Icons.volume_up_outlined : Icons.alarm,
                            color: green,
                          ),
                          title: taskLabel(a),
                          trailing: Text(
                            TimeOfDay.fromDateTime(
                              DateTime.fromMillisecondsSinceEpoch(a['time']),
                            ).format(context),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: green,
                            ),
                          ),
                        ),
                      if (alarms.length > 3)
                        TextButton(
                          onPressed: () => setState(() => tab = 1),
                          child: const Text('All reminders'),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          if (schedule.isNotEmpty)
            for (final e in schedule)
              ListTile(
                onTap: e['reminder'] != null
                    ? () => add(false, e['reminder'])
                    : openSmart,
                leading: const Icon(Icons.event_available, color: green),
                title: Text(e['title']),
                trailing: Text(eventTime(context, e)),
              ),
          group(
            'To-dos',
            pending.length,
            () => editTask(''),
            pending.isEmpty
                ? empty(
                    Icons.task_alt_rounded,
                    tasks.isEmpty
                        ? 'No tasks yet. Add one with +.'
                        : 'All caught up!',
                  )
                : Column(
                    children: [
                      for (final t in pending.take(3))
                        ListTile(
                          onTap: () => editTask(t['title'], t),
                          leading: Checkbox(
                            value: false,
                            onChanged: (_) => task({...t, 'done': true}),
                          ),
                          title: taskLabel(t),
                        ),
                      if (pending.length > 3)
                        TextButton(
                          onPressed: () => setState(() => tab = 2),
                          child: const Text('All tasks'),
                        ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff5f8f3),
    bottomNavigationBar: NavigationBar(
      height: 68,
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xffdafa95),
      selectedIndex: tab,
      onDestinationSelected: (i) {
        if (recording) return;
        setState(() => tab = i);
        refresh();
      },
      destinations: [
        const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Home',
        ),
        const NavigationDestination(
          icon: Icon(Icons.notifications_outlined),
          selectedIcon: Icon(Icons.notifications_rounded),
          label: 'Reminders',
        ),
        const NavigationDestination(
          icon: Icon(Icons.checklist_rounded),
          label: 'TODO',
        ),
        const NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          label: 'Finance',
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: green,
                      size: 30,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Roomi',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 25,
                          color: green,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    Badge(
                      isLabelVisible: (smart.value['entries'] ?? []).any(
                        (e) => e['pending'] == true,
                      ),
                      child: IconButton(
                        tooltip: 'Smart Schedule',
                        onPressed: recording ? null : openSmart,
                        icon: const Icon(
                          Icons.calendar_month_outlined,
                          color: green,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: mode,
                        items: const [
                          DropdownMenuItem(value: 'auto', child: Text('Auto')),
                          DropdownMenuItem(
                            value: 'en-IN',
                            child: Text('English'),
                          ),
                          DropdownMenuItem(
                            value: 'hi-IN',
                            child: Text('हिन्दी'),
                          ),
                        ],
                        onChanged: recording
                            ? null
                            : (v) async {
                                if (v == null) return;
                                setState(() {
                                  mode = v;
                                  if (v != 'auto') language = v;
                                });
                                await bridge.invokeMethod('language', v);
                              },
                      ),
                    ),
                    if (widget.logout != null)
                      IconButton(
                        tooltip: 'Log out',
                        onPressed: recording ? null : widget.logout,
                        icon: const Icon(Icons.logout_rounded, color: green),
                      ),
                  ],
                ),
                if (tab == 3)
                  const Expanded(child: FinancePage())
                else if (tab == 0)
                  Expanded(child: dashboard())
                else if (recording)
                  Expanded(child: SingleChildScrollView(child: assistant()))
                else ...[
                  const SizedBox(height: 10),
                  if (MediaQuery.sizeOf(context).height > 500)
                    assistant()
                  else
                    SizedBox(
                      height: 120,
                      child: SingleChildScrollView(child: assistant()),
                    ),
                  const SizedBox(height: 18),
                  if (tab == 1)
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Upcoming',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Read reminders aloud',
                          onPressed: () => brief(1),
                          icon: const Icon(Icons.volume_up_outlined),
                        ),
                        TextButton.icon(
                          onPressed: () => add(),
                          icon: const Icon(Icons.add),
                          label: const Text('Reminder'),
                        ),
                      ],
                    ),
                  if (tab == 2)
                    Expanded(child: agenda())
                  else
                    Expanded(
                      child: rows.isEmpty
                          ? const Center(child: Text('No upcoming reminders.'))
                          : ListView(
                              children: [
                                for (final item in rows)
                                  Card(
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 7,
                                    ),
                                    color: Colors.white,
                                    child: ListTile(
                                      onTap: () => add(false, item),
                                      leading: Icon(
                                        item['speak']
                                            ? Icons.volume_up_outlined
                                            : Icons.notifications_none,
                                        color: green,
                                      ),
                                      title: taskLabel(item),
                                      subtitle: Text(
                                        '${stamp(DateTime.fromMillisecondsSinceEpoch(item["time"]))}\n${repeats[item["repeat"]]}',
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Edit reminder',
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                            onPressed: () => add(false, item),
                                          ),
                                          IconButton(
                                            tooltip: 'Cancel reminder',
                                            icon: const Icon(Icons.close),
                                            onPressed: () async {
                                              final yes =
                                                  await showDialog<bool>(
                                                    context: context,
                                                    builder: (c) => AlertDialog(
                                                      title: const Text(
                                                        'Cancel this reminder?',
                                                      ),
                                                      content: Text(
                                                        item['title'],
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                c,
                                                                false,
                                                              ),
                                                          child: const Text(
                                                            'Keep',
                                                          ),
                                                        ),
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                c,
                                                                true,
                                                              ),
                                                          child: const Text(
                                                            'Cancel reminder',
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                              if (yes == true) {
                                                await bridge.invokeMethod(
                                                  'remove',
                                                  item['id'],
                                                );
                                                await refresh();
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
