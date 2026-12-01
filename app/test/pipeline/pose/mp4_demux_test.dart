import 'dart:convert';
import 'dart:typed_data';

import 'package:acl_screening/pipeline/pose/mp4_demux.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart';
import 'package:flutter_test/flutter_test.dart';

// Synthetic MP4 boxes with known answers (ISO/IEC 14496-12 layouts).

Uint8List box(String type, List<int> body, {bool wide = false}) => Uint8List.fromList([
  ..._u32(wide ? 1 : 8 + body.length),
  ...ascii.encode(type),
  if (wide) ..._u64(16 + body.length),
  ...body,
]);
List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
List<int> _u16(int v) => [v >> 8 & 255, v & 255];
List<int> _u64(int v) => [..._u32(v ~/ 0x100000000), ..._u32(v & 0xffffffff)];
List<int> full(int version, List<int> body) => [version, 0, 0, 0, ...body];

/// tkhd v0 with a rotation matrix for [deg] (clockwise, image y down).
Uint8List tkhd(int width, int height, {int deg = 0}) {
  const one = 0x10000;
  final (a, b) = switch (deg) {
    90 => (0, one),
    180 => (-one, 0),
    270 => (0, -one),
    _ => (one, 0),
  };
  final matrix = [a, b, 0, -b, a, 0, 0, 0, 0x40000000];
  return box(
    'tkhd',
    full(0, [
      ...List.filled(20, 0), // creation, modification, track id, reserved, duration
      ...List.filled(16, 0), // reserved, layer, alternate group, volume, reserved
      for (final m in matrix) ..._u32(m & 0xffffffff),
      ..._u32(width << 16), ..._u32(height << 16),
    ]),
  );
}

Uint8List mdhd(int timescale) =>
    box('mdhd', full(0, [..._u32(0), ..._u32(0), ..._u32(timescale), ..._u32(0), 0, 0, 0, 0]));
Uint8List hdlr(String handler) =>
    box('hdlr', full(0, [..._u32(0), ...ascii.encode(handler), ...List.filled(12, 0), 0]));
Uint8List table(String type, List<List<int>> rows) => box(
  type,
  full(0, [
    ..._u32(rows.length),
    for (final r in rows)
      for (final v in r) ..._u32(v),
  ]),
);

Uint8List sampleEntry(String type, Uint8List config) => box(type, [
  ...List.filled(6, 0),
  ..._u16(1),
  ...List.filled(16, 0),
  ..._u16(720),
  ..._u16(1280),
  ...List.filled(50, 0),
  ...config,
]);
Uint8List vp09() => sampleEntry('vp09', box('vpcC', full(1, [0, 31, 0x82, 2, 2, 6, 0, 0])));
Uint8List avc1() => sampleEntry('avc1', box('avcC', [1, 0x64, 0x00, 0x1f, 0xff, 0xe1]));

Uint8List moov({
  required List<List<int>> stts,
  List<List<int>>? ctts,
  int? editMediaTime,
  bool wide = false,
  int deg = 0,
  Uint8List? entry,
  List<int>? sizes,
  List<List<int>>? stsc,
  List<int>? chunkOffsets,
  List<int>? keys,
}) {
  final n = stts.fold(0, (s, e) => s + e[0]);
  final stbl = box('stbl', [
    ...box('stsd', full(0, [..._u32(1), ...(entry ?? vp09())])),
    ...table('stts', stts),
    if (ctts != null) ...table('ctts', ctts),
    ...box(
      'stsz',
      full(0, [..._u32(0), ..._u32(n), for (final s in sizes ?? List.filled(n, 10)) ..._u32(s)]),
    ),
    ...table(
      'stsc',
      stsc ??
          [
            [1, n, 1],
          ],
    ),
    ...box(
      wide ? 'co64' : 'stco',
      full(0, [
        ..._u32((chunkOffsets ?? [1000]).length),
        for (final o in chunkOffsets ?? [1000]) ...(wide ? _u64(o) : _u32(o)),
      ]),
    ),
    if (keys != null) ...box('stss', full(0, [..._u32(keys.length), for (final k in keys) ..._u32(k)])),
  ]);
  return Uint8List.fromList([
    ...box('trak', [
      ...tkhd(720, 1280, deg: deg),
      if (editMediaTime != null)
        ...box(
          'edts',
          box(
            'elst',
            full(wide ? 1 : 0, [
              ..._u32(1),
              ...(wide ? _u64(0) : _u32(0)),
              ...(wide ? _u64(editMediaTime) : _u32(editMediaTime)),
              ..._u32(0x10000),
            ]),
          ),
        ),
      ...box('mdia', [...mdhd(60), ...hdlr('vide'), ...box('minf', stbl)]),
    ]),
  ]);
}

