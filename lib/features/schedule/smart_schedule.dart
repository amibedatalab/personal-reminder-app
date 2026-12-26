import 'package:roomi/core/theme.dart';
import 'package:roomi/core/platform.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

Map linkReminders(Map data, List reminders) {
  final byKey = {
    for (final r in reminders)
      if (r['bookingKey'] != null) r['bookingKey']: r,
  };
  Map link(Map event) {
    final r = byKey[event['key']];
    if (r == null || event['pending'] == true) return event;
    return {
      ...event,
      'reminder': r,
      'alert': r['time'],
      if (r['customTitle'] == true) 'title': r['title'],
    };
  }

  return {
    ...data,
    for (final name in ['entries', 'calendarRows'])
      name: [for (final event in data[name] ?? []) link(event)],
  };
}

List<Map> activeEvents(Map state) {
  final items = <Map>[
    for (final e in state['entries'] ?? [])
      if (e['pending'] != true) e,
  ];
  for (final e in state['calendarRows'] ?? []) {
    if (!items.any((b) => b['time'] == e['time'] && b['calendar'] != true)) {
      items.add(e);
    }
  }
  return items..sort((a, b) => a['time'].compareTo(b['time']));
}

String eventTime(BuildContext context, Map item) {
  if (item['dateOnly'] == true) return 'Choose reminder time';
  if (item['allDay'] == true) return 'All day';
  final d = DateTime.fromMillisecondsSinceEpoch(item['time']);
  if (item['calendar'] == true && d.isBefore(DateTime.now())) return 'Now';
  return TimeOfDay.fromDateTime(d).format(context);
}

class SmartPage extends StatefulWidget {
  const SmartPage({
    super.key,
    required this.data,
    required this.changed,
    this.editReminder,
  });
  final Future<void> Function(Map)? editReminder;
  final ValueNotifier<Map> data;
  final Future<void> Function() changed;
  @override
  State<SmartPage> createState() => _SmartPageState();
}

