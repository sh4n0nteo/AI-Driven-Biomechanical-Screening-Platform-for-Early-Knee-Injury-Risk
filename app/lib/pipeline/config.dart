/// Port of ml/src/aclscreen/config.py: pipeline and LESS constants parsed from
/// shared/pipeline_config.json and shared/less_rules.json (D-006).
///
/// Nothing here defines a value: every number comes from the parsed JSON, and
/// the derived Butterworth values use config.py's formulas. The objects are
/// passed into the pipeline functions explicitly (Python reads module-level
/// PIPELINE / LESS; Dart has no import-time file access on the web).
library;

import 'dart:math' as math;

/// A shared/*.json file is malformed or inconsistent (config.py ConfigError).
class ConfigError implements Exception {
  const ConfigError(this.message);

  final String message;

  @override
  String toString() => 'ConfigError: $message';
}

/// A zero-lag filter runs the same filter forward and backward: two passes
/// by definition (config.py FILTFILT_PASSES).
const filtfiltPasses = 2;

class PipelineConfig {
  PipelineConfig._(this._c);

  factory PipelineConfig.fromJson(Map<String, Object?> json) {
    final constants = json['constants'];
    if (constants is! Map<String, Object?>) throw const ConfigError("missing 'constants' object");
    final cfg = PipelineConfig._(constants);
    if (cfg.butterworthEffectiveOrder % filtfiltPasses != 0) {
      throw const ConfigError('BUTTERWORTH_EFFECTIVE_ORDER must be even (split across filtfilt passes)');
    }
    // Only the extension the Python pipeline uses is ported.
    if (cfg.butterworthPadtype != 'odd') throw const ConfigError("BUTTERWORTH_PADTYPE: only 'odd' is ported");
    return cfg;
  }

  final Map<String, Object?> _c;

  Object _value(String name) {
    final entry = _c[name];
    if (entry is! Map<String, Object?> || !entry.containsKey('value')) {
      throw ConfigError("$name: missing or has no 'value'");
    }
    return entry['value']!;
  }

  int _int(String name) => _value(name) as int;
  double _num(String name) => (_value(name) as num).toDouble();
  List<int> _ints(String name) => (_value(name) as List<Object?>).cast<int>();

  int get targetShortEdgePx => _int('TARGET_SHORT_EDGE_PX');
  double get visibilityGate => _num('VISIBILITY_GATE');
  int get maxGapFrames => _int('MAX_GAP_FRAMES');
  int get butterworthEffectiveOrder => _int('BUTTERWORTH_EFFECTIVE_ORDER');
  double get butterworthCutoffHz => _num('BUTTERWORTH_CUTOFF_HZ');
  String get butterworthPadtype => _value('BUTTERWORTH_PADTYPE') as String;
  int get kfmaxWindowMs => _int('KFMAX_WINDOW_MS');
  List<int> get requiredLandmarks => _ints('REQUIRED_LANDMARKS');
  List<int> get gateLandmarksFrontal => _ints('GATE_LANDMARKS_FRONTAL');
  List<int> get gateLandmarksLateralLeftNear => _ints('GATE_LANDMARKS_LATERAL_LEFT_NEAR');
  List<int> get gateLandmarksLateralRightNear => _ints('GATE_LANDMARKS_LATERAL_RIGHT_NEAR');
  double get icDescentMidpointFraction => _num('IC_DESCENT_MIDPOINT_FRACTION');

  /// D-032: minimum ankle drop of a descent, in leg lengths.
  double get minDescentDropLegFraction => _num('MIN_DESCENT_DROP_LEG_FRACTION');

  /// Order of each pass: the effective order is split across the passes.
  int get butterworthDesignOrder => butterworthEffectiveOrder ~/ filtfiltPasses;

  /// Samples of padding at EACH end: 3 * (per-pass order + 1), scipy's rule.
  int get butterworthPadlen => 3 * (butterworthDesignOrder + 1);

  /// Winter (2009) correction factor C = (2^(1/passes) - 1)^(1 / (2 * order)).
  double get butterworthCorrectionFactor =>
      math.pow(math.pow(2, 1 / filtfiltPasses) - 1, 1 / (2 * butterworthDesignOrder)).toDouble();

  /// Per-pass design cutoff fd = fs / pi * atan(tan(pi * cutoff / fs) / C).
  double butterworthDesignCutoffHzAt(double fsHz) {
    if (fsHz <= 2 * butterworthCutoffHz) {
      throw ArgumentError(
        'fs = $fsHz Hz cannot carry a $butterworthCutoffHz Hz cutoff (must be below Nyquist).',
      );
    }
    final warped = math.tan(math.pi * butterworthCutoffHz / fsHz);
    return fsHz / math.pi * math.atan(warped / butterworthCorrectionFactor);
  }

