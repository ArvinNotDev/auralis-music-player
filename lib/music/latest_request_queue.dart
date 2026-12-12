/// Serializes audio-source mutations and drops queued requests superseded
/// by a newer user selection.
class LatestRequestQueue {
  Future<void> _tail = Future<void>.value();
  int _revision = 0;

  int get revision => _revision;

  bool isCurrent(int revision) => revision == _revision;

  Future<void> waitForIdle() => _tail.catchError((Object _) {});

  Future<void> enqueue(
    Future<void> Function(int revision) operation, {
    void Function(int revision)? onRequested,
  }) {
    final revision = ++_revision;
    onRequested?.call(revision);

    final next = _tail.catchError((Object _) {}).then((_) async {
      if (!isCurrent(revision)) return;
      await operation(revision);
    });
    _tail = next;
    return next;
  }
}
