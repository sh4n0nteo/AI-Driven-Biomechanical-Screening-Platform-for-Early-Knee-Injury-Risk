/// Port of ml/src/aclscreen/errors.py.
library;

/// Geometry that has no defined answer (zero-length vector, coincident points).
///
/// Thrown instead of returning NaN, exactly where the Python reference raises
/// it. A trial x view that throws it is excluded with DEGENERATE_GEOMETRY
/// (features/build.dart, as build_features.py).
class DegenerateGeometryError implements Exception {
  const DegenerateGeometryError(this.message);

  final String message;

  @override
  String toString() => 'DegenerateGeometryError: $message';
}
