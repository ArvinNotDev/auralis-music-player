import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:auralis/music/latest_request_queue.dart';

void main() {
  test('only the latest queued request runs after an active request', () async {
    final queue = LatestRequestQueue();
    final started = Completer<void>();
    final release = Completer<void>();
    final events = <String>[];

    final first = queue.enqueue((revision) async {
      events.add('first started');
      started.complete();
      await release.future;
      if (queue.isCurrent(revision)) events.add('first completed');
    });
    await started.future;

    final second = queue.enqueue((_) async => events.add('second'));
    final third = queue.enqueue((_) async => events.add('third'));

    release.complete();
    await Future.wait([first, second, third]);

    expect(events, ['first started', 'third']);
  });

  test('a failed request does not block the next selection', () async {
    final queue = LatestRequestQueue();
    final started = Completer<void>();
    final release = Completer<void>();
    var nextRan = false;

    final failed = queue.enqueue((_) async {
      started.complete();
      await release.future;
      throw StateError('source failure');
    });
    await started.future;

    final next = queue.enqueue((_) async {
      nextRan = true;
    });
    release.complete();

    await expectLater(failed, throwsStateError);
    await next;
    expect(nextRan, isTrue);
  });

  test('onRequested updates the logical selection immediately', () async {
    final queue = LatestRequestQueue();
    var requestedRevision = 0;
    var operationRan = false;

    final operation = queue.enqueue(
      (_) async {
        operationRan = true;
      },
      onRequested: (revision) => requestedRevision = revision,
    );

    expect(requestedRevision, 1);
    expect(operationRan, isFalse);
    await operation;
    expect(operationRan, isTrue);
  });
}
