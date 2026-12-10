import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/explore/distance.dart';
import 'package:steplore/explore/exploration_api.dart';
import 'package:steplore/explore/exploration_grid.dart';
import 'package:steplore/explore/exploration_progress.dart';
import 'package:steplore/explore/session_store.dart';
import 'package:steplore/explore/walk_session.dart';

void main() {
  test(
    'an offline walk survives restart and retries the same activity ID',
    () async {
      final now = DateTime.now();
      final fixes = [
        GpsFix(10, 76, 4, now.subtract(const Duration(seconds: 5))).toJson(),
        GpsFix(10.0001, 76, 4, now).toJson(),
      ];
      final walks = _MemoryStore();
      final cache = _MemoryStore();
      const activity = '00000000-0000-4000-8000-000000000001';
      await walks.write({
        'finished': true,
        'id': activity,
        'distance': 11,
        'elapsed': 5000,
        'segments': [fixes],
        'samples': [fixes],
      });
      await cache.write({
        'resolution': 11,
        'totals': <String, Object>{},
        'cells': <String, String>{},
      });
      final api = _Api();
      var walk = WalkSession(walks);
      await walk.restore();
      var progress = ExplorationProgress(api, cache, walk, grid: _Grid());
      await progress.open();
      expect(progress.pending, {'visited'});
      expect(walk.receipt, isNull);
      expect(walk.samples, isNotEmpty);
      progress.dispose();
      walk.dispose();

      api.offline = false;
      walk = WalkSession(walks);
      await walk.restore();
      progress = ExplorationProgress(api, cache, walk, grid: _Grid());
      addTearDown(progress.dispose);
      addTearDown(walk.dispose);
      await progress.open();
      expect(api.submissions, [activity, activity]);
      expect(walk.receipt?['newCells'], ['visited']);
      expect(walk.samples, isEmpty);
      expect(progress.pending, isEmpty);
      final reopened = WalkSession(walks);
      addTearDown(reopened.dispose);
      await reopened.restore();
      expect(reopened.receipt?['distance'], 11);
      expect(reopened.samples, isEmpty);
    },
  );
}

class _Api implements ExplorationApi {
  bool offline = true;
  final submissions = <String>[];

  @override
  Future<({int resolution, String center})?> region() async =>
      (resolution: 11, center: 'starter');
  @override
  Future<Map<String, String>> cells(Set<String> ids) async => {};
  @override
  Future<void> initialize(GpsFix fix) async =>
      fail('Existing starter region regenerated');
  @override
  Future<Map<String, dynamic>> totals() async => {'visited': 1};
  @override
  Future<Map<String, dynamic>> submit(
    String id,
    List<List<GpsFix>> samples,
  ) async {
    submissions.add(id);
    if (offline) throw StateError('Connection lost before receipt');
    return {
      'distance': 11,
      'newCells': ['visited'],
      'newArea': 2,
    };
  }
}

class _Grid implements ExplorationGrid {
  @override
  Set<String> discoveries(Iterable<List<GpsFix>> segments, int resolution) => {
    'visited',
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryStore extends SessionStore {
  _MemoryStore() : super('test');
  String? _json;
  @override
  Future<Map<String, dynamic>?> read() async =>
      _json == null ? null : jsonDecode(_json!) as Map<String, dynamic>;
  @override
  Future<void> write(Map<String, Object>? snapshot) async {
    _json = snapshot == null ? null : jsonEncode(snapshot);
  }
}
