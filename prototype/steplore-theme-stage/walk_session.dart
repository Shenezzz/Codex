import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'distance.dart';
import 'location.dart';
import 'session_store.dart';

enum WalkStatus { idle, walking, paused, finished }

class WalkSession extends ChangeNotifier {
  WalkSession(this._store, {DeviceLocation? location})
    : _location = location ?? DeviceLocation();

  static const _durationLimit = Duration(hours: 2);
  static const _pointLimit = 3000;

  final SessionStore _store;
  final DeviceLocation _location;
  final _filter = FixFilter();
  final _clock = Stopwatch();
  Future<void> _writes = Future.value();
  StreamSubscription<GpsFix>? _watch;
  Timer? _ticker;
  int _generation = 0;
  int _pointCount = 0;
  bool _disposed = false;
  Duration _previousElapsed = Duration.zero;
  DateTime? _captureStarted;

  WalkStatus status = WalkStatus.idle;
  bool restoring = true;
  bool busy = false;
  bool simulated = false;
  bool storageFailed = false;
  String? message;
  GpsFix? current;
  double distance = 0;
  final segments = <List<GpsFix>>[];
  final samples = <List<GpsFix>>[];
  GpsFix? starterFix;
  String? activityId;
  Map<String, dynamic>? receipt;
  Future<void> get saved => _writes;

  Duration get elapsed => _previousElapsed + _clock.elapsed;

  Future<void> restore() async {
    try {
      final saved = await _store.read();
      if (_disposed || saved == null) return;
      final restored = (saved['segments'] as List)
          .map(
            (segment) => (segment as List)
                .map((fix) => GpsFix.fromJson(fix as List))
                .toList(),
          )
          .toList();
      distance = (saved['distance'] as num).toDouble();
      _previousElapsed = Duration(milliseconds: saved['elapsed'] as int);
      segments.addAll(restored);
      activityId = saved['id'] as String?;
      receipt = (saved['receipt'] as Map?)?.cast<String, dynamic>();
      samples.addAll(
        (saved['samples'] as List? ?? []).map(
          (segment) => (segment as List)
              .map((fix) => GpsFix.fromJson(fix as List))
              .toList(),
        ),
      );
      if (samples.isNotEmpty) starterFix = samples.first.first;
      _pointCount = samples.fold(0, (count, segment) => count + segment.length);
      status = saved['finished'] == true
          ? WalkStatus.finished
          : WalkStatus.paused;
      if (status == WalkStatus.paused) {
        message = 'Saved walk recovered. Resume when ready.';
      }
    } catch (_) {
      storageFailed = true;
    } finally {
      restoring = false;
      _notify();
    }
  }

  Future<void> locateIfAuthorized() async {
    try {
      if (await _location.alreadyAuthorized()) await locate(requestPermission: false);
    } catch (_) {
      // The map remains browsable if the device cannot report permission.
    }
  }

  Future<void> locate({bool requestPermission = true}) async {
    if (busy || restoring || status == WalkStatus.walking || simulated) return;
    final generation = _generation;
    busy = true;
    message = 'Finding your location…';
    _notify();
    try {
      final problem = await (requestPermission
          ? _location.authorize()
          : Future<LocationProblem?>.value(null));
      if (generation != _generation) return;
      if (problem != null) {
        message = _explain(problem);
        return;
      }
      final fix = await _location.locate();
      if (generation != _generation) return;
      if (FixFilter().accept(fix, DateTime.now()) == FixResult.anchor) {
        current = fix;
        starterFix ??= fix;
        message = null;
      } else {
        message = 'GPS accuracy is too low. Move into an open area and retry.';
      }
    } catch (_) {
      if (generation == _generation) {
        message = _explain(LocationProblem.unavailable);
      }
    } finally {
      if (generation == _generation) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> start({bool simulation = false}) async {
    if (restoring ||
        busy ||
        (status != WalkStatus.idle && status != WalkStatus.paused) ||
        (simulation && (!kDebugMode || status != WalkStatus.idle))) {
      return;
    }
    final useSimulation = simulated || simulation;
    final generation = _generation;
    busy = true;
    message = null;
    _notify();
    try {
      if (!useSimulation) {
        final problem = await _location.authorize();
        if (generation != _generation) return;
        if (problem != null) {
          message = _explain(problem);
          return;
        }
      }
      simulated = useSimulation;
      if (status == WalkStatus.idle && !simulated) {
        activityId = const Uuid().v4();
      }
      if (simulation) current = null;
      _filter.breakSegment();
      _captureStarted = DateTime.now();
      _clock.start();
      status = WalkStatus.walking;
      message = 'Waiting for a GPS fix…';
      final stream = useSimulation ? _location.simulate() : _location.watch();
      _watch = stream.listen(
        (fix) {
          if (generation == _generation) _onFix(fix);
        },
        onError: (Object error) {
          if (generation == _generation) {
            pause(_explain(LocationProblem.unavailable));
          }
        },
        onDone: () {
          if (generation == _generation) {
            pause('Location updates ended. Resume to retry.');
          }
        },
      );
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (elapsed >= _durationLimit) {
          finish('Two-hour recording limit reached.');
        } else {
          if (_clock.elapsed.inSeconds % 5 == 0) _save();
          _notify();
        }
      });
      _save();
    } catch (_) {
      if (generation == _generation) {
        if (status == WalkStatus.walking) {
          pause(_explain(LocationProblem.unavailable));
        } else {
          message = _explain(LocationProblem.unavailable);
        }
      }
    } finally {
      if (generation == _generation) {
        busy = false;
        _notify();
      }
    }
  }

