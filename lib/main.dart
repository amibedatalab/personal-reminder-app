import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'features/auth/session_gate.dart';

void main() => runApp(
  MaterialApp(
    title: 'Roomi',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: green)),
    home: const SessionGate(),
  ),
);
