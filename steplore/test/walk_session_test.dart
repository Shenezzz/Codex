import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/explore/distance.dart';
import 'package:steplore/explore/location.dart';
import 'package:steplore/explore/session_store.dart';
import 'package:steplore/explore/walk_session.dart';

void main() {
  final time = DateTime.utc(2026, 12, 10);
  GpsFix fix(double lat, int sec, {double accuracy = 4}) =>
      GpsFix(lat, 76, accuracy, time.add(Duration(seconds: sec)));

  test('normal movement uses geographic distance in meters', () {
    final filter = FixFilter();
    expect(filter.accept(fix(10, 0), time), FixResult.anchor);
    expect(
      filter.accept(fix(10.0001, 5), time.add(const Duration(seconds: 5))),
      FixResult.movement,
    );
    expect(distanceMeters(fix(10, 0), fix(10.0001, 5)), closeTo(11.12, .02));
  });

  test('rejects invalid positions, time, duplicates, jitter and jumps', () {
    final filter = FixFilter();
    final now = time.add(const Duration(seconds: 10));
    expect(filter.accept(fix(91, 0), now), FixResult.inaccurate);
    expect(filter.accept(fix(10, 0, accuracy: 31), now), FixResult.inaccurate);
    expect(filter.accept(fix(10, -20), now), FixResult.stale);
    expect(filter.accept(fix(10, 16), now), FixResult.stale);
    expect(filter.accept(fix(10, 0), now), FixResult.anchor);
    expect(filter.accept(fix(10.0001, 0), now), FixResult.stale);
    expect(filter.accept(fix(10, 3), now), FixResult.jitter);
    expect(filter.accept(fix(10.00001, 6), now), FixResult.jitter);
    expect(filter.accept(fix(10.01, 8), now), FixResult.unrealistic);
    expect(filter.accept(fix(10.0001, 10), now), FixResult.movement);
  });

  test('gaps and explicit segment breaks create anchors without bridges', () {
    final filter = FixFilter();
    expect(filter.accept(fix(10, 0), time), FixResult.anchor);
    final next = fix(11, 31);
    expect(filter.accept(next, next.timestamp), FixResult.anchor);
    filter.breakSegment();
    final resumed = fix(12, 32);
    expect(filter.accept(resumed, resumed.timestamp), FixResult.anchor);
  });

  test('permission failure leaves the session idle', () async {
    final store = _MemoryStore();
    final location = _Location()..problem = LocationProblem.denied;
    final session = WalkSession(store, location: location);
    addTearDown(session.dispose);
    await session.restore();
    await session.start();
    expect(session.status, WalkStatus.idle);
    expect(session.message, contains('denied'));
    expect(store.writes, 0);
  });

  test(
    'pause cancels capture, resume breaks the route, and restore stays paused',
    () async {
      final store = _MemoryStore();
      final location = _Location();
      final session = WalkSession(store, location: location);
      addTearDown(session.dispose);
      await session.restore();
      await session.start();
      final stamp = DateTime.now();
      location.updates.add(GpsFix(10, 76, 4, stamp));
      location.updates.add(
        GpsFix(10.00004, 76, 4, stamp.add(const Duration(seconds: 2))),
      );
      expect(session.distance, closeTo(4.45, .02));
      session.pause();
      expect(location.updates.hasListener, isFalse);
      expect(session.status, WalkStatus.paused);
      await session.start();
      location.updates.add(
        GpsFix(11, 76, 4, stamp.add(const Duration(seconds: 3))),
      );
      expect(session.segments.map((segment) => segment.length), [2, 1]);
      expect(session.distance, closeTo(4.45, .02));
      await Future<void>.delayed(Duration.zero);

      final restored = WalkSession(store, location: _Location());
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.status, WalkStatus.paused);
      expect(restored.segments.map((segment) => segment.length), [2, 1]);
      expect(restored.distance, closeTo(4.45, .02));
      session.finish();
      expect(location.updates.hasListener, isFalse);
    },
  );

  test('debug fixture never writes to local GPS storage', () async {
    final store = _MemoryStore();
    final session = WalkSession(store, location: _Location());
    addTearDown(session.dispose);
    await session.restore();
    await session.start(simulation: true);
    await Future<void>.delayed(Duration.zero);
    expect(session.simulated, isTrue);
    expect(session.segments, hasLength(1));
    session.pause();
    session.finish();
    session.discard();
    await Future<void>.delayed(Duration.zero);
    expect(store.writes, 0);
  });
}

class _MemoryStore extends SessionStore {
  _MemoryStore() : super('unit-test');
  String? data;
  int writes = 0;

  @override
  Future<Map<String, dynamic>?> read() async =>
      data == null ? null : jsonDecode(data!) as Map<String, dynamic>;

  @override
  Future<void> write(Map<String, Object>? snapshot) async {
    writes++;
    data = snapshot == null ? null : jsonEncode(snapshot);
  }
}

class _Location extends DeviceLocation {
  late StreamController<GpsFix> updates;
  LocationProblem? problem;

  @override
  Future<LocationProblem?> authorize() async => problem;

  @override
  Stream<GpsFix> watch() {
    updates = StreamController<GpsFix>.broadcast(sync: true);
    addTearDown(updates.close);
    return updates.stream;
  }
}
