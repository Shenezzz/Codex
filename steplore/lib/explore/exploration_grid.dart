import 'package:h3_flutter/h3_flutter.dart';

import 'distance.dart';

class ExplorationGrid {
  ExplorationGrid({H3? h3}) : _h3 = h3 ?? const H3Factory().load();

  final H3 _h3;
  static const defaultResolution = 11;

  String cell(double lat, double lng, int resolution) =>
      _h3.geoToCell(GeoCoord(lat: lat, lon: lng), resolution).toRadixString(16);

  Set<String> discoveries(Iterable<List<GpsFix>> segments, int resolution) => {
    for (final segment in segments)
      for (final fix in segment.skip(1))
        cell(fix.latitude, fix.longitude, resolution),
  };

  Set<String> disk(String center, int radius) => _h3
      .gridDisk(_index(center), radius)
      .map((id) => id.toRadixString(16))
      .toSet();

  GeoCoord center(String cell) => _h3.cellToGeo(_index(cell));

  double area(Iterable<String> cells) => cells.toSet().fold(
    0,
    (sum, cell) => sum + _h3.cellArea(_index(cell), H3Units.m),
  );

  List<List<List<List<double>>>> polygons(
    Iterable<String> cells,
    double longitude,
  ) {
    if (cells.isEmpty) return [];
    return _h3.cellsToMultiPolygon(cells.map(_index).toList()).map((polygon) {
      return polygon.map((loop) {
        final ring = loop
            .map(
              (point) => [
                longitude + ((point.lon - longitude + 180) % 360 - 180),
                point.lat,
              ],
            )
            .toList();
        return [...ring, ring.first];
      }).toList();
    }).toList();
  }

  BigInt _index(String cell) => BigInt.parse(cell, radix: 16);
}

double localExplorationPercent(int visited, int size) =>
    size <= 0 ? 0 : 100 * visited.clamp(0, size) / size;
