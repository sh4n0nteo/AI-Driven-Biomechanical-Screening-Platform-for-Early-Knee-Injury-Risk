// PLAYWRIGHT_MODULE shim (information-only engine runs, D-020): app/tool/pose_parity.mjs
// launches `chromium` with channel 'chrome'; this module hands it Playwright's Firefox or
// WebKit instead, without changing app/.
//   ENGINE=firefox|webkit PLAYWRIGHT_REAL=/path/to/playwright/index.mjs \
//   PLAYWRIGHT_MODULE=$PWD/engine_shim.mjs node app/tool/pose_parity.mjs --jobs ... --label firefox_cpu
// Playwright's WebKit is not Safari (different build, no Apple media stack).
const pw = await import(process.env.PLAYWRIGHT_REAL);
const engine = pw[process.env.ENGINE];
if (!engine) throw new Error(`ENGINE must be firefox or webkit, got ${process.env.ENGINE}`);
export const chromium = { launch: ({ headless }) => engine.launch({ headless }) };
