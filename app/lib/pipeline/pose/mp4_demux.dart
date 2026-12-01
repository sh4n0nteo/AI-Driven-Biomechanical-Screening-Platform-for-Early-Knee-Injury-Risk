import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'pose_run.dart';

/// One coded sample (frame) of the video track, in decode (file) order.
class Mp4Sample {
  const Mp4Sample({required this.offset, required this.size, required this.pts, required this.isKey});

  /// Byte range in the file.
  final int offset;
  final int size;

  /// Presentation time in track ticks, after the edit list.
  final int pts;
  final bool isKey;
}

/// The video track of an MP4/MOV file: what WebCodecs needs to decode it and
/// the frame timing Python's extraction uses (D-019 a, b). Browsers expose
/// neither a file's frame rate nor its pts list, so both are read here.
class VideoTrack {
  const VideoTrack({
    required this.timescale,
    required this.frameDuration,
    required this.samples,
    required this.codec,
    required this.description,
    required this.width,
    required this.height,
    required this.rotationDeg,
    this.transfer,
  });

  /// Ticks per second (mdhd).
  final int timescale;

  /// The shortest gap between presentation times, in ticks: one frame.
  final int frameDuration;

  /// Decode order. Every pts is a whole number of [frameDuration]s.
  final List<Mp4Sample> samples;

  /// WebCodecs codec string, e.g. vp09.00.31.08, avc1.64001f or hvc1.1.6.L93.B0.
  final String codec;

  /// Decoder configuration record (avcC / hvcC body) when the codec needs one.
  final Uint8List? description;

  /// Coded size, before rotation.
  final int width;
  final int height;

  /// Clockwise display rotation from the tkhd matrix: 0, 90, 180 or 270.
  final int rotationDeg;

  /// Transfer function from the sample entry's colr box, as WebCodecs names it
  /// ('hlg', 'pq'; other codes as their number), null without one (D-034).
  /// The decoded frames' colour space is the authority; this is read at upload.
  final String? transfer;

  /// Frames per second, as Python's ffprobe value (60/1 -> 60.0).
  double get fps => timescale / frameDuration;

  /// Container pts index of every frame, ascending (presentation order).
  /// Gaps are frames the container doesn't have, e.g. OpenCap's pts 1..k.
  List<int> get frames => [for (final s in samples) s.pts ~/ frameDuration]..sort();

  /// Microsecond timestamp given to a sample's EncodedVideoChunk; the decoded
  /// VideoFrame carries it back.
  int timestampUs(Mp4Sample s) => (s.pts * 1000000 / timescale).round();

  bool get _swapped => rotationDeg % 180 != 0;
  int get displayWidth => _swapped ? height : width;
  int get displayHeight => _swapped ? width : height;
}

/// Reads bytes [start, end) of the clip (a File.slice in the browser).
typedef ByteReader = Future<Uint8List> Function(int start, int end);

/// MP4 stores some sizes, offsets and edit times as 64-bit fields. Dart's
/// JavaScript backend cannot read them with ByteData's 64-bit accessors.
int _uint64(ByteData bytes, int offset) {
  final high = bytes.getUint32(offset);
  if (high >= 0x200000) {
    throw const PoseFailure(
      PoseFailureReason.unsupportedContainer,
      '64-bit field exceeds exact integer range',
    );
  }
  return high * 0x100000000 + bytes.getUint32(offset + 4);
}

/// Finds the top-level moov box without reading the whole file, then parses it.
Future<VideoTrack> readVideoTrack(ByteReader read, int fileSize) async {
  var offset = 0;
  while (offset + 8 <= fileSize) {
    final head = ByteData.sublistView(await read(offset, math.min(offset + 16, fileSize)));
    final type = _fourcc(head, 4);
    if (offset == 0 && type != 'ftyp') {
      throw const PoseFailure(PoseFailureReason.unsupportedContainer, 'not an MP4/MOV file (no ftyp box)');
    }
    var size = head.getUint32(0);
    var headerSize = 8;
    if (size == 1) {
      if (head.lengthInBytes < 16) {
        throw PoseFailure(PoseFailureReason.unsupportedContainer, 'truncated $type box header');
      }
      size = _uint64(head, 8);
      headerSize = 16;
    } else if (size == 0) {
      size = fileSize - offset;
    }
    if (size < headerSize || size > fileSize - offset) {
      throw PoseFailure(PoseFailureReason.unsupportedContainer, 'invalid $type box size: $size');
    }
    if (type == 'moov') return parseMoov(await read(offset + headerSize, offset + size));
    offset += size;
  }
  throw const PoseFailure(PoseFailureReason.unsupportedContainer, 'no moov box');
}

