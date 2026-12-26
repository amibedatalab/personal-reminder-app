import 'dart:convert';

import 'package:material_ui/material_ui.dart';

// Style offsets use the same UTF-16 units as TextSelection.
class TaskText extends TextEditingController {
  TaskText(String initial, String? encoded)
    : marks = List.filled(initial.length, 0, growable: true),
      super(text: initial) {
    if (encoded != null) {
      for (final run in jsonDecode(encoded)) {
        marks.fillRange(run[0], run[1], run[2]);
      }
    }
  }
  final List<int> marks;
  int? typing;
  int get current {
    final offset = selection.isValid ? selection.start : text.length;
    return typing ?? (offset > 0 ? marks[offset - 1] : marks.firstOrNull ?? 0);
  }

  bool enabled(int bit) {
    if (!selection.isValid || selection.isCollapsed) return current & bit != 0;
    return marks
        .getRange(selection.start, selection.end)
        .every((v) => v & bit != 0);
  }

  void toggle(int bit) {
    if (!selection.isValid || selection.isCollapsed) {
      typing = current ^ bit;
    } else {
      final remove = enabled(bit);
      for (var i = selection.start; i < selection.end; i++) {
        marks[i] = remove ? marks[i] & ~bit : marks[i] | bit;
      }
    }
    notifyListeners();
  }

  @override
  set value(TextEditingValue next) {
    final old = text, updated = next.text;
    if (old != updated) {
      final mask = current;
      var start = 0;
      final limit = selection.isValid ? selection.start : old.length;
      while (start < limit &&
          start < updated.length &&
          old[start] == updated[start]) {
        start++;
      }
      var a = old.length, b = updated.length;
      while (a > start && b > start && old[a - 1] == updated[b - 1]) {
        a--;
        b--;
      }
      marks.replaceRange(start, a, List.filled(b - start, mask));
    } else if (next.selection != selection && selection.isValid) {
      typing = null;
    }
    super.value = next;
  }

  void bullets() {
    final pos = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final from = pos.start == 0 ? 0 : text.lastIndexOf('\n', pos.start - 1) + 1;
    final starts = [
      from,
      for (var i = from; i < pos.end - 1; i++)
        if (text[i] == '\n') i + 1,
    ];
    final remove = starts.every((i) => text.startsWith('• ', i));
    var updated = text;
    final saved = List<int>.of(marks, growable: true);
    for (final i in starts.reversed) {
      updated = updated.replaceRange(
        i,
        i + (remove ? 2 : 0),
        remove ? '' : '• ',
      );
      saved.replaceRange(i, i + (remove ? 2 : 0), remove ? [] : [0, 0]);
    }
    final offset = (pos.end + starts.length * (remove ? -2 : 2)).clamp(
      from,
      updated.length,
    );
    marks
      ..clear()
      ..addAll(saved);
    super.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  Iterable<List<int>> get runs sync* {
    for (int i = 0; i < marks.length;) {
      final start = i, bits = marks[i++];
      while (i < marks.length && marks[i] == bits) {
        i++;
      }
      yield [start, i, bits];
    }
  }

  String encode() => jsonEncode(runs.where((r) => r[2] != 0).toList());
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return formatted(style);
  }

  TextSpan formatted(TextStyle? style) {
    return TextSpan(
      style: style,
      children: [
        for (final r in runs)
          TextSpan(
            text: text.substring(r[0], r[1]),
            style: TextStyle(
              fontWeight: r[2] & 1 != 0 ? FontWeight.bold : null,
              fontStyle: r[2] & 2 != 0 ? FontStyle.italic : null,
              decoration: r[2] & 4 != 0 ? TextDecoration.underline : null,
            ),
          ),
      ],
    );
  }
}

List<Map> subtasks(Map? item) => [
  for (final row in jsonDecode(item?['steps'] ?? '[]')) Map.of(row),
];
Widget taskLabel(Map item) {
  final steps = subtasks(item);
  final title = item['title'] as String;
  final done = item['done'] == true;
  final preview = TaskText(title, item['styles']);
  final span = preview.formatted(
    TextStyle(decoration: done ? TextDecoration.lineThrough : null),
  );
  preview.dispose();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (item['styles'] == null || item['styles'] == '[]')
        Text(
          title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: span.style,
        )
      else
        Text.rich(span, maxLines: 3, overflow: TextOverflow.ellipsis),
      if (steps.isNotEmpty)
        Text(
          '${steps.where((s) => s['done']).length} of ${steps.length} subtasks done',
          style: const TextStyle(fontSize: 12, color: Color(0xff526961)),
        ),
    ],
  );
}

