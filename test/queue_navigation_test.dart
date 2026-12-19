import 'package:flutter_test/flutter_test.dart';

import 'package:auralis/music/queue_navigation.dart';

void main() {
  test('navigation follows the effective shuffled order', () {
    const order = [2, 0, 3, 1];

    expect(
      QueueNavigation.adjacentIndex(
        order: order,
        currentIndex: 2,
        next: true,
      ),
      0,
    );
    expect(
      QueueNavigation.adjacentIndex(
        order: order,
        currentIndex: 0,
        next: false,
      ),
      2,
    );
    expect(
      QueueNavigation.adjacentIndex(
        order: order,
        currentIndex: 3,
        next: true,
      ),
      1,
    );
  });

  test('invalid shuffle metadata safely falls back to source order', () {
    expect(
      QueueNavigation.effectiveOrder(
        queueLength: 4,
        shuffleEnabled: true,
        shuffleIndices: [3, 1],
      ),
      [0, 1, 2, 3],
    );
    expect(
      QueueNavigation.effectiveOrder(
        queueLength: 3,
        shuffleEnabled: true,
        shuffleIndices: [0, 1, 1],
      ),
      [0, 1, 2],
    );
    expect(
      QueueNavigation.effectiveOrder(
        queueLength: 3,
        shuffleEnabled: true,
        shuffleIndices: [-1, 1, 2],
      ),
      [0, 1, 2],
    );
  });

  test('repeat all wraps next to the first shuffled item', () {
    const order = [2, 0, 3, 1];

    expect(
      QueueNavigation.adjacentIndex(
        order: order,
        currentIndex: 1,
        next: true,
        wrapsQueue: true,
      ),
      2,
    );
    expect(
      QueueNavigation.adjacentIndex(
        order: order,
        currentIndex: 1,
        next: true,
        wrapsQueue: false,
      ),
      isNull,
    );
  });
}
