import 'package:flutter/foundation.dart';

/// The shared playhead of a result: player, timeline, LESS rows, driver rows
/// and curves all read and move the same frame, so they stay in sync in
/// both directions.
class PlaybackController extends ChangeNotifier {
  PlaybackController({required this.length, required this.fps, int initialFrame = 0})
    : _frame = initialFrame.clamp(0, length - 1);

  final int length;
  final double fps;
  int _frame;
  bool _playing = false;

  int get frame => _frame;
  bool get playing => _playing;
  int get ms => (_frame / fps * 1000).round();

  void seek(int frame) {
    final f = frame.clamp(0, length - 1);
    if (f == _frame) return;
    _frame = f;
    notifyListeners();
  }

  void step(int delta) {
    pause();
    seek(_frame + delta);
  }

  void play() {
    if (_playing) return;
    if (_frame >= length - 1) _frame = 0;
    _playing = true;
    notifyListeners();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    notifyListeners();
  }

  void toggle() => _playing ? pause() : play();

  /// Advances by elapsed wall time; called from the player's ticker.
  void advance(Duration elapsed) {
    if (!_playing) return;
    final next = _frame + (elapsed.inMicroseconds * fps / 1e6).round();
    if (next >= length - 1) {
      _frame = length - 1;
      _playing = false;
    } else {
      _frame = next;
    }
    notifyListeners();
  }
}
