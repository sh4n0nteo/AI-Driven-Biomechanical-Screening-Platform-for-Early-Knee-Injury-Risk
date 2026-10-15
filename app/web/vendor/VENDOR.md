# Vendored browser libraries

Binaries are gitignored; `tool/fetch_vendor.sh` downloads them and this file records
exactly which files they are. `tool/check_hashes.sh vendor` (run by the fetch script and by
`tool/build_web.sh`) fails if any file differs. Paths are relative to `web/vendor/tasks-vision/`.

Source: `@mediapipe/tasks-vision@1.1.0`,
https://registry.npmjs.org/@mediapipe/tasks-vision/-/tasks-vision-1.1.0.tgz, npm integrity
`sha512-ZJqh0wMKOINorfSffvDAxzyO1//c+FiG3IkzOdNDnLqvBB3DbMfj0bB/tys2SNf9S914sgoIbIpF4HTOi336cg==`.
Matches the Python `mediapipe==1.1.0` in `ml/uv.lock` (GitHub release v1.1.0, D-019 e).

| File | Used by | SHA-256 | Size | Downloaded |
|---|---|---|---|---|
| `vision_bundle.mjs` | `web/pose_worker.js` (PoseLandmarker, FilesetResolver) | `9d5fc9ef74b22329cf9aa88dc543956d192b8c254210b187271614713eb5b10c` | 156,135 B | 2026-10-15 |
| `wasm/vision_wasm_module_internal.js` | wasm loader, ES-module variant (module worker) | `70eff3956521b7de058d7173a4935c95e4a223c26ea624b9f5a936d3a043dcb0` | 335,431 B | 2026-10-15 |
| `wasm/vision_wasm_module_internal.wasm` | inference runtime (CPU/XNNPACK and WebGL delegates) | `ee03b14a878e6c3c053a1bfa62e166dc45244be54dc0bbe61c578f710b771f6a` | 12,997,272 B | 2026-10-15 |
