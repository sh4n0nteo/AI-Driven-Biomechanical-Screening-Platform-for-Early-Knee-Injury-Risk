/// M3: landing event detection.
library;

import 'kinematics.dart';
import 'pose.dart';
import 'screening_config.dart';

/// Initial contact (IC) and peak knee flexion (KFmax) for one leg.
class SideEvents {
  const SideEvents({required this.icFrame, required this.kfmaxFrame});

  final int icFrame;
  final int kfmaxFrame;
}

class LandingEvents {
  const LandingEvents({required SideEvents this._left, required SideEvents this._right, required this.fps})
    : _ic = null,
      _kfmax = null;

  /// The real pipeline's landing phase (trial IC, trial KFmax) as the port
  /// computed it (D-014 §7). A leg may have no events of its own (D-021 #8),
  /// so per-leg events are not carried.
  const LandingEvents.trial({required int icFrame, required int kfmaxFrame, required this.fps})
    : _left = null,
      _right = null,
      _ic = icFrame,
      _kfmax = kfmaxFrame;

  final SideEvents? _left;
  final SideEvents? _right;
  final double fps;
  final int? _ic;
  final int? _kfmax;

  /// Per-leg events: demo (domain) detection only.
  bool get hasSides => _left != null;
  SideEvents get left => _left ?? (throw StateError('the real pipeline carries trial events only'));
  SideEvents get right => _right ?? (throw StateError('the real pipeline carries trial events only'));

  SideEvents of(Side side) => side == Side.left ? left : right;

  /// First foot contact; the LESS "initial contact" frame.
  int get icFrame => _ic ?? (left.icFrame < right.icFrame ? left.icFrame : right.icFrame);

  /// Later of the two legs' peak flexion frames; the LESS "maximum knee
  /// flexion" frame.
  int get kfmaxFrame => _kfmax ?? (left.kfmaxFrame > right.kfmaxFrame ? left.kfmaxFrame : right.kfmaxFrame);
}

/// Finds IC and KFmax for each leg, or null when no drop landing is found.
///
/// IC: the first frame the foot's lowest point (heel or toe, whichever is
/// lower) reaches ground level (its lowest image position, within
/// [groundToleranceFraction]) after having been at least
/// [minDropHeightFraction] above it, i.e. after coming off the box. Using
/// the lowest foot point, not the ankle, catches a toe-first contact on the
/// frame it happens rather than when the heel comes down.
/// KFmax: the frame of greatest knee flexion within [kfmaxSearchSeconds]
/// after IC.
LandingEvents? detectLandingEvents(PoseData pose, KinematicSeries kinematics) {
  final s = pose.frontal;
  final tolerance = groundToleranceFraction * s.imageHeight;
  final dropHeight = minDropHeightFraction * s.imageHeight;
  final window = (kfmaxSearchSeconds * s.fps).round();

  SideEvents? detect(Side side) {
    // Image y grows downward, so the lowest foot point has the largest y.
    final y = [
      for (var f = 0; f < s.length; f++)
        s.px(f, side.heel).y > s.px(f, side.footIndex).y ? s.px(f, side.heel).y : s.px(f, side.footIndex).y,
    ];
    final ground = y.reduce((a, b) => a > b ? a : b);
    var wasElevated = false;
    for (var f = 0; f < y.length; f++) {
      if (ground - y[f] >= dropHeight) wasElevated = true;
      if (wasElevated && ground - y[f] <= tolerance) {
        final flexion = kinematics.kneeSeries(side);
        var peak = f;
        final end = (f + window).clamp(0, s.length - 1);
        for (var g = f; g <= end; g++) {
          if (flexion[g] > flexion[peak]) peak = g;
        }
        return SideEvents(icFrame: f, kfmaxFrame: peak);
      }
    }
    return null;
  }

  final left = detect(Side.left);
  final right = detect(Side.right);
  if (left == null || right == null) return null;
  return LandingEvents(left: left, right: right, fps: s.fps);
}
