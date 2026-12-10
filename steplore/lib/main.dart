import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_gate.dart';
import 'config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const config = AppConfig.fromEnvironment();
  Widget home;
  if (config.isValid) {
    try {
      final supabase = await Supabase.initialize(
        url: config.url,
        publishableKey: config.publishableKey,
      );
      home = AuthGate.supabase(supabase.client);
    } catch (_) {
      home = const _SetupMessage(
        'Could not start sign-in. Restart StepLore to retry.',
      );
    }
  } else {
    home = const _SetupMessage(
      'Sign-in needs Supabase configuration. See the setup steps in README.md.',
    );
  }
  runApp(StepLoreApp(home: home));
}

class StepLoreApp extends StatelessWidget {
  const StepLoreApp({super.key, required this.home});
  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'StepLore',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xff235847)),
    home: home,
  );
}

class _SetupMessage extends StatelessWidget {
  const _SetupMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('StepLore')),
    body: SafeArea(
      child: Padding(padding: const EdgeInsets.all(24), child: Text(message)),
    ),
  );
}
