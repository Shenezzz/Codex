import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../trail_theme.dart';
import 'distance.dart';
import 'exploration_progress.dart';
import 'trail_map_style.dart';
import 'trail_markers.dart';
import 'trail_spot.dart';

class ExploreMap extends StatefulWidget {
  const ExploreMap({
    super.key,
    required this.segments,
    required this.current,
    required this.centerRequest,
    this.progress,
  });

  final List<List<GpsFix>> segments;
  final GpsFix? current;
  final int centerRequest;
  final ExplorationProgress? progress;

  @override
  State<ExploreMap> createState() => _ExploreMapState();
}

class _ExploreMapState extends State<ExploreMap> {
  static const _style = String.fromEnvironment(
    'MAP_STYLE_URL',
    defaultValue: libertyMapStyle,
  );
  static const _usesTrailStyle = _style == '' || _style == libertyMapStyle;
  static const _route = 'steplore-route';
  static const _spots = 'steplore-local-spots';
  Set<String> _drawnSpots = {};
  bool _readingSpots = false;
  static const _location = 'steplore-location';
  static const _fog = 'steplore-fog';
  static const _pending = 'steplore-pending';
  Set<String> _visibleCells = {};
  Set<String>? _drawnFog;
  Set<String>? _drawnPending;
  int _viewportGeneration = 0;
  MapLibreMapController? _map;
  Timer? _timeout;
  bool _ready = false;
  bool _failed = false;
  bool _syncing = false;
  bool _dirty = false;
  bool _center = true;
  bool _centeredOnSavedRoute = false;
  bool _centeredOnRegion = false;
  int? _viewportResolution;
  int _attempt = 0;
  GpsFix? _drawnFix;
  GpsFix? _drawnEnd;

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ExploreMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.centerRequest != oldWidget.centerRequest) _center = true;
    if (widget.progress?.resolution != _viewportResolution && _ready) {
      unawaited(_viewport());
    }
    unawaited(_sync());
  }

  void _created(MapLibreMapController map) {
    if (!mounted) return;
    _map = map;
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 20), () {
      if (mounted && !_ready) setState(() => _failed = true);
    });
  }

  Future<void> _load() async {
    final map = _map;
    if (map == null || _ready) return;
    try {
      for (final layer in [_fog, _pending]) {
        await map.addGeoJsonSource(layer, _collection([]));
        await map.addFillLayer(
          layer,
          layer,
          FillLayerProperties(
            fillColor: layer == _fog ? '#2a4840' : '#789c56',
            fillOpacity: layer == _fog ? 0.31 : 0.24,
            fillAntialias: true,
          ),
          belowLayerId: _usesTrailStyle ? 'street-label' : null,
          enableInteraction: false,
        );
      }
      await map.addGeoJsonSource(_route, _collection([]));
      await map.addLineLayer(
        _route,
        _route,
        const LineLayerProperties(
          lineColor: '#c1684e',
          lineWidth: 5,
          lineJoin: 'round',
          lineCap: 'round',
        ),
        enableInteraction: false,
      );
      for (final marker in TrailMarker.values) {
        if (!_usesTrailStyle && marker != TrailMarker.explorer) continue;
        final image = await drawTrailMarker(marker);
        if (!mounted || _map != map) return;
        await map.addImage('trail-${marker.name}', image);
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
      if (!mounted || _map != map) return;
      await map.setPadding(top: MediaQuery.paddingOf(context).top + 28, bottom: 73);
      if (!mounted || _map != map) return;
      _timeout?.cancel();
      setState(() {
        _failed = false;
        _ready = true;
      });
      await _viewport();
      await _sync();
    } catch (_) {
      if (mounted && _map == map) setState(() => _failed = true);
    }
  }

  Future<void> _viewport() async {
    final map = _map;
    final progress = widget.progress;
    final camera = map?.cameraPosition;
    final generation = ++_viewportGeneration;
    if (map == null || progress == null || camera == null) return;
    try {
      final cells = <String>{};
      final target = camera.target;
      final resolution = progress.resolution;
      _viewportResolution = resolution;
      if (camera.zoom >= 15 + (resolution - 11) * 1.4) {
        final bounds = await map.getVisibleRegion();
        if (!mounted || _map != map || generation != _viewportGeneration) {
          return;
        }
        final grid = progress.grid;
        final padding = 0.001 * (resolution <= 11 ? 1.0 : 0.35);
        final west = bounds.southwest.longitude;
        final east = bounds.northeast.longitude;
        for (final id in grid.disk(
          grid.cell(target.latitude, target.longitude, resolution),
          14,
        )) {
          final center = grid.center(id);
          final insideLongitude = west <= east
              ? center.lon >= west - padding && center.lon <= east + padding
              : center.lon >= west - padding || center.lon <= east + padding;
          if (insideLongitude &&
              center.lat >= bounds.southwest.latitude - padding &&
              center.lat <= bounds.northeast.latitude + padding) {
            cells.add(id);
          }
        }
      }
      _visibleCells = cells;
      progress.viewport(cells);
      await _sync();
      await _updateSpots();
    } catch (_) {
      // A transient camera query failure must leave the navigable map usable.
    }
  }

  Future<void> _sync() async {
    final map = _map;
    if (map == null || !_ready || _failed) return;
    if (_syncing) {
      _dirty = true;
      return;
    }
    final animationsEnabled = !MediaQuery.disableAnimationsOf(context);
    _syncing = true;
    try {
      do {
        _dirty = false;
        final progress = widget.progress;
        if (progress != null) {
          final preview = {...progress.pending, ...progress.starterPreview};
          final pending = _visibleCells.intersection(preview);
          final fog = progress.hasRegion
              ? _visibleCells
                    .where(
                      (id) =>
                          !preview.contains(id) &&
                          !progress.confirmed.containsKey(id),
                    )
                    .toSet()
              : <String>{};
          final longitude = map.cameraPosition?.target.longitude ?? 0;
          if (!setEquals(_drawnFog, fog)) {
            await map.setGeoJsonSource(
              _fog,
              _collection([
                if (fog.isNotEmpty)
                  _feature(
                    'MultiPolygon',
                    progress.grid.polygons(fog, longitude),
                  ),
              ]),
            );
            if (!mounted || _map != map) return;
            _drawnFog = fog;
            unawaited(_updateSpots());
          }
          if (!setEquals(_drawnPending, pending)) {
            final animate =
                animationsEnabled &&
                pending.difference(_drawnPending ?? const {}).isNotEmpty;
            if (animate) {
              await map.setLayerProperties(
                _pending,
                const FillLayerProperties(fillOpacity: 0.42),
              );
            }
            await map.setGeoJsonSource(
              _pending,
              _collection([
                if (pending.isNotEmpty)
                  _feature(
                    'MultiPolygon',
                    progress.grid.polygons(pending, longitude),
                  ),
              ]),
            );
            if (!mounted || _map != map) return;
            _drawnPending = pending;
            if (animate) unawaited(_fadeReveal(map, pending));
          }
        }
        final current = widget.current;
        final segments = widget.segments;
        final end = segments.isEmpty ? null : segments.last.last;
        final regionCenter = progress?.regionCenter;
        if (_center &&
            !_centeredOnRegion &&
            current == null &&
            end == null &&
            regionCenter != null &&
            progress != null) {
          _centeredOnRegion = true;
          final point = progress.grid.center(regionCenter);
          await map.moveCamera(
            CameraUpdate.newLatLngZoom(
              LatLng(point.lat, point.lon),
              16 + (progress.resolution - 11) * 1.4,
            ),
          );
        }
        if (_drawnEnd != end) {
          await map.setGeoJsonSource(
            _route,
            _collection([
              for (final segment in segments)
                if (segment.length > 1)
                  _feature('LineString', [
                    for (final fix in segment) _coordinates(fix),
                  ]),
            ]),
          );
          if (!mounted || _map != map) return;
          _drawnEnd = end;
        }
        if (_center &&
            current == null &&
            end != null &&
            !_centeredOnSavedRoute &&
            mounted &&
            _map == map) {
          _centeredOnSavedRoute = true;
          await map.moveCamera(
            CameraUpdate.newLatLngZoom(LatLng(end.latitude, end.longitude), 16),
          );
        }
        if (_drawnFix != current) {
          await map.setGeoJsonSource(
            _location,
            _collection([
              if (current != null) _feature('Point', _coordinates(current)),
            ]),
          );
          if (!mounted || _map != map) return;
          _drawnFix = current;
        }
        if (_center && current != null && mounted && _map == map) {
          _center = false;
          await map.moveCamera(
            CameraUpdate.newLatLngZoom(
              LatLng(current.latitude, current.longitude),
              16 + ((widget.progress?.resolution ?? 11) - 11) * 1.4,
            ),
          );
        }
      } while (_dirty && mounted && _map == map);
    } catch (_) {
      if (mounted && _map == map) setState(() => _failed = true);
    } finally {
      _syncing = false;
      if (_dirty && mounted && _map != map) unawaited(_sync());
    }
  }

  Future<void> _updateSpots() async {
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

  Future<void> _fadeReveal(
    MapLibreMapController map,
    Set<String> pending,
  ) async {
    try {
      for (final opacity in [0.36, 0.30, 0.24]) {
        await Future<void>.delayed(const Duration(milliseconds: 65));
        if (!mounted || _map != map || _drawnPending != pending) return;
        await map.setLayerProperties(
          _pending,
          FillLayerProperties(fillOpacity: opacity),
        );
      }
    } catch (_) {
      // A camera or style change can interrupt the short highlight.
    }
  }

  void _retry() => setState(() {
    _timeout?.cancel();
    _attempt++;
    _map = null;
    _ready = _failed = false;
    _center = true;
    _centeredOnSavedRoute = false;
    _centeredOnRegion = false;
    _drawnFix = _drawnEnd = null;
    _drawnFog = _drawnPending = null;
    _visibleCells = {};
    _drawnSpots = {};
    _viewportGeneration++;
  });

  static Map<String, dynamic> _collection(List<Map<String, Object>> features) =>
      {'type': 'FeatureCollection', 'features': features};

  static Map<String, Object> _feature(String type, Object coordinates) => {
    'type': 'Feature',
    'geometry': {'type': type, 'coordinates': coordinates},
    'properties': <String, Object>{},
  };

  static List<double> _coordinates(GpsFix fix) => [fix.longitude, fix.latitude];

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      MapLibreMap(
        key: ValueKey(_attempt),
        styleString: _usesTrailStyle ? trailMapStyle : _style,
        compassEnabled: false,
        initialCameraPosition: const CameraPosition(
          target: LatLng(0, 0),
          zoom: 1,
        ),
        onMapCreated: _created,
        onStyleLoadedCallback: _load,
        trackCameraPosition: true,
        onCameraIdle: _viewport,
        onMapIdle: _updateSpots,
        onMapClick: _openSpot,
      ),
      if (!_ready || _failed)
        Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _failed
                  ? TextButton(
                      onPressed: _retry,
                      child: const Text('Map unavailable. Retry'),
                    )
                  : const Text('Loading map…'),
            ),
          ),
        ),
      if (_usesTrailStyle)
        const Positioned(
          left: 4,
          bottom: 4,
          child: ColoredBox(
            color: trailIvory,
            child: Padding(
              padding: EdgeInsets.all(3),
              child: Text(
                'OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors',
                style: TextStyle(color: trailInk, fontSize: 10),
              ),
            ),
          ),
        ),
    ],
  );
}