/// The video track's sample entry type (avc1, hvc1, av01, vp09, ...) for upload
/// validation, or null when the file is not an MP4/MOV or its header can't be
/// read. Unsupported codecs return their type rather than throwing.
Future<String?> videoSampleEntry(ByteReader read, int fileSize) async {
  try {
    return (await readVideoTrack(read, fileSize)).codec.split('.').first;
  } on PoseFailure catch (f) {
    return f.codec;
  } on Object {
    return null; // a malformed header is the pose pipeline's to report
  }
}

/// The video track's transfer function for upload validation (D-034: HLG and
/// PQ are refused), or null when the header has no colr box or can't be read.
Future<String?> videoTransfer(ByteReader read, int fileSize) async {
  try {
    return (await readVideoTrack(read, fileSize)).transfer;
  } on Object {
    return null;
  }
}

/// The video track's frame rate for upload validation (D-023 b: two-view clips
/// must match), or null when the header can't be read or the codec is
/// unsupported (that has its own validation error).
Future<double?> videoFps(ByteReader read, int fileSize) async {
  try {
    return (await readVideoTrack(read, fileSize)).fps;
  } on Object {
    return null;
  }
}

/// Parses the body of a moov box: its first video track.
VideoTrack parseMoov(Uint8List moov) {
  for (final trak in _children(ByteData.sublistView(moov)).where((b) => b.type == 'trak')) {
    final mdia = _child(trak.body, 'mdia');
    if (mdia == null || _fourcc(_need(mdia, 'hdlr'), 8) != 'vide') continue;
    final edts = _child(trak.body, 'edts');
    return _track(
      tkhd: _need(trak.body, 'tkhd'),
      mdhd: _need(mdia, 'mdhd'),
      stbl: _need(_need(mdia, 'minf'), 'stbl'),
      elst: edts == null ? null : _child(edts, 'elst'),
    );
  }
  throw const PoseFailure(PoseFailureReason.unsupportedContainer, 'no video track');
}

