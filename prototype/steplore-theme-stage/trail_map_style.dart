import 'dart:convert';

const libertyMapStyle = 'https://tiles.openfreemap.org/styles/liberty';
const trailMapSource = 'openmaptiles';
const _name = ['coalesce', ['get', 'name:latin'], ['get', 'name']];

/// A StepLore palette over OpenFreeMap's OpenMapTiles schema.
final trailMapStyle = jsonEncode({
  'version': 8,
  'name': 'StepLore Trail Map',
  'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  'sources': {
    trailMapSource: {
      'type': 'vector',
      'url': 'https://tiles.openfreemap.org/planet',
      'attribution': 'OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors',
    },
  },
  'layers': [
    {'id': 'paper', 'type': 'background', 'paint': {'background-color': '#f0e9ce'}},
    _fill('landcover', ['match', ['get', 'class'], 'wood', '#a8c795', 'grass', '#d4e4a9', 'wetland', '#bad5b4', '#efe6c6']),
    _fill('park', '#c0d99d', outline: '#a9c58a'),
    _fill('water', '#9ecac1', outline: '#86b7ae'),
    _line('streams', 'waterway', '#93bfb6', 1.1, 3.0),
    _fill('building', '#dfc8a8', outline: '#cdb495', minzoom: 14),
    _line('trails', 'transportation', '#8c9167', 0.7, 2.2, minzoom: 13,
      filter: ['match', ['get', 'class'], ['path', 'track'], true, false],
      dash: [2, 1]),
    _line('road-outline', 'transportation', '#c5b290', 1.4, 12,
      filter: _roads),
    _line('road', 'transportation', '#fff8e5', 0.8, 9, filter: _roads),
    _line('main-road-outline', 'transportation', '#c59d73', 1.5, 15, filter: _mainRoads),
    _line('main-road', 'transportation', '#f6cf95', 1.0, 11, filter: _mainRoads),
    _label('street-label', 'transportation_name', 13, placement: 'line', size: 11),
    _label('water-label', 'water_name', 10, size: 11),
    _label('town-label', 'place', 3, size: 13),
  ],
});

const _roads = ['match', ['get', 'class'], ['minor', 'service', 'tertiary', 'secondary'], true, false];
const _mainRoads = ['match', ['get', 'class'], ['trunk', 'primary', 'motorway'], true, false];

Map<String, Object> _fill(String sourceLayer, Object color, {
  String? outline, int? minzoom,
}) => {
  'id': sourceLayer,
  'type': 'fill',
  'source': trailMapSource,
  'source-layer': sourceLayer,
  'minzoom': ?minzoom,
  'paint': {
    'fill-color': color,
    'fill-outline-color': ?outline,
  },
};

Map<String, Object> _line(String id, String sourceLayer, String color,
    num thin, num thick, {int? minzoom, List<Object>? filter, List<num>? dash}) => {
  'id': id,
  'type': 'line',
  'source': trailMapSource,
  'source-layer': sourceLayer,
  'minzoom': ?minzoom,
  'filter': ?filter,
  'layout': {'line-cap': 'round', 'line-join': 'round'},
  'paint': {
    'line-color': color,
    'line-width': ['interpolate', ['linear'], ['zoom'], 8, thin, 18, thick],
    'line-dasharray': ?dash,
  },
};

Map<String, Object> _label(String id, String sourceLayer, int minzoom, {
  String placement = 'point', required int size,
}) => {
  'id': id,
  'type': 'symbol',
  'source': trailMapSource,
  'source-layer': sourceLayer,
  'minzoom': minzoom,
  'layout': {
    'symbol-placement': placement,
    'text-font': ['Noto Sans Regular'],
    'text-field': _name,
    'text-size': size,
  },
  'paint': {
    'text-color': '#355043',
    'text-halo-color': '#fff7e4',
    'text-halo-width': 1.2,
  },
};