Matcher fails(PoseFailureReason r) => throwsA(isA<PoseFailure>().having((f) => f.reason, 'reason', r));

void main() {
  test('OpenCap pattern: no packets at pts 1..k gives frames 0, k+1, ... at 60 fps', () {
    // k = 4: frame 0 lasts 5 ticks, then 1 tick each (timescale 60).
    final t = parseMoov(
      moov(
        stts: [
          [1, 5],
          [4, 1],
        ],
      ),
    );
    expect(t.fps, 60.0);
    expect(t.frames, [0, 5, 6, 7, 8]);
    expect(t.samples.map((s) => s.pts), [0, 5, 6, 7, 8]);
  });

  test('composition offsets (B-frames) reorder presentation, decode order is kept', () {
    // Decode order I P B: dts 0 1 2, ctts +0 +2 -1 -> pts 0 3 1 ... with an edit removing nothing.
    final t = parseMoov(
      moov(
        stts: [
          [3, 1],
        ],
        ctts: [
          [1, 0],
          [1, 2],
          [1, -1 & 0xffffffff],
        ],
      ),
    );
    expect(t.samples.map((s) => s.pts), [0, 3, 1]);
    expect(t.frames, [0, 1, 3]);
  });

  test('a single edit list entry shifts every pts back by media_time', () {
    final t = parseMoov(
      moov(
        stts: [
          [3, 2],
        ],
        ctts: [
          [3, 2],
        ],
        editMediaTime: 2,
      ),
    );
    expect(t.samples.map((s) => s.pts), [0, 2, 4]);
    expect(t.fps, 30.0);
    expect(t.frames, [0, 1, 2]);
  });

  test('variable frame rate (pts 0, 2, 5, 7) is refused, not rounded', () {
    expect(
      () => parseMoov(
        moov(
          stts: [
            [1, 2],
            [1, 3],
            [2, 2],
          ],
        ),
      ),
      fails(PoseFailureReason.unsupportedTiming),
    );
  });

  test('rotation comes from the tkhd matrix; 90 and 270 swap the display size', () {
    for (final (deg, w, h) in [(0, 720, 1280), (90, 1280, 720), (180, 720, 1280), (270, 1280, 720)]) {
      final t = parseMoov(
        moov(
          stts: [
            [2, 1],
          ],
          deg: deg,
        ),
      );
      expect((t.rotationDeg, t.displayWidth, t.displayHeight), (deg, w, h), reason: '$deg°');
    }
  });

  test('sample byte ranges follow stsc / stco / stsz; stss marks keyframes', () {
    final t = parseMoov(
      moov(
        stts: [
          [5, 1],
        ],
        sizes: [10, 20, 30, 40, 50],
        stsc: [
          [1, 2, 1],
          [3, 1, 1],
        ], // chunks 1-2 hold 2 samples, chunk 3 onwards 1
        chunkOffsets: [100, 500, 900],
        keys: [1, 4],
      ),
    );
    expect(t.samples.map((s) => (s.offset, s.size)), [(100, 10), (110, 20), (500, 30), (530, 40), (900, 50)]);
    expect(t.samples.map((s) => s.isKey), [true, false, false, true, false]);
  });

  test('codec strings for WebCodecs', () {
    expect(
      parseMoov(
        moov(
          stts: [
            [2, 1],
          ],
        ),
      ).codec,
      'vp09.00.31.08',
    );
    final avc = parseMoov(
      moov(
        stts: [
          [2, 1],
        ],
        entry: avc1(),
      ),
    );
    expect(avc.codec, 'avc1.64001f');
    expect(avc.description, isNotNull);
    expect(
      () => parseMoov(
        moov(
          stts: [
            [2, 1],
          ],
          entry: sampleEntry('av01', box('av1C', [0x81])),
        ),
      ),
      fails(PoseFailureReason.unsupportedCodec),
    );
  });

  test('HEVC codec strings from hvcC (D-034; ISO/IEC 14496-15 Annex E)', () {
    // hvcC: version, space/tier/profile, 32 compatibility flags (flag 0 = MSB),
    // 6 constraint bytes, level_idc, then fields the codec string doesn't use.
    VideoTrack hevc(String type, int stp, int flags, List<int> constraints, int level) => parseMoov(
      moov(
        stts: [
          [2, 1],
        ],
        entry: sampleEntry(type, box('hvcC', [1, stp, ..._u32(flags), ...constraints, level, 0xf0, 0])),
      ),
    );
    // Main (profile 1; flags 1, 2), Main tier, level 3.1, progressive source flag.
    final main = hevc('hvc1', 0x01, 0x60000000, [0xb0, 0, 0, 0, 0, 0], 93);
    expect(main.codec, 'hvc1.1.6.L93.B0');
    expect(main.description, isNotNull);
    // Main 10 (profile 2; flag 2), High tier, level 5.1; zeros inside the constraints stay.
    expect(hevc('hev1', 0x22, 0x20000000, [0x90, 0, 0, 0, 0, 1], 153).codec, 'hev1.2.4.H153.90.00.00.00.00.01');
    // profile_space 1 -> A; flag 31 alone reverses to the top bit; no constraint bytes.
    expect(hevc('hvc1', 0x41, 0x00000001, [0, 0, 0, 0, 0, 0], 120).codec, 'hvc1.A1.80000000.L120');
  });

  test('transfer function from the colr box (D-034: HLG 18, PQ 16)', () {
    String? transfer(Uint8List? colr) => parseMoov(
      moov(
        stts: [
          [2, 1],
        ],
        entry: sampleEntry('avc1', Uint8List.fromList([...box('avcC', [1, 0x64, 0, 0x1f]), ...?colr])),
      ),
    ).transfer;
    Uint8List colr(String type, int trc) => box('colr', [...ascii.encode(type), ..._u16(9), ..._u16(trc), ..._u16(9), 0]);
    expect(transfer(colr('nclx', 18)), 'hlg');
    expect(transfer(colr('nclc', 16)), 'pq'); // QuickTime's variant
    expect(transfer(colr('nclx', 1)), '1'); // BT.709 SDR
    expect(transfer(box('colr', [...ascii.encode('prof'), 0, 0, 0, 0, 0, 0])), isNull); // ICC profile
    expect(transfer(null), isNull);
  });

  test('timestampUs is the pts in microseconds', () {
    final t = parseMoov(
      moov(
        stts: [
          [1, 5],
          [1, 1],
        ],
      ),
    );
    expect(t.samples.map(t.timestampUs), [0, 83333]);
  });

  group('readVideoTrack', () {
    Future<VideoTrack> read(Uint8List file) =>
        readVideoTrack((s, e) async => Uint8List.sublistView(file, s, e), file.length);

    test('finds moov after mdat without reading mdat', () async {
      final file = Uint8List.fromList([
        ...box('ftyp', ascii.encode('isom')),
        ...box('mdat', List.filled(64, 0)),
        ...box(
          'moov',
          moov(
            stts: [
              [1, 5],
              [2, 1],
            ],
          ),
        ),
      ]);
      expect((await read(file)).frames, [0, 5, 6]);
    });

    test('64-bit box sizes, chunk offsets and edit times keep their values', () async {
      const offset = 0x10000000a;
      final file = Uint8List.fromList([
        ...box('ftyp', ascii.encode('isom')),
        ...box(
          'moov',
          moov(
            wide: true,
            stts: [
              [3, 2],
            ],
            ctts: [
              [3, 2],
            ],
            editMediaTime: 2,
            chunkOffsets: [offset],
          ),
          wide: true,
        ),
      ]);
      final track = await read(file);
      expect(track.frames, [0, 1, 2]);
      expect(track.samples.map((s) => s.offset), [offset, offset + 10, offset + 20]);
    });

    test('truncated extended-size box gets a container error', () async {
      final file = Uint8List.fromList([..._u32(1), ...ascii.encode('ftyp'), 0, 0]);
      await expectLater(read(file), fails(PoseFailureReason.unsupportedContainer));
    });

    test('not an MP4 (e.g. WebM) is an unsupported container', () async {
      final webm = Uint8List.fromList([0x1a, 0x45, 0xdf, 0xa3, ...List.filled(20, 0)]);
      await expectLater(read(webm), fails(PoseFailureReason.unsupportedContainer));
    });
  });
}
