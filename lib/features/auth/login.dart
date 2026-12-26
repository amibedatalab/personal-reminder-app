import 'package:material_ui/material_ui.dart';
import 'package:roomi/core/theme.dart';

import 'auth_api.dart';

class Login extends StatefulWidget {
  const Login({
    super.key,
    required this.accounts,
    required this.onLogin,
    this.message,
  });
  final Accounts accounts;
  final Future<void> Function(String) onLogin;
  final String? message;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController();
  bool signup = false, busy = false, hidden = true;
  String? error;
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final address = email.text.trim();
    if (signup && (name.text.trim().isEmpty || name.text.trim().length > 120)) {
      setState(() => error = 'Enter your full name (up to 120 characters).');
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      setState(() => error = 'Enter a valid email address.');
      return;
    }
    if (password.text.runes.length < 12 || password.text.runes.length > 256) {
      setState(() => error = 'Use a password of 12 to 256 characters.');
      return;
    }
    setState(() {
      error = null;
      busy = true;
    });
    try {
      final id = await widget.accounts.authenticate(
        address,
        password.text,
        fullName: signup ? name.text.trim() : null,
      );
      if (mounted) await widget.onLogin(id);
    } on AuthFailure catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not save your session. Please log in again.';
    } finally {
      if (mounted) setState(() => busy = false);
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
                const SizedBox(height: 32),
                Text(
                  signup ? 'Create your account' : 'Welcome back',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: green,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Your reminders and to-dos stay on this device.'),
                const SizedBox(height: 24),
                if (signup) ...[
                  TextField(
                    controller: name,
                    enabled: !busy,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  key: const ValueKey('email'),
                  controller: email,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('password'),
                  controller: password,
                  enabled: !busy,
                  obscureText: hidden,
                  autocorrect: false,
                  enableSuggestions: false,
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: signup ? 'At least 12 characters' : null,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: hidden ? 'Show password' : 'Hide password',
                      onPressed: () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                if ((error ?? widget.message) != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      (error ?? widget.message)!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    backgroundColor: green,
                  ),
                  child: Text(
                    busy
                        ? 'Please wait…'
                        : signup
                        ? 'Sign up'
                        : 'Log in',
                  ),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          signup = !signup;
                          password.clear();
                          error = null;
                          hidden = true;
                        }),
                  child: Text(
                    signup ? 'Already registered? Log in' : 'Create an account',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