class _SmartPageState extends State<SmartPage> {
  Future<void> run(String method, [Object? args]) async {
    try {
      await bridge.invokeMethod(method, args);
      await widget.changed();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please check Android permissions and try again.'),
          ),
        );
      }
    }
  }

  Widget chip(IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(15),
    ),
    child: Icon(icon, color: const Color(0xff214b43), size: 23),
  );
  Widget surface(Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xffe0ebe5)),
    ),
    child: child,
  );
  Widget heading(String label) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 12),
    child: Text(
      label,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 19,
        color: Color(0xff183e35),
      ),
    ),
  );
  Widget feature(
    IconData icon,
    Color tint,
    String name,
    String detail, {
    Widget? control,
    Widget? below,
  }) => surface(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            chip(icon, tint),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ?control,
          ],
        ),
        const SizedBox(height: 10),
        Text(
          detail,
          style: const TextStyle(height: 1.45, color: Color(0xff475f59)),
        ),
        if (below != null) ...[const SizedBox(height: 12), below],
      ],
    ),
  );
  bool savingGroup = false;
  Future<void> approveSubscriptions(List<Map> entries) async {
    if (savingGroup) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Reminder time for each subscription',
    );
    if (time == null || !mounted) return;
    final dates = entries.map((e) {
      final day = DateTime.fromMillisecondsSinceEpoch(e['time']);
      return DateTime(day.year, day.month, day.day, time.hour, time.minute);
    }).toList();
    if (dates.any((date) => !date.isAfter(DateTime.now()))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choose a later time for today or set these separately.',
          ),
        ),
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Set ${entries.length} reminders?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Roomi will read these names aloud at ${time.format(c)} on each date.',
              ),
              for (final (i, event) in entries.indexed) ...[
                const SizedBox(height: 12),
                Text(
                  event['title'],
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(MaterialLocalizations.of(c).formatFullDate(dates[i])),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Set reminders'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    setState(() => savingGroup = true);
    var count = 0;
    String? problem;
    try {
      for (final (i, event) in entries.indexed) {
        if (!mounted) break;
        await bridge.invokeMethod('approveAlert', {
          'key': event['key'],
          'chosen': dates[i].millisecondsSinceEpoch,
          'title': event['title'],
          'lead': 0,
          'speak': true,
        });
        count++;
      }
    } on PlatformException catch (e) {
      problem = e.message ?? 'Please check reminder permissions.';
    } finally {
      if (mounted) {
        setState(() => savingGroup = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saved $count of ${entries.length} reminders. ${problem ?? ""}'
                  .trim(),
            ),
          ),
        );
        await widget.changed();
      }
    }
  }

  Future<void> approve(Map event) async {
    var start = DateTime.fromMillisecondsSinceEpoch(event['time']);
    final dateOnly = event['dateOnly'] == true;
    if (dateOnly) {
      final selected = await showTimePicker(
        context: context,
        helpText:
            'Reminder time · ${MaterialLocalizations.of(context).formatMediumDate(start)}',
        initialTime: DateUtils.isSameDay(start, DateTime.now())
            ? TimeOfDay.fromDateTime(
                DateTime.now().add(const Duration(minutes: 10)),
              )
            : const TimeOfDay(hour: 9, minute: 0),
      );
      if (selected == null || !mounted) return;
      start = DateTime(
        start.year,
        start.month,
        start.day,
        selected.hour,
        selected.minute,
      );
      if (!start.isAfter(DateTime.now())) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a time later today.')),
        );
        return;
      }
    }
    final calendar = event['calendar'] == true;
    final choices = <int, String>{
      5: '5 min',
      10: '10 min',
      15: '15 min',
      30: '30 min',
      60: '1 hour',
      120: '2 hours',
      1440: '1 day',
      0: 'At start',
      if (!calendar) -1: 'No reminder',
    };
    final valid = choices.keys
        .where(
          (m) =>
              m < 0 ||
              start.subtract(Duration(minutes: m)).isAfter(DateTime.now()),
        )
        .toList();
    if (valid.isEmpty) return;
    var lead = valid.contains(30)
        ? 30
        : valid
              .where((m) => m <= 30)
              .lastWhere((m) => m > 0, orElse: () => valid.first);
    if (dateOnly) lead = 0;
    String customName = event['subscription'] == true ? event['title'] : '';
    bool speak = true, busy = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              22,
              22,
              22,
              22 + MediaQuery.viewInsetsOf(c).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dateOnly ? 'Confirm reminder' : 'Remind me before',
                  style: Theme.of(c).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  '${event["title"]} · ${MaterialLocalizations.of(c).formatMediumDate(start)} · ${dateOnly ? "No event time listed" : eventTime(c, event)}',
                ),
                const SizedBox(height: 18),
                if (!dateOnly)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final m in valid)
                        ChoiceChip(
                          label: Text(choices[m]!),
                          selected: m == lead,
                          onSelected: busy
                              ? null
                              : (_) => update(() {
                                  lead = m;
                                  error = null;
                                }),
                        ),
                    ],
                  ),
                if (lead >= 0) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Alert · ${MaterialLocalizations.of(c).formatMediumDate(start.subtract(Duration(minutes: lead)))} · ${TimeOfDay.fromDateTime(start.subtract(Duration(minutes: lead))).format(c)}',
                  ),
                  if (!calendar) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: customName,
                      enabled: !busy,
                      onChanged: (v) => customName = v,
                      decoration: InputDecoration(
                        labelText: 'Reminder name (optional)',
                        hintText: event['title'],
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Read aloud'),
                    value: speak,
                    onChanged: (v) => update(() => speak = v),
                  ),
                ],
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: Theme.of(c).colorScheme.error),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          update(() => busy = true);
                          try {
                            if (lead >= 0) {
                              await bridge.invokeMethod('approveAlert', {
                                'key': event['key'],
                                'lead': lead,
                                if (customName.trim().isNotEmpty)
                                  'title': customName.trim(),
                                if (dateOnly)
                                  'chosen': start.millisecondsSinceEpoch,
                                'speak': speak,
                              });
                            } else {
                              await bridge.invokeMethod('review', {
                                'key': event['key'],
                                'action': 'approve',
                              });
                            }
                            if (c.mounted) Navigator.pop(c);
                          } on PlatformException catch (e) {
                            if (c.mounted) {
                              update(() {
                                busy = false;
                                error =
                                    e.message ??
                                    'Unable to approve. Please retry.';
                              });
                            }
                          }
                        },
                  child: Text(
                    calendar
                        ? 'Save calendar reminder'
                        : lead < 0
                        ? 'Approve without reminder'
                        : 'Approve & set reminder',
                  ),
                ),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(c),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) await widget.changed();
  }

  Widget row(Map e) {
    final date = DateTime.fromMillisecondsSinceEpoch(e['time']);
    final day =
        date.isBefore(DateTime.now()) ||
            DateUtils.isSameDay(date, DateTime.now())
        ? 'Today'
        : MaterialLocalizations.of(context).formatMediumDate(date);
    final icon = switch (e['title']) {
      'Show' => Icons.local_movies_outlined,
      'Train' => Icons.train_outlined,
      'Flight' => Icons.flight_takeoff,
      'Appointment' => Icons.access_time_rounded,
      'Stay' => Icons.hotel_outlined,
      'Delivery' => Icons.inventory_2_outlined,
      _ => Icons.event_available_outlined,
    };
    final pending = e['pending'] == true;
    return surface(
      Column(
        children: [
          Row(
            children: [
              chip(
                icon,
                pending ? const Color(0xffffe6c1) : const Color(0xffdaf3ed),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e['title'],
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    Text('$day · ${eventTime(context, e)}'),
                  ],
                ),
              ),
              if (!pending && e['calendar'] != true)
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () =>
                      run('review', {'key': e['key'], 'action': 'remove'}),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          if ((e['alert'] ?? 0) > 0)
            Text(
              'Reminder · ${MaterialLocalizations.of(context).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(e['alert']))} · ${TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(e['alert'])).format(context)}',
            ),
          if (e['reminder'] != null && widget.editReminder != null)
            TextButton.icon(
              onPressed: () => widget.editReminder!(e['reminder']),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit reminder'),
            )
          else if (e['automatic'] == true)
            const Text('Automatic reminder')
          else if (e['calendar'] == true && date.isAfter(DateTime.now()))
            TextButton.icon(
              icon: const Icon(Icons.add_alarm),
              label: Text(
                (e['alert'] ?? 0) > 0 ? 'Change reminder' : 'Set reminder',
              ),
              onPressed: () => approve(e),
            ),
          if (pending) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () =>
                      run('review', {'key': e['key'], 'action': 'remove'}),
                  child: const Text('Dismiss'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => approve(e),
                  icon: const Icon(Icons.check),
                  label: Text(
                    e['dateOnly'] == true ? 'Choose time' : 'Approve',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff5f8f3),
    appBar: AppBar(
      backgroundColor: const Color(0xfff5f8f3),
      foregroundColor: green,
      title: const Text(
        'Smart Schedule',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
    ),
    body: SafeArea(
      child: ValueListenableBuilder(
        valueListenable: widget.data,
        builder: (context, data, _) {
          final pending = [
            for (final e in data['entries'] ?? [])
              if (e['pending'] == true) e,
          ]..sort((a, b) => a['time'].compareTo(b['time']));
          final subscriptions = pending
              .where((e) => e['subscription'] == true)
              .cast<Map>()
              .toList();
          final events = activeEvents(data);
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    colors: [Color(0xff103d38), Color(0xff176857)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          color: Color(0xffdafa95),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            pending.isNotEmpty
                                ? 'Ready for review'
                                : events.isEmpty
                                ? 'A little room to plan'
                                : 'Your next stop',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      pending.isNotEmpty
                          ? 'Check your suggestions before adding them to your briefing.'
                          : events.isEmpty
                          ? 'Bring your bookings and calendar together for your daily briefing.'
                          : '${events.first["title"]} · ${MaterialLocalizations.of(context).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(events.first["time"]))} · ${eventTime(context, events.first)}',
                      style: const TextStyle(
                        color: Color(0xffdcf5ea),
                        height: 1.45,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${events.length} upcoming     •     ${pending.length} to review',
                      style: const TextStyle(
                        color: Color(0xffdafa95),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              if (pending.isNotEmpty) ...[
                heading('For your approval'),
                if (subscriptions.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FilledButton.icon(
                      onPressed: savingGroup
                          ? null
                          : () => approveSubscriptions(subscriptions),
                      icon: const Icon(Icons.alarm_add),
                      label: Text(
                        'Set ${subscriptions.length} subscription reminders',
                      ),
                    ),
                  ),
                for (final e in pending)
                  AbsorbPointer(absorbing: savingGroup, child: row(e)),
              ],
              heading('Import a screenshot or PDF'),
              surface(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Roomi reads screenshots and unlocked PDFs (up to 20 pages) on this device. Review the suggested category and time before saving.',
                      style: TextStyle(height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    if (data['reading'] == true) ...[
                      const LinearProgressIndicator(),
                      const Text('Reading on your device…'),
                    ] else
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          FilledButton.icon(
                            onPressed: () => run('pickTicket', 'image'),
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Screenshot'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => run('pickTicket', 'pdf'),
                            icon: const Icon(Icons.picture_as_pdf_outlined),
                            label: const Text('PDF ticket'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (events.isNotEmpty) ...[
                heading('Coming up'),
                for (final e in events) row(e),
              ],
              heading('Find your plans'),
              feature(
                Icons.calendar_month_outlined,
                const Color(0xffdafa95),
                'Phone calendar',
                'See 7 days of event times. Manual alerts stay at the time you choose.',
                control: Switch(
                  value: data['calendar'] == true,
                  onChanged: (v) => run('calendar', v),
                ),
              ),
              if (data['calendar'] == true)
                feature(
                  Icons.notifications_active_outlined,
                  const Color(0xffd9f5ed),
                  'Auto Calendar Reminders',
                  'Get one spoken alert per start time for timed events. Roomi follows changes and cancellations. If the notice period has passed, the alert comes at the start.',
                  control: Switch(
                    value: data['autoCalendar'] == true,
                    onChanged: (v) => run('autoCalendar', {
                      'on': v,
                      'lead': data['lead'] ?? 30,
                    }),
                  ),
                  below: data['autoCalendar'] == true
                      ? DropdownButton<int>(
                          isExpanded: true,
                          value: data['lead'] ?? 30,
                          items:
                              const {
                                    0: 'At event start',
                                    5: '5 minutes before',
                                    10: '10 minutes before',
                                    15: '15 minutes before',
                                    30: '30 minutes before',
                                    60: '1 hour before',
                                    120: '2 hours before',
                                    1440: '1 day before',
                                  }.entries
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(e.value),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              run('autoCalendar', {'on': true, 'lead': v});
                            }
                          },
                        )
                      : null,
                ),
              if (data['calendarError'] == true)
                const Text(
                  'Check calendar access and Alarms & reminders in Android settings.',
                ),
              feature(
                Icons.share_outlined,
                const Color(0xffffe6c1),
                'Share with Roomi',
                'Share text, a screenshot or a PDF with Roomi. Try a delivery screenshot or a ticket with a date and time.',
              ),
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Suggestions are temporary. Choose an optional reminder when approving. Removing a booking also cancels its linked reminder.',
                  style: TextStyle(height: 1.5, color: Color(0xff526861)),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
