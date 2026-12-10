import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SessionStore {
  SessionStore(String userId, {String kind = 'walk'})
    : _key = 'steplore.$kind.v1.$userId';

  final String _key;
  late final _preferences = SharedPreferencesAsync();
  static final _sealed = <String>{};
  static final _pending = <String, Set<Future<void>>>{};

  Future<Map<String, dynamic>?> read() async {
    final value = await _preferences.getString(_key);
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> write(Map<String, Object>? snapshot) async {
    if (_sealed.contains(_key)) return;
    final write = snapshot == null
        ? _preferences.remove(_key)
        : _preferences.setString(_key, jsonEncode(snapshot));
    final pending = _pending.putIfAbsent(_key, () => {});
    pending.add(write);
    try {
      await write;
    } finally {
      pending.remove(write);
      if (pending.isEmpty) _pending.remove(_key);
    }
  }

  /// Block late writes from a walk or sync after permanent account deletion.
  Future<void> erase() async {
    _sealed.add(_key);
    final pending = _pending[_key];
    try {
      if (pending != null) await Future.wait(pending.toList());
    } finally {
      await _preferences.remove(_key);
    }
  }
}