  /// Per-view gate landmark set (D-009). role 'frontal' | 'lateral' | 'spec';
  /// nearSide 'left' | 'right' = the participant's side facing the lateral camera.
  List<int> gateLandmarks(String role, [String? nearSide]) {
    if (role == 'spec') return requiredLandmarks;
    if (role == 'frontal') return gateLandmarksFrontal;
    if (role == 'lateral' && nearSide == 'left') return gateLandmarksLateralLeftNear;
    if (role == 'lateral' && nearSide == 'right') return gateLandmarksLateralRightNear;
    throw ArgumentError('No gate landmark set for role=$role, nearSide=$nearSide');
  }
}

/// Two-view clip synchronisation constants, parsed from shared/capture_sync.json
/// (D-023; same schema as pipeline_config.json, read by the app only).
class SyncConfig {
  SyncConfig._(this._c);

  factory SyncConfig.fromJson(Object? json) {
    final constants = json is Map<String, Object?> ? json['constants'] : null;
    if (constants is! Map<String, Object?>) throw const ConfigError("missing 'constants' object");
    return SyncConfig._(constants);
  }

  final Map<String, Object?> _c;

  double _num(String name) {
    final entry = _c[name];
    if (entry is! Map<String, Object?> || entry['value'] is! num) {
      throw ConfigError("$name: missing or has no numeric 'value'");
    }
    return (entry['value']! as num).toDouble();
  }

  double get maxLagS => _num('SYNC_MAX_LAG_S');
  double get minOverlapS => _num('SYNC_MIN_OVERLAP_S');
  double get minTrackR => _num('SYNC_MIN_TRACK_R');
  int get minTracks => _num('SYNC_MIN_TRACKS').toInt();
  double get resolvedIqrFrames => _num('SYNC_RESOLVED_IQR_FRAMES');
  double get fpsRelTolerance => _num('SYNC_FPS_REL_TOLERANCE');
  double get aspectRelTolerance => _num('SYNC_ASPECT_REL_TOLERANCE');
  double get poseTargetFps => _num('POSE_TARGET_FPS');

  /// D-034: source frames per analysed frame. 1 at or below POSE_TARGET_FPS;
  /// n when fps / n is POSE_TARGET_FPS (120 -> 2, 240 -> 4); null for any
  /// other rate above it (refused).
  int? decimation(double fps) {
    final target = poseTargetFps;
    if (fps <= target || !differ(fps, target, fpsRelTolerance)) return 1;
    final n = (fps / target).round();
    return differ(fps / n, target, fpsRelTolerance) ? null : n;
  }

  /// True when two rates (or aspect ratios) differ by more than [tolerance]
  /// relative to the larger one.
  static bool differ(double a, double b, double tolerance) => (a - b).abs() / math.max(a, b) > tolerance;

  static SyncConfig? _current;

  /// The constants in force. The app installs them at start-up from the
  /// bundled asset; tests install them from the same file.
  static SyncConfig get current =>
      _current ?? (throw StateError('Sync config not loaded: call SyncConfig.install first'));

  static void install(SyncConfig config) => _current = config;
}

class LessConfig {
  LessConfig._(this.cutoff, this.itemCount, this._items);

  factory LessConfig.fromJson(Map<String, Object?> json) {
    final cutoff = json['cutoff']! as Map<String, Object?>;
    if (cutoff['comparison'] != '>=') {
      throw const ConfigError("LESS cut-off comparison must be '>=' (Padua et al., 2015)");
    }
    final items = (json['items']! as List<Object?>).cast<Map<String, Object?>>();
    final byNumber = {for (final i in items) i['number']! as int: i};
    for (var n = 1; n <= items.length; n++) {
      if (!byNumber.containsKey(n)) throw const ConfigError('less_rules.json items must be numbered 1..n');
    }
    return LessConfig._(cutoff['value']! as int, items.length, byNumber);
  }

  final int cutoff;
  final int itemCount;
  final Map<int, Map<String, Object?>> _items;

  /// Highest possible total: the sum of the items' maxPoints (config.py max_score).
  int get maxScore => _items.values.fold(0, (s, i) => s + (i['maxPoints']! as int));

  /// Threshold `key` of LESS item `item` (numbering = less_rules.json).
  double threshold(int item, String key) {
    final t = (_items[item]!['thresholds']! as Map<String, Object?>)[key];
    if (t is! Map<String, Object?>) throw ConfigError('item $item has no threshold $key');
    return (t['value']! as num).toDouble();
  }

  /// Item 17's rule object (frontalTransverseItems, largeMotionItem).
  Map<String, Object?> rule(int item) => _items[item]!['rule']! as Map<String, Object?>;
}