  void _onFix(GpsFix fix) {
    if (fix.timestamp.isBefore(_captureStarted!)) return;
    if (samples.isNotEmpty &&
        fix.timestamp.millisecondsSinceEpoch <=
            samples.last.last.timestamp.millisecondsSinceEpoch) {
      return;
    }
    switch (_filter.accept(fix, DateTime.now())) {
      case FixResult.inaccurate:
        if (segments.isEmpty) {
          message = 'Waiting for a precise GPS fix…';
          _notify();
        }
        return;
      case FixResult.stale || FixResult.unrealistic:
        return;
      case FixResult.anchor:
        segments.add([fix]);
        samples.add([]);
      case FixResult.movement:
        distance += distanceMeters(segments.last.last, fix);
        segments.last.add(fix);
      case FixResult.jitter:
        break;
    }
    if (!simulated) starterFix ??= fix;
    samples.last.add(fix);
    _pointCount++;
    current = fix;
    message = null;
    if (_pointCount >= _pointLimit) {
      finish('GPS sample limit reached.');
      return;
    }
    _save();
    _notify();
  }

  void pause([String? reason]) {
    if (status != WalkStatus.walking) {
      if (busy) {
        _generation++;
        busy = false;
        message = reason;
        _notify();
      }
      return;
    }
    _stopCapture();
    status = WalkStatus.paused;
    message = reason;
    _save();
    _notify();
  }

  void finish([String? reason]) {
    if (status != WalkStatus.walking && status != WalkStatus.paused) return;
    _stopCapture();
    status = WalkStatus.finished;
    message = reason;
    _save();
    _notify();
  }

  void discard() {
    if (status != WalkStatus.finished && status != WalkStatus.paused) return;
    if (busy) _stopCapture();
    final wasSimulated = simulated;
    if (wasSimulated) current = null;
    simulated = false;
    status = WalkStatus.idle;
    message = null;
    distance = 0;
    _previousElapsed = Duration.zero;
    _clock.reset();
    _pointCount = 0;
    segments.clear();
    samples.clear();
    activityId = null;
    receipt = null;
    if (!wasSimulated) _save();
    _notify();
  }

  Future<void> confirm(String id, Map<String, dynamic> result) async {
    if (activityId != id || simulated || status != WalkStatus.finished) return;
    receipt = result;
    distance = (result['distance'] as num).toDouble();
    samples.clear();
    segments.clear();
    _save();
    await saved;
    _notify();
  }

  void _stopCapture() {
    _generation++;
    busy = false;
    _clock.stop();
    _ticker?.cancel();
    _ticker = null;
    final watch = _watch;
    _watch = null;
    if (watch != null) unawaited(_cancel(watch));
  }

  Future<void> _cancel(StreamSubscription<GpsFix> watch) async {
    try {
      await watch.cancel();
    } catch (_) {
      // Updates from this subscription are already ignored by generation.
    }
  }

  void _save() {
    if (simulated) return;
    final snapshot = status == WalkStatus.idle
        ? null
        : <String, Object>{
            'finished': status == WalkStatus.finished,
            'id': ?activityId,
            'receipt': ?receipt,
            'samples': [
              for (final segment in samples)
                [for (final fix in segment) fix.toJson()],
            ],
            'distance': distance,
            'elapsed': elapsed.inMilliseconds,
            'segments': [
              for (final segment in segments)
                [for (final fix in segment) fix.toJson()],
            ],
          };
    _writes = _writes.then((_) async {
      try {
        await _store.write(snapshot);
        if (storageFailed) {
          storageFailed = false;
          _notify();
        }
      } catch (_) {
        storageFailed = true;
        _notify();
      }
    });
  }

  static String _explain(LocationProblem problem) => switch (problem) {
    LocationProblem.disabled => 'Turn on Location Services and try again.',
    LocationProblem.denied =>
      'Location permission was denied. Allow it to record a walk.',
    LocationProblem.blocked =>
      'Allow precise location for StepLore in device settings, then retry.',
    LocationProblem.unavailable =>
      'GPS is unavailable or timed out. Move into an open area and retry.',
  };

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
