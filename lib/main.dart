import 'package:material_ui/material_ui.dart';

import 'home.dart';

void main() => runApp(
  MaterialApp(
    title: 'Roomi',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: green)),
    home: const SessionGate(),
  ),
);

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});
  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  bool? signed;
  @override
  void initState() {
    super.initState();
    bridge
        .invokeMethod<bool>('session')
        .then((v) {
          if (mounted) setState(() => signed = v ?? false);
        })
        .catchError((Object e) {
          if (mounted) setState(() => signed = false);
        });
  }

  Future<void> change(bool next) async {
    try {
      await bridge.invokeMethod('setSession', next);
      if (mounted) setState(() => signed = next);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update this device. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (signed == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (signed!) return Roomi(logout: () => change(false));
    return Login(onLogin: () => change(true));
  }
}

class Login extends StatefulWidget {
  const Login({super.key, required this.onLogin});
  final VoidCallback onLogin;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  String user = '', password = '';
  bool hidden = true, invalid = false;
  void submit() {
    if (user.trim().toLowerCase() == 'demo' && password == 'roomi123') {
      widget.onLogin();
    } else {
      setState(() => invalid = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff5f8f3),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: green, size: 36),
                    Text(
                      ' Roomi',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: green,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 36),
                const Text(
                  'Welcome back',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: green,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Log in once to stay signed in on this device.'),
                const SizedBox(height: 24),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    border: OutlineInputBorder(),
                  ),
                  textInputAction: TextInputAction.next,
                  onChanged: (v) => user = v,
                ),
                const SizedBox(height: 16),
                TextField(
                  obscureText: hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (v) => password = v,
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    border: const OutlineInputBorder(),
                    errorText: invalid
                        ? 'Please check your demo credentials.'
                        : null,
                    suffixIcon: IconButton(
                      tooltip: hidden ? 'Show password' : 'Hide password',
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => hidden = !hidden),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    backgroundColor: green,
                  ),
                  child: const Text('Log in'),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Local demo account • No cloud sync',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
