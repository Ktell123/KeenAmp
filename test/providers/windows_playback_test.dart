import 'package:flutter_test/flutter_test.dart';
import 'package:musly/providers/windows_playback.dart';

void main() {
  const end = Duration(seconds: 120);
  late WindowsPlayback playback;
  setUp(() => playback = WindowsPlayback());

  test('zero or unknown duration and early completion keep the track', () {
    playback.ready();
    expect(playback.acceptEnd(Duration.zero, Duration.zero), isFalse);
    expect(playback.acceptEnd(null, Duration.zero), isFalse);
    expect(playback.acceptEnd(end, const Duration(seconds: 1)), isFalse);
    expect(playback.acceptEnd(end, end), isTrue);
  });

  test('each track advances once even if completed fires twice', () {
    for (var i = 0; i < 24000; i++) {
      playback.begin();
      expect(playback.acceptEnd(end, end), isFalse);
      playback.ready();
      expect(playback.acceptEnd(end, end), isTrue);
      expect(playback.acceptEnd(end, end), isFalse);
    }
  });

  test('a delayed failure cannot interrupt a new selection', () {
    final old = playback.begin();
    final next = playback.begin();
    expect(playback.active(old), isFalse);
    expect(playback.fail(old), isFalse);
    expect(playback.active(next), isTrue);
    playback.cancel();
    expect(playback.active(next), isFalse);
  });

  test('failure reports once and cannot advance until a retry', () {
    final request = playback.begin();
    playback.ready();
    expect(playback.fail(request), isTrue);
    expect(playback.fail(request), isFalse);
    expect(playback.acceptEnd(end, end), isFalse);
    playback.begin();
    playback.ready();
    expect(playback.acceptEnd(end, end), isTrue);
  });
}
