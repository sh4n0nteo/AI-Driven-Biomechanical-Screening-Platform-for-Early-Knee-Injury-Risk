import 'clip_source.dart';

class _StubClipSource implements ClipSource {
  @override
  Future<PickedClip?> pick() async => null;

  @override
  Stream<PickedClip> get drops => const Stream.empty();

  @override
  Stream<bool> get dragActive => const Stream.empty();

  @override
  void dispose() {}
}

ClipSource createClipSource() => _StubClipSource();
