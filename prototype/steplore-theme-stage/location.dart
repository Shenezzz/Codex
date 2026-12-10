import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'distance.dart';

enum LocationProblem { disabled, denied, blocked, unavailable }

class DeviceLocation {
  static const _settings = LocationSettings(
    accuracy: LocationAccuracy.high,
    timeLimit: Duration(seconds: 25),
  );

  Future<bool> alreadyAuthorized() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<LocationProblem?> authorize() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationProblem.disabled;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.always || LocationPermission.whileInUse => null,
      LocationPermission.deniedForever => LocationProblem.blocked,
      _ => LocationProblem.denied,
    };
  }

  Future<GpsFix> locate() async =>
      _fix(await Geolocator.getCurrentPosition(locationSettings: _settings));

  Stream<GpsFix> watch() =>
      Geolocator.getPositionStream(locationSettings: _settings).map(_fix);

  static GpsFix _fix(Position p) =>
      GpsFix(p.latitude, p.longitude, p.accuracy, p.timestamp);

  // The session controller never persists simulation samples.
  Stream<GpsFix> simulate() => Stream.multi((stream) {
    var i = 0;
    void emit() =>
        stream.add(GpsFix(9.9815 + i++ * 0.000045, 76.2999, 4, DateTime.now()));
    emit();
    final timer = Timer.periodic(const Duration(seconds: 3), (_) => emit());
    stream.onCancel = timer.cancel;
  });
}
