// OpenCap trials as the app's UI takes them (shared by e2e_parity.mjs and load_offline.mjs):
// the frontal and lateral clips of a trial and the participant's side the side camera films.
// Clips and references stay under $ACLSCREEN_DATA_ROOT (env or ml/.env), never in the repo.
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gunzipSync } from 'node:zlib';

export const app = fileURLToPath(new URL('../', import.meta.url));
export const repo = join(app, '..');

export function dataRoot() {
  if (process.env.ACLSCREEN_DATA_ROOT) return process.env.ACLSCREEN_DATA_ROOT;
  const env = join(repo, 'ml/.env');
  if (!existsSync(env)) return undefined;
  const m = readFileSync(env, 'utf8').match(/^ACLSCREEN_DATA_ROOT=(.*)$/m);
  return m?.[1].replace(/^"|"$/g, '');
}

// Python writes NaN, which JSON.parse refuses: NaN -> null (= not measured).
export const readJson = (path) =>
  JSON.parse((path.endsWith('.gz') ? gunzipSync(readFileSync(path)) : readFileSync(path)).toString().replace(/"NaN"|\bNaN\b/g, 'null'));
export const csv = (path) => {
  const [head, ...lines] = readFileSync(path, 'utf8').trim().split('\n');
  const cols = head.split(',');
  return lines.map((l) => Object.fromEntries(l.split(',').map((v, i) => [cols[i], v])));
};

/// trial -> {frontal, lateral, frontalId, lateralId, side}.
export function trialSetup(root) {
  const cameras = csv(join(repo, 'data/manifests/opencap_cameras.csv'));
  const { jobs } = readJson(join(root, 'interim/browser_clips/jobs.json'));
  const clipOf = new Map(jobs.map((j) => [j.id, j.clip]));
  return (trial) => {
    const subject = trial.split('_')[0];
    const cams = cameras.filter((c) => c.subject === subject);
    const front = cams[0].best_frontal_cam;
    const side = cams[0].most_sagittal_cam;
    return {
      frontal: clipOf.get(`${trial}_${front}`),
      lateral: clipOf.get(`${trial}_${side}`),
      frontalId: `${trial}_${front}`,
      lateralId: `${trial}_${side}`,
      // The participant's side the side camera films (D-005, D-023 a).
      side: cams.find((c) => c.camera === side).side,
    };
  };
}

/// The parity subset of D-028 7, fixed before any run: the first included trial of each
/// subject, plus the NFR trial.
export const SUBSET = [
  'subject2_DJ1', 'subject3_DJ1', 'subject4_DJ1', 'subject5_DJ1', 'subject7_DJ2',
  'subject8_DJ1', 'subject9_DJ2', 'subject10_DJ1', 'subject11_DJ1', 'subject7_DJAsym3',
];
export const NFR_TRIAL = 'subject7_DJAsym3';
