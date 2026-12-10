import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/explore/exploration_grid.dart';

void main() {
  test('local percentage uses a fixed geographic denominator', () {
    expect(localExplorationPercent(0, 0), 0);
    expect(localExplorationPercent(3, 12), 25);
    expect(localExplorationPercent(9, 12), 75);
    expect(localExplorationPercent(15, 12), 100);
  });
}
