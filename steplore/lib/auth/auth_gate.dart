import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../shell.dart';
import 'login_screen.dart';

/// Only the user ID controls navigation. Database authorization belongs to RLS.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.initialUserId,
    required this.userChanges,
    required this.signIn,
    required this.signOut,
    this.client,
  });

  factory AuthGate.supabase(SupabaseClient client) {
    final auth = client.auth;
    String? userId(Session? session) =>
        session == null || session.isExpired ? null : session.user.id;
    return AuthGate(
      client: client,
      initialUserId: userId(auth.currentSession),
      userChanges: auth.onAuthStateChange.map((event) => userId(event.session)),
      signIn: (email, password) async {
        await auth.signInWithPassword(email: email, password: password);
      },
      signOut: () => auth.signOut(scope: SignOutScope.local),
    );
  }

  final String? initialUserId;
  final Stream<String?> userChanges;
  final Future<void> Function(String, String) signIn;
  final Future<void> Function() signOut;
  final SupabaseClient? client;

  @override
  Widget build(BuildContext context) => StreamBuilder<String?>(
    stream: userChanges,
    initialData: initialUserId,
    builder: (context, state) {
      final userId = state.data;
      if (userId == null || state.hasError) {
        return LoginScreen(signIn: signIn);
      }
      return GameShell(
        key: ValueKey(userId),
        userId: userId,
        signOut: signOut,
        client: client,
      );
    },
  );
}
