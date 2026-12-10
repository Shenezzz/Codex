import fs from 'node:fs';
const path = 'explore_map.dart';
let file = fs.readFileSync(path, 'utf8').replaceAll('\r\n','\n');
const edit = (from, to) => {
  if (!file.includes(from)) throw Error(from);
  file = file.replace(from,to);
};
edit("import 'dart:async';", "import 'dart:async';\nimport 'dart:math' as math;");
edit("import 'distance.dart';", "import '../trail_theme.dart';\nimport 'distance.dart';");
edit("import 'exploration_progress.dart';", "import 'exploration_progress.dart';\nimport 'trail_map_style.dart';\nimport 'trail_markers.dart';\nimport 'trail_spot.dart';");
edit('    required this.locate,\n    required this.canLocate,','    required this.centerRequest,');
edit('  final Future<void> Function() locate;\n  final bool canLocate;','  final int centerRequest;');
edit("    defaultValue: 'https://tiles.openfreemap.org/styles/liberty',","    defaultValue: libertyMapStyle,");
edit("  static const _route = 'steplore-route';",`  static const _usesTrailStyle = _style == '' || _style == libertyMapStyle;
  static const _route = 'steplore-route';
  static const _spots = 'steplore-local-spots';
  Set<String> _drawnSpots = {};
  bool _readingSpots = false;`);
edit('    super.didUpdateWidget(oldWidget);','    super.didUpdateWidget(oldWidget);\n    if (widget.centerRequest != oldWidget.centerRequest) _center = true;');
edit("fillColor: layer == _fog ? '#152a47' : '#26aa9f',","fillColor: layer == _fog ? '#2a4840' : '#789c56',");
edit('          enableInteraction: false,\n        );\n      }',`          belowLayerId: _usesTrailStyle ? 'street-label' : null,
          enableInteraction: false,
        );
      }`);
edit("lineColor: '#1262ad',","lineColor: '#c1684e',");
const start=file.indexOf('      await map.addGeoJsonSource(_location,');
const end=file.indexOf('      if (!mounted || _map != map) return;',start);
file=file.slice(0,start)+`      for (final marker in TrailMarker.values) {
        if (!_usesTrailStyle && marker != TrailMarker.explorer) continue;
        final image = await drawTrailMarker(marker);
        if (!mounted || _map != map) return;
        await map.addImage('trail-\${marker.name}', image);
      }
      if (_usesTrailStyle) {
        await map.addGeoJsonSource(_spots, _collection([]));
        await map.addSymbolLayer(
          _spots, _spots,
          const SymbolLayerProperties(
            iconImage: ['get', 'icon'],
            iconAnchor: 'bottom',
            iconSize: .85,
            iconPadding: 2,
          ),
          minzoom: 15,
          enableInteraction: false,
        );
      }
      await map.addGeoJsonSource(_location, _collection([]));
      await map.addSymbolLayer(
        _location, _location,
        const SymbolLayerProperties(
          iconImage: 'trail-explorer',
          iconSize: .84,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
        ),
        enableInteraction: false,
      );
`+file.slice(end);
edit('      if (!mounted || _map != map) return;\n      _timeout?.cancel();',`      if (!mounted || _map != map) return;
      await map.setPadding(top: MediaQuery.paddingOf(context).top + 28, bottom: 73);
      if (!mounted || _map != map) return;
      _timeout?.cancel();`);
edit('          if (!setEquals(_drawnFog, fog)) {','          if (!setEquals(_drawnFog, fog)) {');
edit('            _drawnFog = fog;','            _drawnFog = fog;\n            unawaited(_updateSpots());');
edit('  Future<void> _fadeReveal(', `  Future<void> _updateSpots() async {
    final map = _map;
    final progress = widget.progress;
    final camera = map?.cameraPosition;
    if (!_usesTrailStyle || !_ready || _failed || _readingSpots ||
        map == null || progress == null || camera == null) return;
    _readingSpots = true;
    final generation = _viewportGeneration;
    try {
      final discovered = _visibleCells.where(progress.confirmed.containsKey).toSet();
      final features = camera.zoom >= 15 && discovered.isNotEmpty
          ? await map.querySourceFeatures(trailMapSource, 'poi', ['has', 'name'])
          : const [];
      if (!mounted || _map != map || generation != _viewportGeneration) return;
      final spots = <String, TrailSpot>{};
      for (final feature in features) {
        final spot = TrailSpot.fromFeature(feature);
        if (spot == null) continue;
        final cell = progress.grid.cell(spot.latitude, spot.longitude, progress.resolution);
        if (discovered.contains(cell)) spots.putIfAbsent(spot.key, () => spot);
      }
      final ordered = spots.values.toList()..sort((a, b) {
        final rank = a.rank.compareTo(b.rank);
        return rank != 0 ? rank : a.key.compareTo(b.key);
      });
      final visible = ordered.take(28).toList();
      final keys = visible.map((spot) => spot.key).toSet();
      if (setEquals(keys, _drawnSpots)) return;
      await map.setGeoJsonSource(_spots, _collection([
        for (final spot in visible) spot.toFeature(),
      ]));
      if (mounted && _map == map) _drawnSpots = keys;
    } catch (_) {
      // Nearby places are optional while the current tiles are loading.
    } finally {
      _readingSpots = false;
      if (mounted && (generation != _viewportGeneration || _map != map)) {
        unawaited(_updateSpots());
      }
    }
  }

  Future<void> _openSpot(math.Point<double> point, LatLng _) async {
    final map = _map;
    if (map == null || !_ready || _drawnSpots.isEmpty) return;
    try {
      final features = await map.queryRenderedFeatures(point, [_spots], null);
      if (!mounted || _map != map || features.isEmpty) return;
      final feature = features.first;
      if (feature is! Map || feature['properties'] is! Map) return;
      final properties = feature['properties'] as Map;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
            child: TrailPanel(
              child: ListTile(
                leading: const Icon(Icons.place_rounded),
                title: Text(properties['name'] as String),
                subtitle: Text(properties['category'] as String),
              ),
            ),
          ),
        ),
      );
    } catch (_) {
      // A map refresh may remove the queried feature.
    }
  }

  Future<void> _fadeReveal(`);
edit('    _visibleCells = {};\n  });','    _visibleCells = {};\n    _drawnSpots = {};\n    _viewportGeneration++;\n  });');
edit('        styleString: _style,','        styleString: _usesTrailStyle ? trailMapStyle : _style,\n        compassEnabled: false,');
edit('        onCameraIdle: _viewport,','        onCameraIdle: _viewport,\n        onMapIdle: _updateSpots,\n        onMapClick: _openSpot,');
const controlsStart=file.indexOf('      Positioned(\n        top: 8,');
const attribution=file.indexOf("      if (_style == 'https://tiles.openfreemap.org/styles/liberty')",controlsStart);
file=file.slice(0,controlsStart)+file.slice(attribution);
edit("if (_style == 'https://tiles.openfreemap.org/styles/liberty')","if (_usesTrailStyle)");
edit('color: Colors.white,','color: trailIvory,');
edit('style: TextStyle(color: Colors.black, fontSize: 10),','style: TextStyle(color: trailInk, fontSize: 10),');
edit('      _visibleCells = cells;\n      progress.viewport(cells);\n      await _sync();','      _visibleCells = cells;\n      progress.viewport(cells);\n      await _sync();\n      await _updateSpots();');
fs.writeFileSync(path,file);

