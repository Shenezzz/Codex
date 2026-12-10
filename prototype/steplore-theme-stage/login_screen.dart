import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../trail_theme.dart';
import 'trail_illustration.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.signIn, required this.signUp});

  final Future<void> Function(String, String) signIn;

  /// Returns true when the user needs to verify their email.
  final Future<bool> Function(String, String) signUp;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _register = false;
  bool _visible = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _switchMode() {
    setState(() {
      _register = !_register;
      _visible = false;
      _error = _notice = null;
      _password.clear();
      _confirmation.clear();
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    final password = _password.text;
    final registering = _register;
    final String? error;
    if (email.isEmpty || password.isEmpty) {
      error = 'Enter your email and password.';
    } else if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      error = 'Enter a valid email address.';
    } else if (registering && password.length < 8) {
      error = 'Use at least 8 characters for your password.';
    } else if (registering && password != _confirmation.text) {
      error = 'Your passwords do not match.';
    } else {
      error = null;
    }
    if (error != null) {
      setState(() {
        _notice = null;
        _error = error;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      if (registering) {
        final verify = await widget.signUp(email, password);
        if (!mounted) return;
        if (verify) {
          TextInput.finishAutofillContext(shouldSave: false);
          _switchMode();
          setState(
            () => _notice =
                'Check your inbox for a confirmation link. Open it on this phone to confirm your email, then sign in if prompted.',
          );
          return;
        }
      } else {
        await widget.signIn(email, password);
      }
      TextInput.finishAutofillContext();
    } on AuthException catch (failure) {
      if (!mounted) return;
      setState(() {
        _error = switch (failure.code) {
          'email_not_confirmed' =>
            'Confirm your email before signing in. Check your inbox and spam folder.',
          'invalid_credentials' => 'That email and password did not match.',
          'weak_password' => 'Choose a stronger password and try again.',
          'over_email_send_rate_limit' || 'over_request_rate_limit' =>
            'Too many attempts. Wait a moment and try again.',
          'signup_disabled' => 'New accounts are currently disabled.',
          _ => _fallbackError(registering),
        };
      });
    } catch (_) {
      if (mounted) setState(() => _error = _fallbackError(registering));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fallbackError(bool registering) => registering
      ? 'Could not create an account. Check your details and connection.'
      : 'Sign-in failed. Check your details and connection.';

  InputDecoration _field(
    String label,
    IconData icon, {
    Widget? action,
    String? hint,
  }) => InputDecoration(
    labelText: label,
    helperText: hint,
    prefixIcon: Icon(icon),
    suffixIcon: action,
    filled: true,
    fillColor: const Color(0xfffaf8ef),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: trailPaper,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.explore, color: trailInk, size: 26),
                      SizedBox(width: 7),
                      Text(
                        'StepLore',
                        style: TextStyle(
                          color: trailInk,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -.9,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const TrailIllustration(),
                  const SizedBox(height: 14),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: trailIvory,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: trailInk, width: 2),
                      boxShadow: const [
                        BoxShadow(color: trailInk, offset: Offset(0, 4)),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: AutofillGroup(
                        key: ValueKey(_register),
                        onDisposeAction: AutofillContextAction.cancel,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _register
                                  ? 'Start your adventure'
                                  : 'Welcome back!',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: trailInk,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -.6,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_notice case final notice?)
                              _AuthMessage(message: notice),
                            TextField(
                              key: const Key('auth-email'),
                              controller: _email,
                              enabled: !_busy,
                              decoration: _field('Email', Icons.mail_outline),
                              autofillHints: const [AutofillHints.email],
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: const Key('auth-password'),
                              controller: _password,
                              enabled: !_busy,
                              decoration: _field(
                                'Password',
                                Icons.lock_outline,
                                hint: _register
                                    ? 'At least 8 characters'
                                    : null,
                                action: IconButton(
                                  tooltip: _visible
                                      ? 'Hide password'
                                      : 'Show password',
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _visible = !_visible,
                                        ),
                                  icon: Icon(
                                    _visible
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                              obscureText: !_visible,
                              autofillHints: [
                                _register
                                    ? AutofillHints.newPassword
                                    : AutofillHints.password,
                              ],
                              textInputAction: _register
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              onSubmitted: (_) {
                                if (!_register) _submit();
                              },
                            ),
                            if (_register) ...[
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('auth-confirmation'),
                                controller: _confirmation,
                                enabled: !_busy,
                                decoration: _field(
                                  'Confirm password',
                                  Icons.lock_outline,
                                ),
                                obscureText: !_visible,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                onSubmitted: (_) => _submit(),
                              ),
                            ],
                            if (_error case final message?)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: _AuthMessage(
                                  message: message,
                                  isError: true,
                                ),
                              ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _busy ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: trailInk,
                                foregroundColor: const Color(0xfff8f5e5),
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Text(
                                _busy
                                    ? (_register
                                          ? 'Creating account…'
                                          : 'Signing in…')
                                    : (_register
                                          ? 'Create account'
                                          : 'Sign in'),
                              ),
                            ),
                            TextButton(
                              onPressed: _busy ? null : _switchMode,
                              child: Text(
                                _register
                                    ? 'Already have an account? Sign in'
                                    : 'New to StepLore? Sign up',
                              ),
                            ),
                          ],
                        ),
                      ),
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
}

class _AuthMessage extends StatelessWidget {
  const _AuthMessage({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isError ? const Color(0xffffe8de) : const Color(0xffe5edcf),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            message,
            style: TextStyle(
              color: isError ? const Color(0xff7b2920) : trailInk,
            ),
          ),
        ),
      ),
    ),
  );
}
