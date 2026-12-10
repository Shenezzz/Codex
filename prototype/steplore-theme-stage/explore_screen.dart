import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../trail_theme.dart';
import 'exploration_api.dart';
import 'exploration_grid.dart';
import 'exploration_progress.dart';
import 'explore_map.dart';
import 'session_store.dart';
import 'walk_session.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.userId,
    required this.visible,
    this.client,
    this.firstVisit,
  });
  final String userId;
  final bool visible;
  final bool? firstVisit;
  final SupabaseClient? client;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with WidgetsBindingObserver {
  late final WalkSession _walk;
  ExplorationProgress? _progress;
  bool _welcomeDismissed = false;
  int _cameraRequest = 0;

  bool get _mapSupported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
       defaultTargetPlatform == TargetPlatform.iOS);
  Listenable get _updates => Listenable.merge([_walk, _progress]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _walk = WalkSession(SessionStore(widget.userId));
    if (widget.client case final client?) {
      _progress = ExplorationProgress(
        ExplorationApi(client, widget.userId),
        SessionStore(widget.userId, kind: 'exploration'),
        _walk,
      );
    }
    unawaited(_restore());
  }

  Future<void> _restore() async {
    await _walk.restore();
    if (!mounted) return;
    if (_mapSupported && widget.visible) unawaited(_walk.locateIfAuthorized());
    await _progress?.open();
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible && oldWidget.visible) {
      _walk.pause('Explore was closed. Resume when ready.');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_progress?.sync());
    // The platform permission dialog can temporarily make the app inactive.
    if (state != AppLifecycleState.resumed &&
        (state != AppLifecycleState.inactive ||
            _walk.status == WalkStatus.walking)) {
      _walk.pause('StepLore left the foreground. Resume when ready.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress?.dispose();
    _walk.dispose();
    super.dispose();
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this walk?'),
        content: const Text(
          'This deletes the route and summary saved on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep walk'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) _walk.discard();
  }

  Future<void> _locate() async {

    if (_walk.status != WalkStatus.walking && !_walk.simulated) {
      await _walk.locate();
    }
    if (mounted) setState(() => _cameraRequest++);
  }

  void _details() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: .68,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: _updates,
          builder: (context, _) {
            final status = _walk.status;
            final progress = _progress;
            final enabled = !_walk.restoring && !_walk.busy;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                Text(_walkTitle, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
            if (_walk.simulated) const Text('SIMULATION — preview only.'),
            if (status == WalkStatus.idle)
              const Text(
                'Keep Explore open with the screen unlocked while recording.',
              ),
            if (status != WalkStatus.idle)
              Text(
                '${_walk.distance.round()} m  ·  ${_formatTime(_walk.elapsed)} active',
              ),
            if (progress != null) ...[
              if (progress.totals.isNotEmpty) ...[
                Text(
                  '${progress.totals['visited']} confirmed cells · '
                  '${_area(progress.totals['area'])} · '
                  '${(progress.totals['distance'] as num).round()} m validated',
                ),
                if ((progress.totals['localSize'] as int) > 0)
                  Text(
                    '${localExplorationPercent(progress.totals['localVisited'] as int, progress.totals['localSize'] as int).toStringAsFixed(1)}% of starter locality',
                  ),
              ],
              if (!_walk.simulated && progress.pending.isNotEmpty)
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 250),
                  child: Text(
                    '${progress.pending.length} pending cells · ${_area(progress.grid.area(progress.pending))}',
                    key: ValueKey(progress.pending.length),
                  ),
                ),
              if (progress.starterPreview.isNotEmpty)
                const Text('Starter area pending confirmation'),
              if (_walk.receipt case final receipt?)
                Text(
                  '${(receipt['newCells'] as List).length} newly explored cells · ${_area(receipt['newArea'])}',
                ),
              if (progress.error case final error?) Text(error),
              if (progress.syncing)
                const Text('Synchronizing exploration…')
              else if (progress.error != null)
                TextButton(
                  onPressed: progress.sync,
                  child: const Text('Retry sync'),
                ),
            ],
            if (_walk.current case final fix?)
              Text('Last GPS fix · ±${fix.accuracy.round()} m'),
            if (_walk.restoring) const Text('Checking for a saved walk…'),
            if (_walk.message case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            if (_walk.storageFailed)
              const Text(
                'Local saving is unavailable. Keep StepLore open to retain this walk.',
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (status == WalkStatus.idle || status == WalkStatus.paused)
                  FilledButton(
                    onPressed: enabled ? () => _walk.start() : null,
                    child: Text(
                      status == WalkStatus.idle ? 'Start walk' : 'Resume',
                    ),
                  ),
                if (status == WalkStatus.walking)
                  FilledButton(
                    onPressed: _walk.pause,
                    child: const Text('Pause'),
                  ),
                if (status == WalkStatus.walking || status == WalkStatus.paused)
                  OutlinedButton(
                    onPressed: enabled ? _walk.finish : null,
                    child: const Text('Stop walk'),
                  ),
                if (status == WalkStatus.finished ||
                    status == WalkStatus.paused)
                  TextButton(
                    onPressed: enabled && progress?.syncing != true
                        ? _confirmDiscard
                        : null,
                    child: const Text('Discard walk'),
                  ),
                if (kDebugMode && status == WalkStatus.idle)
                  TextButton(
                    onPressed: enabled
                        ? () => _walk.start(simulation: true)
                        : null,
                    child: const Text('Simulate walk (debug)'),
                  ),
              ],
            ),

              ],
            );
          },
        ),
      ),
    ),
  );

  String get _walkTitle => switch (_walk.status) {
    WalkStatus.idle => 'Explore on foot',
    WalkStatus.walking => 'Recording walk',
    WalkStatus.paused => 'Walk paused',
    WalkStatus.finished => 'Walk summary',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _updates,
    builder: (context, _) {
      final status = _walk.status;
      final enabled = !_walk.restoring && !_walk.busy;
      final canLocate = _mapSupported && enabled && !_walk.simulated &&
          (status != WalkStatus.walking || _walk.current != null);
      final showWelcome = !_welcomeDismissed && widget.firstVisit != null;
      return Stack(
        fit: StackFit.expand,
        children: [
          if (_mapSupported)
            ExploreMap(
              current: _walk.current,
              segments: _walk.segments,
              progress: _progress,
              centerRequest: _cameraRequest,
            )
          else
            const ColoredBox(color: trailLeaf),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 470),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showWelcome)
                        TrailPanel(
                          padding: const EdgeInsets.fromLTRB(13, 9, 4, 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 7, right: 9),
                                child: Icon(Icons.explore_rounded, color: trailInk),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(widget.firstVisit! ? 'Welcome to StepLore!' : 'Welcome back, explorer!',
                                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
                                    ),
                                    Text(widget.firstVisit!
                                        ? 'Your first trail starts close to home.'
                                        : 'Ready to discover somewhere new?'),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Dismiss welcome',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() => _welcomeDismissed = true),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                        ),
                      if (_mapSupported && _walk.current == null &&
                          _walk.message == null && canLocate)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 9),
                            child: FilledButton.tonalIcon(
                              onPressed: _locate,
                              icon: const Icon(Icons.my_location_rounded),
                              label: const Text('Find my location'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 14, right: 14, bottom: 24,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 470),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_mapSupported && (_walk.current != null || _walk.message != null))
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: IconButton.filled(
                            tooltip: 'Center on my location',
                            style: IconButton.styleFrom(
                              backgroundColor: trailIvory, foregroundColor: trailInk,
                              side: const BorderSide(color: trailInk, width: 2),
                            ),
                            onPressed: canLocate ? _locate : null,
                            icon: const Icon(Icons.my_location_rounded),
                          ),
                        ),
                      ),
                    TrailPanel(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_walk.message case final message?)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Semantics(liveRegion: true, child: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis)),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(_walkTitle, maxLines: 2,
                                  style: const TextStyle(fontWeight: FontWeight.w900)),
                              ),
                              IconButton(
                                tooltip: 'Walk details',
                                onPressed: _details,
                                icon: const Icon(Icons.receipt_long_rounded),
                              ),
                              if (status != WalkStatus.finished)
                                FilledButton(
                                  onPressed: !enabled ? null : status == WalkStatus.walking
                                      ? _walk.pause : () => _walk.start(),
                                  child: Text(switch (status) {
                                    WalkStatus.idle => 'Start walk',
                                    WalkStatus.walking => 'Pause',
                                    _ => 'Resume',
                                  }),
                                )
                              else
                                FilledButton(onPressed: _details, child: const Text('Review')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  static String _formatTime(Duration duration) {
    final minutes = duration.inMinutes.toString();
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  static String _area(Object? value) => '${((value as num?) ?? 0).round()} m²';
}

