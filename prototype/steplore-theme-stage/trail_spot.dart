import 'trail_markers.dart';

class TrailSpot {
  const TrailSpot(this.name, this.marker, this.latitude, this.longitude, this.rank);
  final String name;
  final TrailMarker marker;
  final double latitude;
  final double longitude;
  final int rank;

  String get key => '$name/${marker.name}/${latitude.toStringAsFixed(5)}/${longitude.toStringAsFixed(5)}';

  String get category => switch (marker) {
    TrailMarker.park => 'Park or outdoor spot',
    TrailMarker.food => 'Food and drink',
    TrailMarker.shop => 'Shop',
    _ => 'Local landmark',
  };

  static TrailSpot? fromFeature(Object? feature) {
    if (feature is! Map) return null;
    final geometry = feature['geometry'];
    final properties = feature['properties'];
    if (geometry is! Map || geometry['type'] != 'Point' || properties is! Map) return null;
    final coordinates = geometry['coordinates'];
    final name = properties['name:latin'] ?? properties['name'];
    if (coordinates is! List || coordinates.length < 2 ||
        coordinates[0] is! num || coordinates[1] is! num ||
        name is! String || name.trim().isEmpty) return null;
    final longitude = (coordinates[0] as num).toDouble();
    final latitude = (coordinates[1] as num).toDouble();
    if (!latitude.isFinite || latitude.abs() > 90 ||
        !longitude.isFinite || longitude.abs() > 180) return null;
    final marker = switch (properties['class']) {
      'park' || 'garden' || 'playground' || 'picnic_site' || 'nature_reserve' => TrailMarker.park,
      'cafe' || 'restaurant' || 'fast_food' || 'ice_cream' || 'food_court' => TrailMarker.food,
      'shop' || 'grocery' || 'supermarket' || 'bakery' || 'mall' || 'clothing_store' => TrailMarker.shop,
      'attraction' || 'museum' || 'monument' || 'library' || 'historic' ||
        'arts_centre' || 'theatre' || 'viewpoint' || 'stadium' || 'cinema' => TrailMarker.landmark,
      _ => null,
    };
    if (marker == null) return null;
    final rank = properties['rank'];
    return TrailSpot(name.trim(), marker, latitude, longitude, rank is num ? rank.toInt() : 30);
  }

  Map<String, Object> toFeature() => {
    'type': 'Feature',
    'geometry': {'type': 'Point', 'coordinates': [longitude, latitude]},
    'properties': {'name': name, 'icon': 'trail-${marker.name}', 'category': category},
  };
}