VideoTrack _track({
  required ByteData tkhd,
  required ByteData mdhd,
  required ByteData stbl,
  required ByteData? elst,
}) {
  final timescale = mdhd.getUint32(mdhd.getUint8(0) == 1 ? 20 : 12);
  final (codec, description) = _codec(_need(stbl, 'stsd'));

  // Presentation times: decode times (stts) + composition offsets (ctts).
  final stts = _need(stbl, 'stts');
  final pts = <int>[];
  var t = 0;
  for (var e = 0, n = stts.getUint32(4); e < n; e++) {
    final count = stts.getUint32(8 + e * 8);
    final delta = stts.getUint32(12 + e * 8);
    for (var i = 0; i < count; i++, t += delta) {
      pts.add(t);
    }
  }
  final ctts = _child(stbl, 'ctts');
  if (ctts != null) {
    var s = 0;
    for (var e = 0, n = ctts.getUint32(4); e < n; e++) {
      final count = ctts.getUint32(8 + e * 8);
      final offset = ctts.getInt32(12 + e * 8);
      for (var i = 0; i < count && s < pts.length; i++) {
        pts[s++] += offset;
      }
    }
  }
  // One edit starting the presentation at media_time (what browsers and
  // ffmpeg apply). Empty edits or several segments aren't modelled.
  if (elst != null) {
    if (elst.getUint32(4) != 1) {
      throw const PoseFailure(PoseFailureReason.unsupportedTiming, 'edit list with more than one entry');
    }
    final wide = elst.getUint8(0) == 1;
    final timeOffset = wide ? 16 : 12;
    final signedWord = elst.getInt32(timeOffset);
    if (signedWord < 0) throw const PoseFailure(PoseFailureReason.unsupportedTiming, 'empty edit');
    final mediaTime = wide ? _uint64(elst, timeOffset) : signedWord;
    for (var i = 0; i < pts.length; i++) {
      pts[i] -= mediaTime;
    }
  }

  final sorted = [...pts]..sort();
  if (sorted.length < 2) throw const PoseFailure(PoseFailureReason.unsupportedTiming, 'fewer than 2 frames');
  // One frame = the shortest gap; gaps where the container has no packets
  // (OpenCap's pts 1..k) are whole multiples of it, anything else is VFR.
  var frameDuration = sorted[1] - sorted[0];
  for (var i = 2; i < sorted.length; i++) {
    frameDuration = math.min(frameDuration, sorted[i] - sorted[i - 1]);
  }
  if (frameDuration <= 0) throw const PoseFailure(PoseFailureReason.unsupportedTiming, 'repeated timestamps');
  for (final p in sorted) {
    if (p < 0 || p % frameDuration != 0) {
      throw PoseFailure(
        PoseFailureReason.unsupportedTiming,
        'pts $p is not a whole frame of $frameDuration ticks (variable frame rate)',
      );
    }
  }

  // Where each sample lives: sizes (stsz), chunk offsets (stco/co64), and
  // which samples each chunk holds (stsc).
  final stsz = _need(stbl, 'stsz');
  final fixedSize = stsz.getUint32(4);
  final sampleCount = stsz.getUint32(8);
  if (sampleCount != pts.length) {
    throw PoseFailure(
      PoseFailureReason.unsupportedContainer,
      'stsz has $sampleCount samples, stts ${pts.length}',
    );
  }
  final stco = _child(stbl, 'stco');
  final co64 = _child(stbl, 'co64');
  final chunkOffsets = stco != null
      ? [for (var i = 0; i < stco.getUint32(4); i++) stco.getUint32(8 + i * 4)]
      : [for (var i = 0; i < co64!.getUint32(4); i++) _uint64(co64, 8 + i * 8)];
  final stsc = _need(stbl, 'stsc');
  final stscEntries = stsc.getUint32(4);
  final stss = _child(stbl, 'stss');
  final keys = stss == null
      ? null
      : {for (var i = 0; i < stss.getUint32(4); i++) stss.getUint32(8 + i * 4) - 1};

  final samples = <Mp4Sample>[];
  for (var e = 0; e < stscEntries; e++) {
    final firstChunk = stsc.getUint32(8 + e * 12) - 1;
    final perChunk = stsc.getUint32(12 + e * 12);
    final endChunk = e + 1 < stscEntries ? stsc.getUint32(8 + (e + 1) * 12) - 1 : chunkOffsets.length;
    for (var c = firstChunk; c < endChunk; c++) {
      var offset = chunkOffsets[c];
      for (var k = 0; k < perChunk && samples.length < sampleCount; k++) {
        final i = samples.length;
        final size = fixedSize != 0 ? fixedSize : stsz.getUint32(12 + i * 4);
        samples.add(Mp4Sample(offset: offset, size: size, pts: pts[i], isKey: keys?.contains(i) ?? true));
        offset += size;
      }
    }
  }
  if (samples.length != sampleCount) {
    throw PoseFailure(
      PoseFailureReason.unsupportedContainer,
      'chunks hold ${samples.length} of $sampleCount samples',
    );
  }

  final matrix = tkhd.getUint8(0) == 1 ? 52 : 40;
  final a = tkhd.getInt32(matrix) / 65536;
  final b = tkhd.getInt32(matrix + 4) / 65536;
  final deg = (math.atan2(b, a) * 180 / math.pi + 360) % 360;
  final rotation = deg.round();
  if (rotation % 90 != 0) {
    throw PoseFailure(PoseFailureReason.rotationMismatch, 'rotation $deg° is not a multiple of 90');
  }

  return VideoTrack(
    timescale: timescale,
    frameDuration: frameDuration,
    samples: samples,
    codec: codec,
    description: description,
    width: tkhd.getUint32(matrix + 36) >> 16,
    height: tkhd.getUint32(matrix + 40) >> 16,
    rotationDeg: rotation % 360,
    transfer: _transfer(_need(stbl, 'stsd')),
  );
}

