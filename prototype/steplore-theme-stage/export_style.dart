import 'dart:io';
import 'trail_map_style.dart';

void main() => File('trail-map.json').writeAsStringSync(trailMapStyle);
