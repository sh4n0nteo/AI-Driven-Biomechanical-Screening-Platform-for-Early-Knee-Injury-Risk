/// M3: the landing phase the pipeline found.
library;

/// Initial contact (earlier foot) and peak knee flexion (later leg), the frames
/// the LESS items are judged at, as the port computed them (D-014 §7).
class LandingEvents {
  const LandingEvents({required this.icFrame, required this.kfmaxFrame, required this.fps});

  /// First foot contact; the LESS "initial contact" frame.
  final int icFrame;

  /// The LESS "maximum knee flexion" frame.
  final int kfmaxFrame;
  final double fps;
}
