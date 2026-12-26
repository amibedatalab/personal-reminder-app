import 'package:roomi/core/theme.dart';
import 'package:roomi/core/platform.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  Map? report;
  bool busy = false;
  String? error;
  String money(int paise) {
    final digits = (paise ~/ 100).toString();
    var result = '';
    for (var i = 0; i < digits.length; i++) {
      final n = digits.length - i;
      if (i > 0 && n >= 3 && n.isOdd) result += ',';
      result += digits[i];
    }
    return '₹$result.${(paise % 100).toString().padLeft(2, "0")}';
  }

  Future<void> scan() async {
    var input = '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Add bank alerts'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Paste one INR transaction per line. Remove names, codes and account numbers first. Roomi processes only this text on your phone.',
            ),
            const SizedBox(height: 16),
            TextField(
              minLines: 3,
              maxLines: 7,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              onChanged: (value) => input = value,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'HDFC UPI debited INR 250',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (input.trim().isNotEmpty) Navigator.pop(c, true);
            },
            child: const Text('Review'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    setState(() {
      busy = true;
      error = null;
      report = null;
    });
    try {
      final data = await bridge.invokeMapMethod('finance', input);
      if (mounted) setState(() => report = data);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => error = e.message ?? 'Unable to process these alerts.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget line(String name, int amount, {bool light = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: TextStyle(color: light ? Colors.white70 : green),
          ),
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              money(amount),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: light ? Colors.white : green,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final data = report;
    final totals = data?['total'];

    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 36),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Finance',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: green,
                ),
              ),
            ),
            if (data != null)
              TextButton(
                onPressed: () => setState(() => report = null),
                child: const Text('Clear report'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: green,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'SELECTED ALERTS',
                style: const TextStyle(
                  color: Color(0xffdafa95),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (data == null) ...[
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Color(0xffdafa95),
                  size: 46,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Where did my money go?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Estimate money in and out from bank SMS, including UPI and credit cards.',
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
              ] else ...[
                line('Money out', totals[0], light: true),
                line('Money in', totals[1], light: true),
                const Divider(color: Colors.white24),
                const Text(
                  'Included in money out',
                  style: TextStyle(color: Color(0xffdafa95)),
                ),
                line('UPI', totals[2], light: true),
                line('Credit card', totals[3], light: true),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xffdafa95),
                  foregroundColor: green,
                ),
                onPressed: busy ? null : scan,
                icon: const Icon(Icons.content_paste_rounded),
                label: Text(
                  busy
                      ? 'Reading locally…'
                      : data == null
                      ? 'Paste alerts'
                      : 'Replace alerts',
                ),
              ),
            ],
          ),
        ),
        if (error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
        const SizedBox(height: 18),
        if (data != null) ...[
          Text(
            data['count'] == 0
                ? 'No matching transactions found.'
                : 'By account · ${data["count"]} alerts',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          for (final g in data['groups'])
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g['name'],
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    line('Money out', g['values'][0]),
                    line('Money in', g['values'][1]),
                  ],
                ),
              ),
            ),
          if (data['skipped'] > 0)
            Text('${data["skipped"]} ambiguous alerts skipped.'),
          const SizedBox(height: 12),
        ],
        const Text(
          'Private by design',
          style: TextStyle(fontWeight: FontWeight.bold, color: green),
        ),
        const Text(
          'Only pasted alerts are included, regardless of date. Leaving Finance clears the report. Numbers beside account labels are temporary aliases.',
          style: TextStyle(height: 1.45),
        ),
        const SizedBox(height: 14),
        const Text(
          'SMS estimates only. Transfers and card payments may inflate outflows. UPI and credit card categories can overlap. Missing, delayed or duplicate alerts can affect totals. Check your bank statement for exact figures.',
          style: TextStyle(color: Color(0xff526861), height: 1.4),
        ),
      ],
    );
  }
}
