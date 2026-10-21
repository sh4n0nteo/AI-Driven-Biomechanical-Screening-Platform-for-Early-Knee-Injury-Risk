// Compares two e2e_parity.mjs --dump folders trial by trial (D-032: parallel pose against
// one clip at a time): every result field but the timings, landmarks included, must be
// byte-identical once serialised. Prints each differing trial and its first differing key.
//
//   node tool/compare_dumps.mjs <dump folder A: sequential build> <dump folder B: parallel build>
//
// Positive control: every dump in A must come from an ACLSCREEN_SEQUENTIAL_POSE=true build and
// every dump in B from a normal one (the e2e hook records which), so two identical builds can't
// give a vacuous PASS.
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const [a, b] = process.argv.slice(2);
if (!a || !b) throw new Error('usage: node tool/compare_dumps.mjs <dump A> <dump B>');
const files = readdirSync(a).filter((f) => f.endsWith('.json')).sort();
const other = new Set(readdirSync(b));
let same = 0;
const diff = [];
for (const f of files) {
  if (!other.has(f)) {
    diff.push(`${f}: missing in ${b}`);
    continue;
  }
  const [da, db] = [a, b].map((d) => JSON.parse(readFileSync(join(d, f), 'utf8')));
  if (da.sequentialPose !== true || db.sequentialPose !== false) {
    throw new Error(`${f}: A must be the sequential build and B the parallel one (sequentialPose ${da.sequentialPose} / ${db.sequentialPose})`);
  }
  const [ra, rb] = [da.result, db.result];
  if (ra === undefined || rb === undefined) throw new Error(`${f}: no "result" (dumped before D-032?)`);
  if (JSON.stringify(ra) === JSON.stringify(rb)) {
    same++;
    continue;
  }
  const first = [...new Set([...Object.keys(ra.twoView ?? {}), ...Object.keys(ra.singleView ?? {})])].find(
    (k) => JSON.stringify(ra.twoView?.[k]) !== JSON.stringify(rb.twoView?.[k]) ||
      JSON.stringify(ra.singleView?.[k]) !== JSON.stringify(rb.singleView?.[k]),
  );
  diff.push(`${f}: differs, first at "${first}"`);
}
for (const d of diff) console.log(d);
console.log(`${same} / ${files.length} trials byte-identical${diff.length ? '' : ' -> PASS'}`);
process.exit(diff.length || files.length === 0 ? 1 : 0);
