/// The shipped model file is not one this evaluator supports, or an input /
/// output check failed (D-022). Never silently worked around.
class ModelError implements Exception {
  const ModelError(this.message);

  final String message;

  @override
  String toString() => 'ModelError: $message';
}
