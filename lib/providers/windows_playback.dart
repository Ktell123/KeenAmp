/// Windows can emit completed for 0 == 0 while opening a source, then
/// repeat completed when the playing flag changes. Consume one real end
/// per ready cycle. A newer selection owns all subsequent async work.
class WindowsPlayback {
  int _request = 0;
  bool _failed = false;
  bool _ready = false;

  int get request => _request;

  int begin() {
    _ready = false;
    _failed = false;
    return ++_request;
  }

  bool current(int request) => request == _request;
  bool active(int request) => current(request) && !_failed;

  void cancel() {
    ++_request;
    _failed = true;
    _ready = false;
  }

  bool fail(int request) {
    if (!active(request)) return false;
    _failed = true;
    return true;
  }

  void ready() => _ready = true;

  bool acceptEnd(Duration? duration, Duration position) {
    if (_failed ||
        !_ready ||
        duration == null ||
        duration <= Duration.zero ||
        position < duration) {
      return false;
    }
    _ready = false;
    return true;
  }
}
