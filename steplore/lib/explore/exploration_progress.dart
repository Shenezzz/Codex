import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'distance.dart';
import 'exploration_api.dart';
import 'exploration_grid.dart';
import 'session_store.dart';
import 'walk_session.dart';

class ExplorationProgress extends ChangeNotifier {
  ExplorationProgress(
    this._api,
    this._store,
    this._walk, {
    ExplorationGrid? grid,
  }) : _grid = grid;

  final ExplorationApi _api;
  final SessionStore _store;
  final WalkSession _walk;
  final ExplorationGrid? _grid;
  late final grid = _grid ?? ExplorationGrid();
  final confirmed = <String, String>{};
  Set<String> pending = {};
  Set<String> _view = {};
  Map<String, dynamic> totals = {};
  int? confirmedResolution;
  String? regionCenter;
  GpsFix? _starterFix;
  GpsFix? _lastPreview;
  Timer? _timer;
  bool _disposed = false;
  bool syncing = false;
  bool _ready = false;
  bool _more = false;
  bool _dirty = false;
  String? error;
  String? _rejected;

  int get resolution =>
      confirmedResolution ?? ExplorationGrid.defaultResolution;
  bool get hasRegion => confirmedResolution != null || _starterFix != null;
  Set<String> get starterPreview =>
      confirmedResolution == null && _starterFix != null
      ? grid.disk(
          grid.cell(_starterFix!.latitude, _starterFix!.longitude, resolution),
          1,
        )
      : const {};

  Future<void> open() async {
    try {
      final saved = await _store.read();
      if (_disposed) return;
      if (saved != null) {
        confirmedResolution = saved['resolution'] as int?;
        regionCenter = saved['center'] as String?;
        totals = (saved['totals'] as Map).cast<String, dynamic>();
        confirmed.addAll((saved['cells'] as Map).cast<String, String>());
        if (saved['starter'] case final List fix) {
          _starterFix = GpsFix.fromJson(fix);
        }
      }
    } catch (_) {
      error = 'Could not load offline exploration.';
    }
    if (_disposed) return;
    _walk.addListener(_walkChanged);
    _walkChanged();
    _ready = true;
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (error != null || _sentCandidate != null || _dirty) unawaited(sync());
    });
    await sync();
  }

  String? get _sentCandidate =>
      !_walk.simulated &&
          _walk.status == WalkStatus.finished &&
          _walk.receipt == null &&
          _walk.samples.isNotEmpty &&
          _walk.activityId != _rejected
      ? _walk.activityId
      : null;

  void _walkChanged() {
    final end = _walk.segments.isEmpty ? null : _walk.segments.last.last;
    if (end != _lastPreview || _walk.simulated && pending.isNotEmpty) {
      _lastPreview = end;
      _updatePreview();
    }
    if (_starterFix == null &&
        confirmedResolution == null &&
        _walk.starterFix != null) {
      _starterFix = _walk.starterFix;
      _dirty = true;
      unawaited(sync());
    }
    if (_sentCandidate != null && !syncing && error == null) unawaited(sync());
  }

  void _updatePreview() {
    pending =
        _walk.simulated || _walk.activityId == null || _walk.receipt != null
        ? {}
        : grid
              .discoveries(_walk.segments, resolution)
              .where((id) => confirmed[id] != 'visited')
              .toSet();
    _notify();
  }

  void viewport(Set<String> ids) {
    if (setEquals(ids, _view)) return;
    _view = ids;
    if (_ready && ids.isNotEmpty) unawaited(sync());
  }

  Future<void> sync() async {
    if (!_ready || _disposed) return;
    if (syncing) {
      _more = true;
      return;
    }
    syncing = true;
    _notify();
    try {
      if (_dirty) await _cache();
      await _refresh();
      if (_disposed) return;
      final fix = _starterFix;
      if (confirmedResolution == null && fix != null) {
        await _api.initialize(fix);
        await _refresh();
      }
      if (_disposed) return;
      final id = _sentCandidate;
      if (id != null && confirmedResolution != null) {
        await _walk.saved;
        if (_disposed || id != _sentCandidate) return;
        try {
          final result = await _api.submit(id, _walk.samples);
          if (_disposed) return;
          for (final cell in (result['newCells'] as List).cast<String>()) {
            confirmed[cell] = 'visited';
          }
          _dirty = true;
          await _cache();
          await _walk.confirm(id, result);
          await _refresh();
        } on FunctionException catch (failure) {
          if ({400, 409, 413}.contains(failure.status)) _rejected = id;
          rethrow;
        }
      }
      if (_disposed) return;
      totals = await _api.totals().timeout(const Duration(seconds: 15));
      error = _rejected == _walk.activityId && _rejected != null
          ? 'This walk could not be validated. You can discard its local copy.'
          : null;
      await _cache();
    } catch (_) {
      error = _rejected != null && _rejected == _walk.activityId
          ? 'This walk could not be validated. You can discard its local copy.'
          : 'Exploration sync unavailable. Saved progress will be retried.';
    } finally {
      syncing = false;
      _updatePreview();
      if (_more && !_disposed) {
        _more = false;
        unawaited(sync());
      }
    }
  }

  Future<void> _refresh() async {
    final region = await _api.region().timeout(const Duration(seconds: 15));
    confirmedResolution = region?.resolution;
    regionCenter = region?.center;
    if (_disposed || confirmedResolution == null) return;
    _starterFix = null;
    final view = _view;
    final cells = await _api.cells(view).timeout(const Duration(seconds: 15));
    confirmed.addAll(cells);
    while (confirmed.length > 2500) {
      confirmed.remove(
        confirmed.keys.firstWhere((cell) => !view.contains(cell)),
      );
    }
  }

  Future<void> _cache() async {
    _dirty = false;
    try {
      await _store.write({
        'resolution': ?confirmedResolution,
        'center': ?regionCenter,
        'totals': totals,
        'cells': confirmed,
        if (_starterFix != null) 'starter': _starterFix!.toJson(),
      });
    } catch (_) {
      _dirty = true;
      rethrow;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _walk.removeListener(_walkChanged);
    super.dispose();
  }
}
