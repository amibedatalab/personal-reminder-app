import 'package:material_ui/material_ui.dart';
import 'package:roomi/core/platform.dart';
import 'package:roomi/features/home/home.dart';

import 'auth_api.dart';
import 'login.dart';

class SessionGate extends StatefulWidget {
  const SessionGate({super.key, this.accounts});
  final Accounts? accounts;
  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  late final Accounts accounts = widget.accounts ?? AuthApi();
  bool? signed;
  String? message;
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      await change(await accounts.restore());
    } catch (_) {
      if (mounted) {
        setState(() {
          signed = false;
          message = 'Could not restore this session. Please sign in again.';
        });
      }
    }
  }

  Future<void> change(String? id) async {
    await bridge.invokeMethod('setSession', id);
    if (mounted) {
      setState(() {
        signed = id != null;
        message = null;
      });
    }
  }

  Future<void> logout() async {
    setState(() => signed = null);
    try {
      await bridge.invokeMethod("setSession", null);
      final revoked = await accounts.logout();
      if (mounted) {
        setState(() {
          signed = false;
          message = revoked ? null : 'Signed out locally. The server could not be reached to revoke the session.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          signed = false;
          message = 'Sign-out could not be completed. Check device storage.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (signed == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (signed!) return Roomi(logout: logout);
    return Login(accounts: accounts, onLogin: change, message: message);
  }
}
