import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/auth/auth_gate.dart';
import 'package:steplore/main.dart' as app;

void main() {
  testWidgets('unconfigured app starts with setup information', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    expect(find.textContaining('needs Supabase configuration'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets(
    'phone sign-in, four tabs and sign-out follow session changes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final users = StreamController<String?>();
      addTearDown(users.close);
      final credentials = <String>[];
      await tester.pumpWidget(
        app.StepLoreApp(
          home: AuthGate(
            initialUserId: null,
            userChanges: users.stream,
            signIn: (email, password) async {
              credentials.addAll([email, password]);
              users.add('test-user');
            },
            signUp: (_, _) async => true,
            signOut: () async => users.add(null),
          ),
        ),
      );
      expect(find.byType(NavigationBar), findsNothing);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pump();
      expect(find.text('Enter your email and password.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).first,
        ' user@example.org ',
      );
      await tester.enterText(find.byType(TextField).last, 'test password');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(credentials, ['user@example.org', 'test password']);
      expect(find.text('Explore on foot'), findsOneWidget);
      for (final label in ['Badges', 'Friends', 'Explore', 'Profile']) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
        );
        await tester.pumpAndSettle();
        if (label == 'Explore') {
          expect(find.text('Explore on foot'), findsOneWidget);
        } else {
          expect(find.widgetWithText(AppBar, label), findsOneWidget);
        }
      }
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.linux}),
  );

  testWidgets(
    'restored session opens Explore and loss of session closes the shell',
    (tester) async {
      final users = StreamController<String?>();
      addTearDown(users.close);
      await tester.pumpWidget(
        app.StepLoreApp(
          home: AuthGate(
            initialUserId: 'restored-user',
            userChanges: users.stream,
            signIn: (_, _) async {},
            signUp: (_, _) async => true,
            signOut: () async {},
          ),
        ),
      );
      expect(find.text('Explore on foot'), findsOneWidget);
      users.addError(StateError('expired token'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
    },
    variant: TargetPlatformVariant({TargetPlatform.linux}),
  );
}
