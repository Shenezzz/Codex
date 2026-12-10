import fs from 'node:fs';
const read = (name) => fs.readFileSync(name, 'utf8').replace(/^\uFEFF/, '').replaceAll('\r\n','\n');
const write = (name, data) => fs.writeFileSync(name, data);
const edit = (name, from, to) => {
  const input=read(name);
  if (!input.includes(from)) throw Error(name + ': ' + from);
  write(name, input.replace(from,to));
};
edit('main.dart',"import 'config.dart';","import 'config.dart';\nimport 'trail_theme.dart';");
edit('main.dart','ThemeData(colorSchemeSeed: const Color(0xff235847))','trailTheme()');
edit('trail_illustration.dart',"const trailInk = Color(0xff233e30);","import '../trail_theme.dart';");
edit('login_screen.dart',"import 'trail_illustration.dart';","import '../trail_theme.dart';\nimport 'trail_illustration.dart';");
for(const [old, value] of [['const Color(0xfff4efd9)','trailPaper'],['const Color(0xfffffdf4)','trailIvory']]) edit('login_screen.dart', old,value);

edit('location.dart','  Future<LocationProblem?> authorize() async {',`  Future<bool> alreadyAuthorized() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<LocationProblem?> authorize() async {`);
edit('walk_session.dart','  Future<void> locate() async {',`  Future<void> locateIfAuthorized() async {
    try {
      if (await _location.alreadyAuthorized()) await locate(requestPermission: false);
    } catch (_) {
      // The map remains browsable if the device cannot report permission.
    }
  }

  Future<void> locate({bool requestPermission = true}) async {`);
edit('walk_session.dart','final problem = await _location.authorize();\n      if (generation',`final problem = await (requestPermission
          ? _location.authorize()
          : Future<LocationProblem?>.value(null));
      if (generation`);
edit('widget_test.dart',"        expect(find.widgetWithText(AppBar, label), findsOneWidget);",`        if (label == 'Explore') {
          expect(find.text('Explore on foot'), findsOneWidget);
        } else {
          expect(find.widgetWithText(AppBar, label), findsOneWidget);
        }`);
const screen=read('explore_screen.dart');
const detailStart=screen.indexOf("            if (_walk.simulated)");
const detailEnd=screen.indexOf('          ],\n        );\n      },',detailStart);
const details=screen.slice(detailStart, detailEnd);
write('explore_screen.dart',screen.slice(0,screen.indexOf('  @override\n  Widget build')).replace("import 'dart:math' as math;\n",'').replace("import 'exploration_api.dart';","import '../trail_theme.dart';\nimport 'exploration_api.dart';").replace('    this.client,','    this.client,\n    this.firstVisit,').replace('  final bool visible;','  final bool visible;\n  final bool? firstVisit;').replace('  ExplorationProgress? _progress;',`  ExplorationProgress? _progress;
  bool _welcomeDismissed = false;
  int _cameraRequest = 0;

  bool get _mapSupported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
       defaultTargetPlatform == TargetPlatform.iOS);
  Listenable get _updates => Listenable.merge([_walk, _progress]);`).replace('    if (mounted) await _progress?.open();', `    if (!mounted) return;
    if (_mapSupported && widget.visible) unawaited(_walk.locateIfAuthorized());
    await _progress?.open();`)
+`  Future<void> _locate() async {
    setState(() => _cameraRequest++);
    if (_walk.status != WalkStatus.walking && !_walk.simulated) {
      await _walk.locate();
    }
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
${details}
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

`+screen.slice(screen.indexOf('  static String _formatTime')));