class TaskEditor extends StatefulWidget {
  const TaskEditor({super.key, required this.initial, this.item, this.voice});
  final String initial;
  final Map? item;
  final Widget Function(TaskText)? voice;
  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  late final draft = TaskText(widget.initial, widget.item?['styles']);
  late final steps = subtasks(widget.item);
  final focus = FocusNode();
  bool invalid = false;
  @override
  void dispose() {
    draft.dispose();
    focus.dispose();
    super.dispose();
  }

  void save() {
    if (draft.text.trim().isEmpty) {
      setState(() => invalid = true);
      focus.requestFocus();
      return;
    }
    Navigator.pop(context, {
      'title': draft.text,
      'styles': draft.encode(),
      'steps': jsonEncode(
        steps.where((s) => s['text'].trim().isNotEmpty).toList(),
      ),
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.item == null ? 'Add a task' : 'Edit task',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  FormattedEntry(
                    draft: draft,
                    focus: focus,
                    steps: steps,
                    invalid: invalid,
                    autofocus: widget.voice == null,
                    onChange: () {
                      if (invalid) setState(() => invalid = false);
                    },
                    voice: widget.voice,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                FilledButton(onPressed: save, child: const Text('Save task')),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class FormattedEntry extends StatefulWidget {
  const FormattedEntry({
    super.key,
    required this.draft,
    this.focus,
    required this.steps,
    required this.autofocus,
    this.invalid = false,
    this.onChange,
    this.voice,
    this.reminder = false,
  });
  final TaskText draft;
  final FocusNode? focus;
  final List<Map> steps;
  final bool invalid, autofocus, reminder;
  final VoidCallback? onChange;
  final Widget Function(TaskText)? voice;
  @override
  State<FormattedEntry> createState() => _EntryState();
}

class _EntryState extends State<FormattedEntry> {
  TaskText get draft => widget.draft;
  List<Map> get steps => widget.steps;
  late final focus = widget.focus ?? FocusNode();
  bool get invalid => widget.invalid;
  @override
  void dispose() {
    if (widget.focus == null) focus.dispose();
    super.dispose();
  }

  Widget tool(String name, IconData icon, int bit) => IconButton(
    tooltip: name,
    isSelected: draft.enabled(bit),
    style: IconButton.styleFrom(
      backgroundColor: draft.enabled(bit) ? const Color(0xffdafa95) : null,
    ),
    icon: Icon(icon),
    onPressed: () {
      draft.toggle(bit);
      focus.requestFocus();
    },
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: invalid ? Colors.red : const Color(0xff81a398),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListenableBuilder(
              listenable: draft,
              builder: (context, _) => Wrap(
                children: [
                  tool('Bold', Icons.format_bold, 1),
                  tool('Italic', Icons.format_italic, 2),
                  tool('Underline', Icons.format_underlined, 4),
                  IconButton(
                    tooltip: 'Bullet list',
                    icon: const Icon(Icons.format_list_bulleted),
                    onPressed: () {
                      draft.bullets();
                      focus.requestFocus();
                    },
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            TextField(
              controller: draft,
              focusNode: focus,
              autofocus: widget.autofocus,
              minLines: widget.reminder ? 2 : 4,
              maxLines: 9,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                widget.onChange?.call();
              },
              decoration: InputDecoration(
                hintText: widget.reminder
                    ? 'What should I remind you about?'
                    : 'What needs doing?',
                contentPadding: const EdgeInsets.all(14),
                border: InputBorder.none,
              ),
            ),
          ],
        ),
      ),
      if (invalid)
        const Text('Please enter a task.', style: TextStyle(color: Colors.red)),
      if (widget.voice != null) widget.voice!(draft),
      for (final s in steps)
        Row(
          key: ObjectKey(s),
          children: [
            Checkbox(
              value: s['done'],
              onChanged: (v) => setState(() => s['done'] = v),
            ),
            Expanded(
              child: TextFormField(
                initialValue: s['text'],
                autofocus: s['text'] == '',
                maxLines: null,
                decoration: const InputDecoration(
                  hintText: 'Subtask',
                  border: InputBorder.none,
                ),
                onChanged: (v) => s['text'] = v,
                style: TextStyle(
                  decoration: s['done'] ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Remove subtask',
              onPressed: () => setState(() => steps.remove(s)),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () =>
              setState(() => steps.add({'text': '', 'done': false})),
          icon: const Icon(Icons.add_task),
          label: const Text('Add subtask'),
        ),
      ),
    ],
  );
}
