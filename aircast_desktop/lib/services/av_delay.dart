import 'dart:async';
import 'dart:collection';

/// Hold only the earlier stream. Flush on source changes so old frames can
/// never cross a mute, privacy cut or session boundary.
class AvDelay {
  final Queue<Timer> _pending = Queue<Timer>();

  void submit(int milliseconds, void Function() deliver) {
    if (milliseconds <= 0) {
      clear();
      deliver();
      return;
    }
    // At 250 ms we need 13 audio packets or 8 video frames at 30 fps.
    if (_pending.length >= 16) _pending.removeFirst().cancel();
    final age = Stopwatch()..start();
    _pending.add(
      Timer(Duration(milliseconds: milliseconds), () {
        _pending.removeFirst();
        if (age.elapsedMilliseconds <= milliseconds + 100) deliver();
      }),
    );
  }

  void clear() {
    for (final timer in _pending) {
      timer.cancel();
    }
    _pending.clear();
  }
}
