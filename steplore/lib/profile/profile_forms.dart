import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../explore/session_store.dart';
import 'profile_data.dart';
import 'profile_widgets.dart';

Future<bool> _discardChanges(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    ) ??
    false;

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({
    super.key,
    required this.api,
    required this.data,
    required this.showTitles,
  });
  final ProfileApi api;
  final ProfileData data;
  final bool showTitles;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.data.identity['display_name'] as String,
  );
  late final _username = TextEditingController(
    text: widget.data.identity['username'] as String,
  );
  late final _bio = TextEditingController(
    text: widget.data.identity['biography'] as String,
  );
  late String _avatar = widget.data.identity['avatar'] as String;
  late String _title = widget.data.identity['equipped_title'] as String;
  late final _originalBadges = widget.data.featured
      .map((badge) => badge['code'] as String)
      .toList();
  late final _chosen = _originalBadges.toSet();
  late Future<List<Json>> _badges = widget.api.earnedBadges();
  Timer? _debounce;
  String? _availability;
  String? _error;
  bool _saving = false;

  bool get _dirty {
    final identity = widget.data.identity;
    return _name.text != identity['display_name'] ||
        _username.text != identity['username'] ||
        _bio.text != identity['biography'] ||
        _avatar != identity['avatar'] ||
        _title != identity['equipped_title'] ||
        _chosen.join(',') != _originalBadges.join(',');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _checkUsername(String value) {
    _debounce?.cancel();
    setState(() => _availability = null);
    if (!validUsername(value) || value == widget.data.identity['username']) {
      return;
    }
    setState(() => _availability = 'Checking availability…');
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      String feedback;
      try {
        feedback = await widget.api.usernameAvailable(value)
            ? 'Username available'
            : 'Username already taken';
      } catch (_) {
        feedback = 'Could not check availability';
      }
      if (mounted && _username.text == value && !_saving) {
        setState(() => _availability = feedback);
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final invalid =
        _nameError(_name.text) ??
        _usernameError(_username.text) ??
        _bioError(_bio.text);
    if (invalid != null) {
      _form.currentState!.validate();
      setState(() => _error = invalid);
      return;
    }
    _debounce?.cancel();
    setState(() {
      _saving = true;
      _error = null;
      _availability = null;
    });
    try {
      await widget.api.updateIdentity({
        'name': _name.text.trim(),
        'handle': _username.text,
        'bio': _bio.text.trim(),
        'avatar_choice': _avatar,
        'title_choice': _title,
        'featured': _chosen.toList(),
      });
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      if (mounted) {
        setState(
          () => _error = switch (error.code) {
            '23505' => 'That username was just taken. Choose another.',
            '22023' => error.message,
            _ => 'Could not save your profile. Try again.',
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save your profile. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _nameError(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty ||
        name.runes.length > 80 ||
        RegExp(r'[\u0000-\u001F\u007F-\u009F]').hasMatch(name)) {
      return 'Enter a display name of up to 80 characters on one line.';
    }
    return null;
  }

  String? _usernameError(String? value) => validUsername(value ?? '')
      ? null
      : 'Use 3–32 lowercase letters, numbers or underscores.';

  String? _bioError(String? value) => (value ?? '').trim().runes.length > 200
      ? 'Use up to 200 characters for your biography.'
      : null;

  Future<void> _leave() async {
    if (_saving) return;
    if (!_dirty || await _discardChanges(context)) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !_dirty && !_saving,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _leave();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile'),
        leading: BackButton(onPressed: _leave),
      ),
      body: Form(
        key: _form,
        child: ProfileList(
          children: [
            if (!widget.showTitles) ..._identityFields(),
            ProfileHeading(
              widget.showTitles ? 'Explorer titles' : 'Equip an explorer title',
            ),
            for (final title in widget.data.titles)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  title['unlocked'] == true
                      ? title['code'] == _title
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked
                      : Icons.lock_outline,
                ),
                title: Text(title['label'] as String),
                subtitle: Text(
                  '${title['required_cells']} confirmed cells · ${title['unlocked'] == true ? 'Unlocked' : 'Locked'}',
                ),
                selected: title['code'] == _title,
                enabled: !_saving && title['unlocked'] == true,
                onTap: () => setState(() => _title = title['code'] as String),
              ),
            if (widget.showTitles) ..._identityFields(),
            const ProfileHeading('Featured achievements'),
            Text('${_chosen.length} of 3 selected'),
            FutureBuilder<List<Json>>(
              future: _badges,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Could not load earned achievements.'),
                    trailing: TextButton(
                      onPressed: () {
                        final loading = widget.api.earnedBadges();
                        setState(() {
                          _badges = loading;
                        });
                      },
                      child: const Text('Retry'),
                    ),
                  );
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                if (snapshot.requireData.isEmpty) {
                  return const Text('Earned achievements will appear here.');
                }
                return Wrap(
                  spacing: 8,
                  children: [
                    for (final badge in snapshot.requireData)
                      FilterChip(
                        label: Text(badge['title'] as String),
                        selected: _chosen.contains(badge['code']),
                        onSelected:
                            _saving ||
                                (_chosen.length >= 3 &&
                                    !_chosen.contains(badge['code']))
                            ? null
                            : (selected) => setState(() {
                                final code = badge['code'] as String;
                                if (selected) {
                                  _chosen.add(code);
                                } else {
                                  _chosen.remove(code);
                                }
                              }),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            if (_error case final error?) _FormError(error),
            if (_saving)
              const LinearProgressIndicator(semanticsLabel: 'Saving profile'),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: _dirty && !_saving ? _save : null,
                  child: const Text('Save profile'),
                ),
                TextButton(
                  onPressed: _saving ? null : _leave,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _identityFields() => [
    const ProfileHeading('Avatar'),
    Wrap(
      spacing: 8,
      children: [
        for (final entry in avatars.entries)
          ChoiceChip(
            avatar: Icon(entry.value.$1, size: 19),
            label: Text(entry.value.$2),
            selected: _avatar == entry.key,
            onSelected: _saving
                ? null
                : (_) => setState(() => _avatar = entry.key),
          ),
      ],
    ),
    const SizedBox(height: 16),
    TextFormField(
      controller: _name,
      enabled: !_saving,
      maxLength: 80,
      decoration: const InputDecoration(
        labelText: 'Display name',
        border: OutlineInputBorder(),
      ),
      textCapitalization: TextCapitalization.words,
      onChanged: (_) => setState(() {}),
      validator: _nameError,
    ),
    TextFormField(
      controller: _username,
      enabled: !_saving,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      maxLength: 32,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: 'Username',
        prefixText: '@',
        helperText: _availability,
        border: const OutlineInputBorder(),
      ),
      onChanged: _checkUsername,
      validator: _usernameError,
    ),
    TextFormField(
      controller: _bio,
      enabled: !_saving,
      maxLength: 200,
      maxLines: 3,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Short biography',
        border: OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {}),
      validator: _bioError,
    ),
  ];
}

class ProfileSettings extends StatefulWidget {
  const ProfileSettings({
    super.key,
    required this.api,
    required this.data,
    required this.userId,
    required this.signOut,
    required this.onAppearanceChanged,
  });
  final ProfileApi api;
  final ProfileData data;
  final String userId;
  final Future<void> Function() signOut;
  final ValueChanged<Json> onAppearanceChanged;

  @override
  State<ProfileSettings> createState() => _ProfileSettingsState();
}

class _ProfileSettingsState extends State<ProfileSettings> {
  late Json _saved = {
    'appearance': widget.data.identity['theme'],
    'motion': widget.data.identity['reduced_motion'],
    'units': widget.data.identity['distance_units'],
    'privacy': widget.data.identity['visibility'],
    'stats_visible': widget.data.identity['share_statistics'],
    'badges_visible': widget.data.identity['share_achievements'],
    'history_visible': widget.data.identity['share_history'],
  };
  late final _draft = Json.of(_saved);
  bool _changed = false;
  bool _busy = false;
  String? _error;

  bool get _dirty =>
      _draft.entries.any((entry) => entry.value != _saved[entry.key]);

  Future<bool> _run(Future<void> Function() action, String errorMessage) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } catch (_) {
      if (mounted) setState(() => _error = errorMessage);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _feedback(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save() async {
    if (!await _run(
          () => widget.api.updatePreferences(_draft),
          'Could not save settings. Try again.',
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      _saved = Json.of(_draft);
      _changed = true;
    });
    widget.onAppearanceChanged({
      'theme': _draft['appearance'],
      'reduced_motion': _draft['motion'],
    });
    _feedback('Settings saved.');
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (!_dirty || await _discardChanges(context)) {
      if (mounted) Navigator.pop(context, _changed);
    }
  }

  Future<void> _signOut() async {
    if (_dirty && !await _discardChanges(context)) return;
    if (mounted) await widget.signOut();
  }

  Future<void> _manageAccount(_AccountAction action) async {
    final settings = widget;
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (context) => _AccountDialog(
        api: widget.api,
        action: action,
        onDeleted: () async {
          try {
            if (mounted &&
                settings.api.auth.currentUser?.id == settings.userId) {
              await settings.signOut();
            }
          } finally {
            await Future.wait([
              SessionStore(settings.userId).erase(),
              SessionStore(settings.userId, kind: 'exploration').erase(),
            ]);
          }
        },
      ),
    );
  }

  Future<void> _export() async {
    Json? data;
    if (!await _run(() async {
          data = await widget.api.export();
        }, 'Could not export personal data. Try again.') ||
        !mounted) {
      return;
    }
    final json = const JsonEncoder.withIndent('  ').convert(data);
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Personal data export'),
        content: SizedBox(
          width: 540,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This JSON includes private exploration data. Store it securely.',
                ),
                const SizedBox(height: 12),
                SelectableText(
                  json,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (mounted) _feedback('JSON copied.');
            },
            child: const Text('Copy JSON'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !_dirty && !_busy && !_changed,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _leave();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        leading: BackButton(onPressed: _leave),
      ),
      body: ProfileList(
        children: [
          const ProfileHeading('Appearance'),
          _select('Theme', 'appearance', {
            'system': 'System',
            'light': 'Light',
            'dark': 'Dark',
          }),
          _toggle('Reduce motion', 'motion'),
          const ProfileHeading('Preferences'),
          _select('Distance units', 'units', {
            'km': 'Kilometres',
            'mi': 'Miles',
          }),
          const ProfileHeading('Privacy'),
          _select('Profile visibility', 'privacy', {
            'private': 'Private',
            'friends': 'Friends only',
          }),
          if (_draft['privacy'] == 'friends') ...[
            _toggle('Share activity statistics', 'stats_visible'),
            _toggle('Share achievements', 'badges_visible'),
            _toggle('Share recent activity history', 'history_visible'),
          ],
          if (_error case final error?) _FormError(error),
          if (_busy) const LinearProgressIndicator(semanticsLabel: 'Working'),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _dirty && !_busy ? _save : null,
              child: const Text('Save settings'),
            ),
          ),
          const ProfileHeading('Account management'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !_busy,
            leading: const Icon(Icons.email_outlined),
            title: const Text('Edit account email'),
            subtitle: Text(
              widget.api.auth.currentUser?.email ?? 'Email unavailable',
            ),
            onTap: () => _manageAccount(_AccountAction.email),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !_busy,
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change password'),
            onTap: () => _manageAccount(_AccountAction.password),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !_busy,
            leading: const Icon(Icons.download_outlined),
            title: const Text('Export personal data'),
            onTap: _export,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !_busy,
            leading: const Icon(Icons.logout),
            title: const Text('Sign out'),
            onTap: _signOut,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !_busy,
            textColor: Theme.of(context).colorScheme.error,
            iconColor: Theme.of(context).colorScheme.error,
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete account'),
            onTap: () => _manageAccount(_AccountAction.delete),
          ),
        ],
      ),
    ),
  );

  Widget _toggle(String label, String key) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: _draft[key] as bool,
    onChanged: _busy ? null : (value) => setState(() => _draft[key] = value),
  );

  Widget _select(String label, String key, Map<String, String> values) =>
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: DropdownButtonFormField<String>(
          initialValue: _draft[key] as String,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final value in values.entries)
              DropdownMenuItem(value: value.key, child: Text(value.value)),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _draft[key] = value),
        ),
      );
}

