// Pose worker (D-019): owns one MediaPipe PoseLandmarker per run.
//
// Same model file and settings as ml/src/aclscreen/pose/extraction.py: VIDEO mode,
// numPoses 1, CPU delegate by default. Message schema of record:
// app/lib/pipeline/pose/worker_protocol.dart (same key names).
//
//   in:  {type:'init', delegate, wasmBase, modelUrl, width, height, rotationDeg}
//        {type:'frame', frame, timestampMs, bitmap}   bitmap is transferred
//        {type:'close'}
//   out: {type:'ready'} | {type:'closed'}
//        {type:'result', frame, timestampMs, detected, lm, wlm, inferMs}
//          lm  Float32Array(33 * 5): x, y, z, visibility, presence (NaN when unset)
//          wlm Float32Array(33 * 3): world x, y, z in metres
//          both transferred; NaN everywhere when no pose was found
//        {type:'error', reason, detail}
//
// Frames and landmarks stay in memory: nothing here stores or sends anything.
import { FilesetResolver, PoseLandmarker } from './vendor/tasks-vision/vision_bundle.mjs';

// tasks-vision 1.1.0 posts usage telemetry to a Google logging endpoint every 60 s and
// on close(), with no option to turn it off. The page's <meta> CSP does not reach
// workers, so the worker refuses every cross-origin fetch itself (non-negotiable 1,
// D-019 e). The bundle looks fetch up at call time, so this covers it.
// tool/network_audit.mjs runs a real clip through this worker and must see 0 requests.
const sameOriginFetch = self.fetch.bind(self);
self.fetch = (input, init) => {
  const url = new URL(input instanceof Request ? input.url : input, self.location.href);
  if (url.origin !== self.location.origin) {
    return Promise.reject(new TypeError(`cross-origin request refused: ${url.origin}`));
  }
  return sameOriginFetch(input, init);
};

const N = 33;
let landmarker = null;
let width = 0;
let height = 0;
let rotation = 0;
let canvas = null;
let ctx = null;

// The static host refuses files over 25 MiB (D-028 2), so tool/build_web.sh ships the .task in
// parts listed in <model>.parts.json with the whole file's SHA-256 (MODELS.md). Joined and
// checked here, MediaPipe gets the same bytes as from the single file. A mismatch is MODEL_LOAD.
async function modelOptions(url) {
  if (!url.endsWith('.parts.json')) return { modelAssetPath: url };
  const index = new URL(url, self.location.href);
  const get = async (u) => {
    const r = await fetch(u);
    if (!r.ok) throw new Error(`${u}: HTTP ${r.status}`);
    return r;
  };
  const { sha256, parts } = await (await get(index)).json();
  const chunks = await Promise.all(parts.map(async (p) => new Uint8Array(await (await get(new URL(p, index))).arrayBuffer())));
  const model = new Uint8Array(chunks.reduce((n, c) => n + c.length, 0));
  chunks.reduce((at, c) => (model.set(c, at), at + c.length), 0);
  const got = [...new Uint8Array(await crypto.subtle.digest('SHA-256', model))].map((b) => b.toString(16).padStart(2, '0')).join('');
  if (got !== sha256) throw new Error(`model SHA-256 ${got}, expected ${sha256}`);
  return { modelAssetBuffer: model };
}

async function init(m) {
  width = m.width;
  height = m.height;
  rotation = m.rotationDeg;
  // The wasm loader is import()ed, which needs an absolute URL (same origin).
  const fileset = await FilesetResolver.forVisionTasks(new URL(m.wasmBase, self.location.href).href, true);
  landmarker = await PoseLandmarker.createFromOptions(fileset, {
    baseOptions: { ...(await modelOptions(m.modelUrl)), delegate: m.delegate },
    runningMode: 'VIDEO',
    numPoses: 1,
    canvas: new OffscreenCanvas(1, 1),
  });
}

function detect(m) {
  const bitmap = m.bitmap;
  let image = bitmap;
  // Decoded frames are in coded orientation. Draw only when the frame must be
  // rotated (container rotation, clockwise) or resized to the model input size
  // (short edge = TARGET_SHORT_EDGE_PX); otherwise the bitmap goes in untouched,
  // as in Python, which never resizes or rotates (D-019 d).
  if (rotation !== 0 || bitmap.width !== (rotation % 180 ? height : width)) {
    const swap = rotation % 180 !== 0;
    const dw = swap ? height : width;
    const dh = swap ? width : height;
    canvas ??= new OffscreenCanvas(width, height);
    ctx ??= canvas.getContext('2d');
    ctx.imageSmoothingQuality = 'high';
    ctx.setTransform(1, 0, 0, 1, width / 2, height / 2);
    ctx.rotate((rotation * Math.PI) / 180);
    ctx.drawImage(bitmap, -dw / 2, -dh / 2, dw, dh);
    image = canvas;
  }
  const t0 = performance.now();
  const r = landmarker.detectForVideo(image, m.timestampMs);
  const inferMs = performance.now() - t0;
  bitmap.close();

  const lm = new Float32Array(N * 5).fill(NaN);
  const wlm = new Float32Array(N * 3).fill(NaN);
  const detected = r.landmarks.length > 0;
  if (detected) {
    r.landmarks[0].forEach((p, j) => {
      lm.set([p.x, p.y, p.z, p.visibility ?? NaN, p.presence ?? NaN], j * 5);
    });
    r.worldLandmarks[0].forEach((p, j) => wlm.set([p.x, p.y, p.z], j * 3));
  }
  r.close?.();
  postMessage(
    { type: 'result', frame: m.frame, timestampMs: m.timestampMs, detected, lm, wlm, inferMs },
    [lm.buffer, wlm.buffer],
  );
}

self.onmessage = async (e) => {
  const m = e.data;
  try {
    if (m.type === 'init') {
      await init(m);
      postMessage({ type: 'ready' });
    } else if (m.type === 'frame') {
      detect(m);
    } else if (m.type === 'close') {
      landmarker?.close();
      landmarker = null;
      postMessage({ type: 'closed' });
    }
  } catch (err) {
    m.bitmap?.close();
    postMessage({
      type: 'error',
      reason: m.type === 'init' ? 'MODEL_LOAD' : 'WORKER_ERROR',
      detail: String(err?.stack ?? err),
    });
  }
};
