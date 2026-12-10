import 'package:supabase_flutter/supabase_flutter.dart';

import 'distance.dart';

class ExplorationApi {
  ExplorationApi(this._client, this._owner);
  final SupabaseClient _client;
  final String _owner;

  String get _token {
    final session = _client.auth.currentSession;
    if (session == null || session.user.id != _owner) {
      throw StateError('Sign in to synchronize exploration.');
    }
    return session.accessToken;
  }

  Future<({int resolution, String center})?> region() async {
    _token;
    final row = await _client
        .from('exploration_regions')
        .select('resolution,center_cell')
        .eq('user_id', _owner)
        .maybeSingle();
    return row == null
        ? null
        : (
            resolution: row['resolution'] as int,
            center: row['center_cell'] as String,
          );
  }

  Future<Map<String, dynamic>> totals() async {
    _token;
    final result = await _client.rpc('exploration_totals');
    _token;
    return (result as Map).cast<String, dynamic>();
  }

  Future<Map<String, String>> cells(Set<String> ids) async {
    _token;
    final result = <String, String>{};
    final list = ids.toList();
    for (var i = 0; i < list.length; i += 100) {
      final rows = await _client
          .from('explored_cells')
          .select('h3_cell,source')
          .eq('user_id', _owner)
          .inFilter('h3_cell', list.skip(i).take(100).toList());
      for (final row in rows) {
        result[row['h3_cell'] as String] = row['source'] as String;
      }
    }
    return result;
  }

  Future<void> initialize(GpsFix fix) async {
    await _invoke({'action': 'initialize', 'fix': fix.toJson()});
  }

  Future<Map<String, dynamic>> submit(String id, List<List<GpsFix>> samples) =>
      _invoke({
        'action': 'submit',
        'id': id,
        'segments': [
          for (final segment in samples)
            [for (final fix in segment) fix.toJson()],
        ],
      });

  Future<Map<String, dynamic>> _invoke(Map<String, Object> body) async {
    final response = await _client.functions
        .invoke(
          'exploration',
          headers: {'Authorization': 'Bearer $_token'},
          body: body,
        )
        .timeout(const Duration(seconds: 20));
    return (response.data as Map).cast<String, dynamic>();
  }
}