enum _AccountAction {
  email('Edit account email', 'Request email change'),
  password('Change password', 'Change password'),
  delete('Delete account', 'Delete account');

  const _AccountAction(this.title, this.confirm);
  final String title;
  final String confirm;
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({
    required this.api,
    required this.action,
    required this.onDeleted,
  });
  final ProfileApi api;
  final _AccountAction action;
  final Future<void> Function() onDeleted;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final _password = TextEditingController();
  final _value = TextEditingController();
  final _repeat = TextEditingController();
  final _nonce = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _working = false;
  bool _codeSent = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _value.dispose();
    _repeat.dispose();
    _nonce.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_working || !_form.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      switch (widget.action) {
        case _AccountAction.email:
          await widget.api.auth.updateUser(
            UserAttributes(email: _value.text.trim()),
          );
          if (!mounted) return;
          Navigator.pop(context);
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Check your email for the confirmation link.'),
            ),
          );
        case _AccountAction.password:
          await widget.api.auth.updateUser(
            UserAttributes(
              currentPassword: _password.text,
              password: _value.text,
              nonce: _nonce.text.isEmpty ? null : _nonce.text.trim(),
            ),
          );
          if (!mounted) return;
          Navigator.pop(context);
          messenger.showSnackBar(
            const SnackBar(content: Text('Password changed.')),
          );
        case _AccountAction.delete:
          final cleanup = widget.onDeleted;
          await widget.api.deleteAccount(_password.text, _value.text);
          if (mounted) Navigator.pop(context);
          try {
            await cleanup();
            if (messenger.mounted) {
              messenger.showSnackBar(
                const SnackBar(content: Text('Account deleted.')),
              );
            }
          } catch (_) {
            if (messenger.mounted) {
              messenger.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Account deleted. Could not clear all local walk data.',
                  ),
                ),
              );
            }
          }
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FunctionException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.status == 403
              ? 'Could not verify your password or sign-in.'
              : 'Could not delete the account. Try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not finish this account request. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _sendCode() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.api.auth.reauthenticate();
      if (mounted) setState(() => _codeSent = true);
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send a verification code.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    return PopScope<void>(
      canPop: !_working,
      child: AlertDialog(
        title: Text(action.title),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (action == _AccountAction.delete)
                  const Text(
                    'This permanently removes your account, expeditions and exploration progress. Type DELETE and enter your current password.',
                  ),
                if (action != _AccountAction.email)
                  _field(
                    _password,
                    'Current password',
                    secret: true,
                    validate: (value) =>
                        value.isEmpty ? 'Enter your current password.' : null,
                  ),
                if (action == _AccountAction.email)
                  _field(
                    _value,
                    'New email address',
                    type: TextInputType.emailAddress,
                    validate: (value) =>
                        RegExp(
                          r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                        ).hasMatch(value.trim())
                        ? null
                        : 'Enter a valid email address.',
                  ),
                if (action == _AccountAction.password) ...[
                  _field(
                    _value,
                    'New password',
                    secret: true,
                    validate: (value) =>
                        value.length < 8 ? 'Use at least 8 characters.' : null,
                  ),
                  _field(
                    _repeat,
                    'Confirm new password',
                    secret: true,
                    validate: (value) => value != _value.text
                        ? 'The passwords must match.'
                        : null,
                  ),
                  TextButton(
                    onPressed: _working ? null : _sendCode,
                    child: Text(
                      _codeSent
                          ? 'Resend verification code'
                          : 'Send verification code',
                    ),
                  ),
                  if (_codeSent)
                    _field(
                      _nonce,
                      'Code from your email',
                      type: TextInputType.number,
                      validate: (value) => value.trim().isEmpty
                          ? 'Enter the verification code.'
                          : null,
                    ),
                ],
                if (action == _AccountAction.delete)
                  _field(
                    _value,
                    'Type DELETE',
                    validate: (value) =>
                        value == 'DELETE' ? null : 'Type DELETE to confirm.',
                  ),
                if (_error case final error?) _FormError(error),
                if (_working)
                  const LinearProgressIndicator(semanticsLabel: 'Working'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _working ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: action == _AccountAction.delete
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  )
                : null,
            onPressed: _working ? null : _submit,
            child: Text(action.confirm),
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool secret = false,
    TextInputType? type,
    required String? Function(String) validate,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      controller: controller,
      enabled: !_working,
      obscureText: secret,
      autocorrect: false,
      keyboardType: type,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (value) => validate(value ?? ''),
    ),
  );
}

class _FormError extends StatelessWidget {
  const _FormError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}
