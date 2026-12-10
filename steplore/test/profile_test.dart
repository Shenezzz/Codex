import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/profile/profile_data.dart';
import 'package:steplore/profile/profile_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestProfileApi extends ProfileApi {
  _TestProfileApi(this.client) : super(client, 'test');
  final SupabaseClient client;
  Json? saved;
  final checks = <String>[];

  @override
  Future<ProfileData> load() async => ProfileData({
    'profile': {
      'display_name': saved?['name'] ?? 'Ridge Runner',
      'username': saved?['handle'] ?? 'ridge_runner',
      'biography': '',
      'avatar': 'compass',
      'equipped_title': 'novice',
      'created_at': '2025-01-01T00:00:00Z',
      'distance_units': 'km',
    },
    'totals': {
      'visited': 0,
      'area': 0,
      'distance': 0,
      'localVisited': 0,
      'localSize': 0,
      'sessions': 0,
      'active_days': 0,
      'new_this_week': 0,
      'achievements': 0,
      'duration_ms': 0,
      'longest_ms': 0,
    },
    'titles': [
      {
        'code': 'novice',
        'label': 'Novice',
        'required_cells': 0,
        'unlocked': true,
      },
      {
        'code': 'scout',
        'label': 'Scout',
        'required_cells': 10,
        'unlocked': false,
      },
    ],
    'today': '2026-12-11',
    'calendar': [
      {
        'day': '2026-12-10',
        'distance': 2000,
        'sessions': 1,
        'duration_ms': 120000,
        'new_cells': 2,
      },
    ],
    'featured': <Json>[],
    'recent_badges': <Json>[],
    'recent': <Json>[],
  });

  @override
  Future<List<Json>> history(Json? cursor) async => [];

  @override
  Future<List<Json>> earnedBadges() async => [];

  @override
  Future<bool> usernameAvailable(String name) async {
    checks.add(name);
    return true;
  }

  @override
  Future<void> updateIdentity(Json fields) async {
    saved = fields;
  }
}

void main() {
  test('username pattern and distance buckets use exact boundaries', () {
    expect(validUsername('trail_42'), isTrue);
    expect(validUsername('ab'), isFalse);
    expect(validUsername('Trail'), isFalse);
    expect(validUsername('trail runner'), isFalse);
    expect(validUsername('trail\n'), isFalse);
    expect(validUsername(List.filled(32, 'a').join()), isTrue);
    expect(validUsername(List.filled(33, 'a').join()), isFalse);
    expect([0, 1, 999, 1000, 2999, 3000, 4999, 5000].map(heatIntensity), [
      0,
      1,
      1,
      2,
      2,
      3,
      3,
      4,
    ]);
  });

  test('heatmap uses 84 distinct UTC dates across daylight-saving changes', () {
    expect(profileUtcDate('2026-12-11'), DateTime.utc(2026, 12, 11));
    expect(
      profileUtcDate('2026-12-11T00:15:00+05:30'),
      DateTime.utc(2026, 12, 10, 18, 45),
    );
    final today = DateTime.utc(2026, 11, 10);
    final calendar = calendarDays(today);
    final actual = calendar.whereType<DateTime>().toList();
    expect(actual, hasLength(84));
    expect(actual.last, today);
    expect(actual.first, DateTime.utc(2026, 8, 19));
    expect(actual.every((day) => day.isUtc && day.hour == 0), isTrue);
    expect(calendar.takeWhile((day) => day == null).length, 2);
  });

  late _TestProfileApi api;
  setUp(() {
    api = _TestProfileApi(
      SupabaseClient('https://profile.example.invalid', 'test'),
    );
  });
  tearDown(() => api.client.dispose());

  Widget app() => MaterialApp(
    theme: ThemeData.dark(),
    home: Scaffold(
      body: ProfileScreen(
        api: api,
        userId: 'test',
        signOut: () async {},
        onAppearanceChanged: (_) {},
        openBadges: () {},
        onPageChanged: (_) {},
      ),
    ),
  );

  Future<void> reveal(WidgetTester tester, Finder target, double delta) async {
    final list = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(target, delta, scrollable: list);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'journal fits a small screen, inspects days, and opens empty history',
    (tester) async {
      tester.view.physicalSize = const Size(320, 630);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Ridge Runner'), findsOneWidget);

      final previous = find.widgetWithIcon(IconButton, Icons.chevron_left);
      await reveal(tester, previous, 170);
      await tester.tap(previous);
      await tester.pumpAndSettle();
      expect(find.text('2.00 km'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await reveal(tester, find.text('View all activities'), 150);
      await tester.tap(find.text('View all activities'));
      await tester.pumpAndSettle();
      expect(find.text('No validated expeditions yet.'), findsOneWidget);
    },
  );

  testWidgets('desktop hover reads a date without changing the selected day', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final day = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label?.endsWith(', 2.00 km') ?? false),
    );
    await reveal(tester, day, 170);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(day));
    await tester.pumpAndSettle();
    expect(find.text('2.00 km'), findsOneWidget);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(find.text('2.00 km'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor checks availability and saves identity', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    final handle = find.widgetWithText(TextFormField, 'Username');
    await tester.enterText(handle, 'bad name');
    await reveal(tester, find.text('Save profile'), 300);
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(api.saved, isNull);

    await reveal(tester, handle, -300);
    await tester.enterText(handle, 'new_runner');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.checks, ['new_runner']);
    expect(find.text('Username available'), findsOneWidget);

    await reveal(tester, find.text('Save profile'), 300);
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(api.saved?['handle'], 'new_runner');
    expect(find.text('@new_runner'), findsOneWidget);
  });
}
