import 'package:supabase_flutter/supabase_flutter.dart';

typedef Json = Map<String, dynamic>;

List<Json> rows(Object? value) => (value as List).cast<Json>();

bool validUsername(String value) =>
    RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(value);

DateTime profileUtcDate(String value) =>
    DateTime.parse(value.length == 10 ? '${value}T00:00:00Z' : value).toUtc();

class ProfileData {
  ProfileData(Json data)
    : identity = data['profile'] as Json,
      totals = data['totals'] as Json,
      titles = rows(data['titles']),
      calendar = {
        for (final day in rows(data['calendar'])) day['day'] as String: day,
      },
      today = profileUtcDate(data['today'] as String),
      featured = rows(data['featured']),
      recentBadges = rows(data['recent_badges']),
      recent = rows(data['recent']);

  final Json identity;
  final Json totals;
  final List<Json> titles;
  final Map<String, Json> calendar;
  final DateTime today;
  final List<Json> featured;
  final List<Json> recentBadges;
  final List<Json> recent;

  Json? get nextTitle =>
      titles.where((title) => title['unlocked'] == false).firstOrNull;

  String get equippedLabel =>
      titles.firstWhere(
            (title) => title['code'] == identity['equipped_title'],
          )['label']
          as String;
}

class ProfileApi {
  ProfileApi(this._client, this._owner);

  final SupabaseClient _client;
  final String _owner;

  GoTrueClient get auth => _client.auth;

  Future<dynamic> _rpc(String name, [Json? params]) async {
    if (auth.currentUser?.id != _owner) throw StateError('Sign in required');
    final response = await _client.rpc(name, params: params);
    if (auth.currentUser?.id != _owner) throw StateError('Session changed');
    return response;
  }

  Future<ProfileData> load() async =>
      ProfileData(await _rpc('player_profile') as Json);

  Future<Json?> appearance() => _client
      .from('profiles')
      .select('theme,reduced_motion')
      .eq('user_id', _owner)
      .maybeSingle();

  Future<bool> usernameAvailable(String name) async =>
      validUsername(name) &&
      await _rpc('profile_username_available', {'candidate': name}) == true;

  Future<void> updateIdentity(Json fields) async {
    await _rpc('update_player_profile', fields);
  }

  Future<void> updatePreferences(Json fields) async {
    await _rpc('update_profile_preferences', fields);
  }

  Future<List<Json>> earnedBadges() async {
    final badges = <Json>[];
    const size = 100;
    for (var from = 0; ; from += size) {
      final page = await _client
          .from('user_badges')
          .select('badges!inner(code,title,description)')
          .eq('user_id', _owner)
          .order('badge_code')
          .range(from, from + size - 1);
      badges.addAll(page.map((row) => row['badges'] as Json));
      if (page.length < size) return badges;
    }
  }

  static const pageSize = 20;

  Future<List<Json>> history(Json? cursor) async => rows(
    await _rpc('profile_activity_page', {
      'page_size': pageSize + 1,
      'before_end': cursor?['ended_at'],
      'before_id': cursor?['id'],
    }),
  );

  Future<Json> export() async => await _rpc('export_player_data') as Json;

  Future<void> deleteAccount(String password, String confirmation) async {
    final session = auth.currentSession;
    if (session == null || session.user.id != _owner) {
      throw StateError('Sign in required');
    }
    await _client.functions.invoke(
      'delete-account',
      headers: {'Authorization': 'Bearer ${session.accessToken}'},
      body: {'password': password, 'confirmation': confirmation},
    );
  }
}

int heatIntensity(num meters) {
  if (meters <= 0) return 0;
  if (meters < 1000) return 1;
  if (meters < 3000) return 2;
  if (meters < 5000) return 3;
  return 4;
}

List<DateTime?> calendarDays(DateTime today) {
  final start = today.subtract(const Duration(days: 83));
  return [
    for (var padding = 1; padding < start.weekday; padding++) null,
    for (var day = 0; day < 84; day++) start.add(Duration(days: day)),
  ];
}
