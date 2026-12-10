import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  });
  final String userId;
  final bool visible;
  final SupabaseClient? client;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with WidgetsBindingObserver {
  late final WalkSession _walk;
  ExplorationProgress? _progress;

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
    if (mounted) await _progress?.open();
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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => ListenableBuilder(
      listenable: Listenable.merge([_walk, _progress]),
      builder: (context, _) {
        final status = _walk.status;
        final progress = _progress;
        final enabled = !_walk.restoring && !_walk.busy;
        final mapSupported =
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS);
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
          children: [
            if (mapSupported)
              SizedBox(
                height: math.max(200, bounds.maxHeight * 0.55),
                child: ExploreMap(
                  current: _walk.current,
                  segments: _walk.segments,
                  progress: progress,
                  locate: _walk.locate,
                  canLocate:
                      enabled &&
                      !_walk.simulated &&
                      status != WalkStatus.walking,
                ),
              ),
            const SizedBox(height: 12),
            Text(switch (status) {
              WalkStatus.idle => 'Explore on foot',
              WalkStatus.walking => 'Recording walk',
              WalkStatus.paused => 'Walk paused',
              WalkStatus.finished => 'Walk summary',
            }, style: Theme.of(context).textTheme.titleLarge),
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
  );

  static String _formatTime(Duration duration) {
    final minutes = duration.inMinutes.toString();
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  static String _area(Object? value) => '${((value as num?) ?? 0).round()} m²';
}
