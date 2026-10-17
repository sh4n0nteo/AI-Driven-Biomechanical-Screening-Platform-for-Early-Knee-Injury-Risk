/// Port of ml/src/aclscreen/kinematics/filtering.py: the zero-lag Butterworth
/// low-pass for landmark trajectories (D-007).
///
/// Every parameter comes from the parsed pipeline_config.json; the edge
/// handling (odd extension, padlen, steady-state zi per pass) is the explicit
/// BUTTERWORTH_PADTYPE spec, implemented in scipy.dart.
library;

import 'dart:typed_data';

import '../config.dart';
import '../scipy.dart';

/// Per-pass (b, a) whose forward-backward application has its -3 dB point at
/// BUTTERWORTH_CUTOFF_HZ for a signal sampled at fsHz.
(Float64List, Float64List) butterworthCoefficients(double fsHz, PipelineConfig cfg) =>
    butter(cfg.butterworthDesignOrder, cfg.butterworthDesignCutoffHzAt(fsHz), fsHz);

/// Filter every column of x (rows = time) with the pipeline's zero-lag
/// Butterworth. Throws ArgumentError (Python: ValueError) if x has NaN or is
/// not longer than padlen.
List<Float64List> lowpassFiltfilt(List<Float64List> x, double fsHz, PipelineConfig cfg) {
  for (final row in x) {
    if (row.any((v) => v.isNaN)) {
      throw ArgumentError('Input contains NaN: gate and fill gaps before filtering (D-007).');
    }
  }
  final padlen = cfg.butterworthPadlen;
  if (x.length <= padlen) {
    throw ArgumentError(
      'Signal has ${x.length} samples along axis 0; the filter needs more than padlen = $padlen.',
    );
  }
  final (b, a) = butterworthCoefficients(fsHz, cfg);
  final cols = x[0].length;
  final out = List.generate(x.length, (_) => Float64List(cols));
  final col = Float64List(x.length);
  for (var c = 0; c < cols; c++) {
    for (var i = 0; i < x.length; i++) {
      col[i] = x[i][c];
    }
    final y = filtfilt(b, a, col, padlen);
    for (var i = 0; i < x.length; i++) {
      out[i][c] = y[i];
    }
  }
  return out;
}