/// The colr box (nclx, or QuickTime's nclc) of the first sample entry: u16
/// primaries, transfer, matrix (ISO/IEC 23091-2 codes; 16 = PQ, 18 = HLG).
String? _transfer(ByteData stsd) {
  final entry = _children(ByteData.sublistView(stsd, 8)).first;
  final colr = _child(ByteData.sublistView(entry.body, 78), 'colr');
  if (colr == null || colr.lengthInBytes < 10 || !const {'nclx', 'nclc'}.contains(_fourcc(colr, 0))) return null;
  return switch (colr.getUint16(6)) {
    16 => 'pq',
    18 => 'hlg',
    final t => '$t',
  };
}

/// WebCodecs codec string and description from the first sample entry.
(String, Uint8List?) _codec(ByteData stsd) {
  final entry = _children(ByteData.sublistView(stsd, 8)).first;
  // VisualSampleEntry: 78 bytes of fixed fields, then child boxes.
  final config = ByteData.sublistView(entry.body, 78);
  String hex(int v) => v.toRadixString(16).padLeft(2, '0');
  String dec(int v) => v.toString().padLeft(2, '0');
  switch (entry.type) {
    case 'vp09':
      final c = _need(config, 'vpcC'); // version 1: profile, level, bitDepth << 4 | ...
      return ('vp09.${dec(c.getUint8(4))}.${dec(c.getUint8(5))}.${dec(c.getUint8(6) >> 4)}', null);
    case 'avc1' || 'avc3':
      final c = _need(config, 'avcC'); // profile, compatibility, level
      return (
        '${entry.type}.${hex(c.getUint8(1))}${hex(c.getUint8(2))}${hex(c.getUint8(3))}',
        Uint8List.sublistView(c),
      );
    case 'hvc1' || 'hev1':
      // D-034. ISO/IEC 14496-15 Annex E: <space><profile>.<compatibility flags,
      // bit-reversed, hex>.<L|H><level>[.<constraint bytes, trailing zeros dropped>].
      final c = _need(config, 'hvcC');
      final b = c.getUint8(1); // profile_space(2) tier(1) profile_idc(5)
      var flags = c.getUint32(2);
      var reversed = 0;
      for (var i = 0; i < 32; i++, flags >>= 1) {
        reversed = reversed * 2 + (flags & 1); // not <<: 32-bit signed on the web
      }
      final constraints = [for (var i = 6; i < 12; i++) c.getUint8(i)];
      while (constraints.isNotEmpty && constraints.last == 0) {
        constraints.removeLast();
      }
      final space = const ['', 'A', 'B', 'C'][b >> 6];
      final tier = b >> 5 & 1 == 1 ? 'H' : 'L';
      return (
        '${entry.type}.$space${b & 0x1f}.${reversed.toRadixString(16).toUpperCase()}.$tier${c.getUint8(12)}'
            '${constraints.map((v) => '.${hex(v).toUpperCase()}').join()}',
        Uint8List.sublistView(c),
      );
    default:
      // ponytail: AV1 needs its codec string built from av1C; until then it
      // fails with a fix the user can apply (codecIssue in domain/capture.dart).
      throw PoseFailure(PoseFailureReason.unsupportedCodec, 'codec ${entry.type}', codec: entry.type);
  }
}

String _fourcc(ByteData d, int offset) => latin1.decode(Uint8List.sublistView(d, offset, offset + 4));

Iterable<({String type, ByteData body})> _children(ByteData d) sync* {
  var offset = 0;
  while (offset + 8 <= d.lengthInBytes) {
    var size = d.getUint32(offset);
    var header = 8;
    if (size == 1) {
      if (offset + 16 > d.lengthInBytes) return;
      size = _uint64(d, offset + 8);
      header = 16;
    } else if (size == 0) {
      size = d.lengthInBytes - offset;
    }
    if (size < header || size > d.lengthInBytes - offset) return;
    yield (type: _fourcc(d, offset + 4), body: ByteData.sublistView(d, offset + header, offset + size));
    offset += size;
  }
}

ByteData? _child(ByteData d, String type) {
  for (final b in _children(d)) {
    if (b.type == type) return b.body;
  }
  return null;
}

ByteData _need(ByteData d, String type) =>
    _child(d, type) ?? (throw PoseFailure(PoseFailureReason.unsupportedContainer, 'missing $type box'));
