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

async function init(m) {
  width = m.width;
  height = m.height;
  rotation = m.rotationDeg;
  // The wasm loader is import()ed, which needs an absolute URL (same origin).
  const fileset = await FilesetResolver.forVisionTasks(new URL(m.wasmBase, self.location.href).href, true);
  landmarker = await PoseLandmarker.createFromOptions(fileset, {
    baseOptions: { modelAssetBuffer: await fetchModel(m.modelUrl), delegate: m.delegate },
    runningMode: 'VIDEO',
    numPoses: 1,
    canvas: new OffscreenCanvas(1, 1),
  });
}

// Fetches the .task and checks it is a zip before MediaPipe sees it, so a wrong file fails as
// MODEL_FILE_INVALID naming the URL, not as MediaPipe's "Unable to open zip archive". The usual
// culprit is a dev server answering a missing file with its index.html (200, text/html).
// The zip test is the end-of-central-directory record ("PK\x05\x06" in the last 64 KiB + 22 B),
// not "PK" at byte 0: the pinned pose_landmarker_heavy.task starts 00 00 50 4B.
async function fetchModel(modelUrl) {
  const url = new URL(modelUrl, self.location.href).href;
  const invalid = (what) => new Error(`MODEL_FILE_INVALID: ${url}: ${what}`);
  const res = await fetch(url);
  const type = res.headers.get('content-type') ?? '';
  if (!res.ok) throw invalid(`HTTP ${res.status} ${res.statusText}`);
  if (type.includes('text/html')) throw invalid(`got an HTML page (${type}), not the model`);
  const bytes = new Uint8Array(await res.arrayBuffer());
  for (let i = bytes.length - 22; i >= Math.max(0, bytes.length - 65557); i--) {
    if (bytes[i] === 0x50 && bytes[i + 1] === 0x4b && bytes[i + 2] === 0x05 && bytes[i + 3] === 0x06) {
      return bytes;
    }
  }
  const head = new TextDecoder().decode(bytes.subarray(0, 60)).replace(/\s+/g, ' ');
  throw invalid(`not a zip archive (${bytes.length} B, ${type || 'no content-type'}, starts "${head}")`);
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
