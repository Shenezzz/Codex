import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/explore/explore_screen.dart';
import 'package:steplore/explore/trail_markers.dart';
import 'package:steplore/explore/trail_spot.dart';

void main() {
  testWidgets('shows first and returning greetings with a dismiss action', (tester) async {
    Future<void> open(bool first) => tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ExploreScreen(
        key: ValueKey(first), userId: 'test', visible: true, firstVisit: first,
      )),
    ));
    await open(true);
    expect(find.text('Welcome to StepLore!'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss welcome'));
    await tester.pump();
    expect(find.text('Welcome to StepLore!'), findsNothing);
    await open(false);
    expect(find.text('Welcome back, explorer!'), findsOneWidget);
  }, variant: TargetPlatformVariant({TargetPlatform.linux}));

  test('public tile points yield named and categorized trail spots', () {
    final feature = {
      'geometry': {'type': 'Point', 'coordinates': [76.3, 9.98]},
      'properties': {'name': 'Corner Café', 'class': 'cafe', 'rank': 4},
    };
    final spot = TrailSpot.fromFeature(feature)!;
    expect(spot.marker, TrailMarker.food);
    expect(spot.toFeature()['properties'], {
      'name': 'Corner Café', 'icon': 'trail-food', 'category': 'Food and drink',
    });
    expect(TrailSpot.fromFeature({
      ...feature, 'properties': {'class': 'cafe'},
    }), isNull);
  });
}
