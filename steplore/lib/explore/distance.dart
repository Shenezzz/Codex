import 'dart:math' as math;

class GpsFix {
  const GpsFix(this.latitude, this.longitude, this.accuracy, this.timestamp);
  final double latitude, longitude, accuracy;
  final DateTime timestamp;

  List<Object> toJson() => [
    latitude,
    longitude,
    accuracy,
    timestamp.millisecondsSinceEpoch,
  ];

  factory GpsFix.fromJson(List<dynamic> values) => GpsFix(
    (values[0] as num).toDouble(),
    (values[1] as num).toDouble(),
    (values[2] as num).toDouble(),
    DateTime.fromMillisecondsSinceEpoch(values[3] as int, isUtc: true),
  );
}

double distanceMeters(GpsFix a, GpsFix b) {
  const radians = math.pi / 180;
  final dLat = (b.latitude - a.latitude) * radians;
  final dLon = (b.longitude - a.longitude) * radians;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(a.latitude * radians) *
          math.cos(b.latitude * radians) *
          math.pow(math.sin(dLon / 2), 2);
  return 12742000 * math.asin(math.sqrt(h.clamp(0, 1)));
}

enum FixResult { inaccurate, stale, anchor, jitter, unrealistic, movement }

class FixFilter {
  GpsFix? _lastFix;
  GpsFix? _anchor;

  void breakSegment() {
    _lastFix = null;
    _anchor = null;
  }

  FixResult accept(GpsFix fix, DateTime now) {
    if (!fix.latitude.isFinite ||
        fix.latitude.abs() > 90 ||
        !fix.longitude.isFinite ||
        fix.longitude.abs() > 180 ||
        !fix.accuracy.isFinite ||
        fix.accuracy < 0 ||
        fix.accuracy > 30) {
      return FixResult.inaccurate;
    }
    final age = now.difference(fix.timestamp);
    final last = _lastFix;
    if (age < const Duration(seconds: -5) ||
        age > const Duration(seconds: 15) ||
        (last != null && !fix.timestamp.isAfter(last.timestamp))) {
      return FixResult.stale;
    }
    if (last == null ||
        fix.timestamp.difference(last.timestamp) >
            const Duration(seconds: 30)) {
      _lastFix = _anchor = fix;
      return FixResult.anchor;
    }
    final displacement = distanceMeters(_anchor!, fix);
    final uncertainty = (fix.accuracy + _anchor!.accuracy) / 2;
    if (displacement <= math.max(3, uncertainty * 0.65)) {
      _lastFix = fix;
      return FixResult.jitter;
    }
    final seconds =
        fix.timestamp.difference(last.timestamp).inMilliseconds / 1000;
    if (distanceMeters(last, fix) >
        6 * seconds + (last.accuracy + fix.accuracy) / 2) {
      return FixResult.unrealistic;
    }
    _lastFix = _anchor = fix;
    return FixResult.movement;
  }
}
