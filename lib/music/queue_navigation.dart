class QueueNavigation {
  const QueueNavigation._();

  static List<int> effectiveOrder({
    required int queueLength,
    required bool shuffleEnabled,
    required List<int> shuffleIndices,
  }) {
    final sourceOrder = List<int>.generate(queueLength, (index) => index);
    if (!shuffleEnabled || shuffleIndices.length != queueLength) {
      return sourceOrder;
    }

    final seen = <int>{};
    for (final index in shuffleIndices) {
      if (index < 0 || index >= queueLength || !seen.add(index)) {
        return sourceOrder;
      }
    }
    return List<int>.unmodifiable(shuffleIndices);
  }

  static int? adjacentIndex({
    required List<int> order,
    required int currentIndex,
    required bool next,
    bool wrapsQueue = false,
  }) {
    final currentOrderIndex = order.indexOf(currentIndex);
    if (currentOrderIndex < 0) return null;

    if (!next) {
      return currentOrderIndex > 0 ? order[currentOrderIndex - 1] : null;
    }

    final nextOrderIndex = currentOrderIndex + 1;
    if (nextOrderIndex < order.length) return order[nextOrderIndex];
    return wrapsQueue && order.isNotEmpty ? order.first : null;
  }
}
