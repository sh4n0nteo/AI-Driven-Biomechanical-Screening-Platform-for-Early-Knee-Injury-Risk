# D-033 UI motion v2: perceptible timing, the pipeline made visible, skippable reveals

- **ID:** D-033 (D-032 is the descent decision)
- **Date:** 2026-10-21
- **Status:** PROPOSED (owner decision 2026-10-21; SV sign-off pending)

Recorded before any code on branch `worktree-ui-motion-v2`. **It amends D-031; it does not
replace it.** It changes how the app moves, not what it shows: no pipeline, model, rule,
threshold or result wording changes. Only `app/lib/design_system/`, `app/lib/app/` and
`app/lib/features/` are touched.

## Why a second pass
The first pass is too quiet for its audience, examiners who see it once on a 1280×720
projector. Measured from the code:
- `RevealIn` lifts 8 px (`Space.x2`) and the stagger is 40 ms, so six cards enter inside
  about 200 ms and read as one fade.
- The processing preview loops a canned synthetic skeleton (demo trial A) whatever was
  uploaded. On a real run (D-027), that is decoration presented as progress.
- Charts, driver bars and the LESS rows appear fully drawn; only the score scale animates.

## What D-031 keeps (quoted)
- "**Traffic-light palette** (low / moderate / high in green / amber / red). Rejected."
- "**Score ring / radial gauge that fills.** Rejected."
- "**No animation library.** … `flutter_animate` was considered and rejected."
- "Only transform and opacity are animated (`FadeTransition` / `SlideTransition` /
  `Transform`); painted figures sit in a `RepaintBoundary`."
- "When the OS asks for reduced motion (`MediaQuery.disableAnimations`), every token
  duration is zero via `context.motion()`: no movement, no fades, count-ups show the final
  value."

## What is amended
1. **Duration and stagger values** (D-031 §2): new tokens below.
2. **"Never loops."** One ongoing motion is allowed, and only while it is bound to real
   progress: the scan sweep on the processing preview, which runs while "Detect pose" is
   active and stops when that stage ends. The demo trials' canned skeleton no longer loops on
   wall-clock time; its frame follows the pose stage's reported progress.
3. **Hero deferral** stands, now with a reason from the code: there is no shared element worth
   flying (the stepper is not the score card), and the hand-off is an overlap of the outgoing
   and incoming screens (below), which needs no `HeroController` on the `ShellRoute`.
4. **Painted charts** may animate their painter's progress value (draw-on), inside a
   `RepaintBoundary`. Still one controller per screen: parts take slices of it.

## Tokens (`Motion` in `app/lib/design_system/tokens.dart`)
| Token | Value | Use | Why |
|---|---|---|---|
| `fast` | 150 ms | hover, focus, press | unchanged; feedback must feel immediate |
| `base` | 250 ms | route, stage change, connector draw | unchanged |
| `slow` | 500 ms | main moves of a reveal, first-frame fade | unchanged |
| `long` (new) | 800 ms | chart draw-on, bar growth, band expansion, the ms count-up | a line drawn in under ~0.5 s reads as appearing, not drawing; the draw is the explanation |
| `stagger` | 70 ms (was 40) | offset between items that enter together | below ~60 ms a stagger reads as one fade |
| `lift` (new) | 20 px (`Space.x5`, was `Space.x2`) | entrance travel | on a projector, travel under ~16 px is not seen |
| `standard` / `emphasized` / `exit` | unchanged | | no bounce, spring or overshoot (project spec) |

**Cap.** The whole results choreography finishes within **2.2 s** of its first frame,
because an examiner is waiting for the answer. A widget test pumps fake time to check it.

## Rules
1. Every animation reads `Motion` through `context.motion()`. Under reduced motion every screen
   is at rest on its first frame, with no running ticker (tested).
2. **Skippable.** During the results reveal and the processing completion hold, any pointer
   down or key press jumps to the end (the reveal to rest; the hold straight to the result).
3. **No duration or curve literal in `lib/` outside `tokens.dart`** (a source test). Allowed,
   because they are not motion:
   - D-031's list: runtime timeouts (`clip_source_web.dart`, `report_output_web.dart`), video
     frame timing (`player.dart`), tooltip hover delays (`theme.dart`, `less_item_row.dart`);
   - runtime timing of the same kind: the mock pipeline's simulated stage times
     (`data/mock/`), the report's print settle and blob-URL revoke (`report_output_web.dart`);
   - `lib/pipeline/` (runtime, not UI).
4. **Route transitions.** Fade-through by default, including every nav-rail jump. A 12 px
   horizontal slide only within the flow new screening → processing → results → report:
   forward enters from the right, back from the left (owner choice, 2026-10-21).

## The processing screen (what is truthful)
- **The pipeline streams no per-frame landmarks to the UI.** `PipelineEvent` carries stage
  start, progress fraction and completion; landing events and the knee trace exist only in the
  final `ScreeningResult`. So:
  - On a real upload the preview shows the user's first frame (the one decoded at upload, now
    480 px wide instead of 160) with the scan sweep. No skeleton is drawn, because none
    exists yet. Decoding further frames for the preview was rejected: a second decode on the
    main thread competes with pose (NFR4) and would keep the File alive past pose (D-027 6).
  - The canned skeleton stays only for the demo trials, which are mock by design.
  - **The hook a truthful skeleton needs** (not built; a pipeline change): a `StageProgress`
    subtype, e.g. `PoseFrame(view, frameIndex, Float32List landmarks)`, emitted where the pose
    run receives each worker result (`pose_run.dart`, `worker_protocol.dart` already decode
    them), folded into `RunState` as the latest frame only.
- **Events and the knee trace animate at completion**, from the result's own numbers, during
  the hold before the hand-off, not at the moment their stages finish (owner choice,
  2026-10-21). The hold grows from about 0.5 s to about 1.1 s and is skippable.
- **Hand-off.** The processing screen fades and slides out (exit curve, `base`); the results
  reveal starts at 40 % of that exit, so the two overlap rather than cut.

## Performance (narrow exception to the test-clip rule)
Motion shares the main thread with the pipeline. The existing NFR harness
(`app/tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10`, D-027 / D-030) is run unchanged
on its existing OpenCap trial: before any code, after the processing-screen phase and after
the results phase, on the same machine and build flags. **This is the only use of a dataset
clip in this work**, by owner decision 2026-10-21: the CLAUDE.md rule (generated test patterns
only for browser checks) otherwise stands, and no video or screenshot is taken during these
runs. Screen captures of the motion use demo trial A only. Output stays outside the repo.
- The harness does not disable animation (no reduced-motion emulation): it measures the app as
  shown.
- Its NFR3 wall time ends when the run publishes `completed` (at `PipelineCompleted`), before
  the completion hold; the hold is not inside NFR3. Its long-task list is read after that, so
  it partly covers motion during the hold.
- **Pre-declared fail rule:** a worst-run longest main-thread task over 100 ms (NFR4) after a
  phase means that phase's motion is cut, and the numbers are reported as a result.

## Considered and rejected
- **A controller per animated widget.** One clock per screen with slices: one ticker, the
  order written in one place, and reduced motion or skip set one value.
- **Clip-rect draw-on for curves.** A rectangular clip reveals by x, so steep segments pop in;
  `PathMetric.extractPath` advances along arc length.
- **Faking per-frame pose or stage-time events.** Rejected (rule 8 spirit: report, don't dress
  up).

## Thesis sections to update
- Ch3 UI design (motion and visual system).
- Ch4 implementation (UI layer), with the before/after NFR numbers.

## SV sign-off date
Pending.

## Outcome, processing-screen phase (2026-10-21): fail rule triggered, motion cut
NFR harness, `subject7_DJAsym3`, 10 runs each, Chrome headed, CPU delegate (D-032 default),
same machine, same build flags; JSON outside the repo (`~/aclscreen-motion-captures/nfr/`).

| | Baseline (bfe3523 + D-033 text) | After the processing-screen motion (6f78ddf) |
|---|---|---|
| NFR3 wall time, median [max] | 14.54 s [15.08 s] | 14.30 s [14.94 s] |
| NFR4 longest main-thread task, median [max] | none ≥ 50 ms [52 ms] | none ≥ 50 ms [**244 ms**] |
| Heartbeat gap, median [max] | 60 ms [67 ms] | 58 ms [244 ms] |
| Long tasks over 10 runs | 4 | 4 |
| State, external requests, storage | belowCutoff ×10, 0, empty | belowCutoff ×10, 0, empty |

- **The worst run's longest task was 244 ms** (run 1 of 10; the other nine ≤ 53 ms). Over the
  pre-declared 100 ms, so the phase's motion is cut: commit 6f78ddf is reverted.
- **The cause was not isolated.** It is one task in the first run, which would fit one-off
  shader or paint-path compilation for the new painters, but that is a hypothesis: finding
  out needs more harness runs on the dataset clip than this decision's narrow exception allows.
- **NFR3 was already at its limit before any motion:** one baseline run took 15.08 s
  (NFR3 < 15 s). That is a finding of the baseline, not of this work.
- Demo-trial-A screen captures of the cut motion are kept outside the repo
  (`~/aclscreen-motion-captures/phase1/`) for the owner's review.

## The results phase (2026-10-21)
- **The harness covers the results screen.** In `--nfr` mode on Chrome it waits 3 s after the
  run publishes `completed` (to sample memory) before reading its long-task list and
  heartbeat, so NFR4 includes the processing hold, the hand-off and the start of the results
  reveal. This phase therefore gets the same before/after run and fail rule. Its "before" is
  the baseline above: the app code at the revert (a283880) is identical to bfe3523.
- **Two more tokens:** `Motion.barStep` 80 ms (driver bars grow in rank order, a step longer
  than the stagger so each bar reads alone) and `Motion.revealCap` 2.2 s (the reveal clock's
  length; `Reveal` asserts every slice ends within it instead of clipping silently).
- **Order** (`features/results/reveal_plan.dart`, one place): score card 0, player 70,
  drivers 140, checklist 210, curves 280, quality 350 ms. Bars from 390 ms, 80 ms apart, value
  counting with the bar; checklist rows in reading order from 350 ms, 70 ms apart, 8 px lift;
  curves drawn from 530 ms over `long`. Last motion ends near 2.0 s.
- **Flagged-row sweep uses the one risk colour**, not the volt accent: D-031 §6 rejected volt
  beside orange on LESS rows as a traffic light. Driver bars stay orange / neutral grey (the
  brief said teal; the app has no teal, and "colour pair unchanged" keeps grey).
- **The counter is the existing "Video checklist: N errors" line**, ticking up by each flagged
  row's points as the cascade passes it; the final line is what screen readers get. No
  "n of 17 flagged" string exists and `l10n/` is outside this session's scope.
- **The curves' band that fades in is the existing illustrative reference band.** A new
  landing-window band would need a legend string (`l10n/`), so none was added.
- **Reduced motion:** route transitions now take zero time too, so no transition clock runs.

### Outcome, results phase (ff47f0b): passes the fail rule
Same harness, trial, machine and flags; 10 runs.

| | Baseline | After the results motion |
|---|---|---|
| NFR3 wall time, median [max] | 14.54 s [15.08 s] | 14.27 s [14.35 s] |
| NFR4 longest main-thread task, median [max] | none ≥ 50 ms [52 ms] | 52 ms [**55 ms**] |
| Heartbeat gap, median [max] | 60 ms [67 ms] | 60 ms [64 ms] |
| Long tasks (≥ 50 ms) over 10 runs | 4 | 7 |
| State, external requests, storage | belowCutoff ×10, 0, empty | belowCutoff ×10, 0, empty |

- Worst NFR4 55 ms ≤ 100 ms: the motion stays. **A small worsening is reported:** 7 of 10 runs
  had one 50–55 ms task (7 long tasks in all), against 4 of 10 at baseline (4 in all).
  *Corrected 2026-10-21: an earlier version of this line said "8 of 10", a misreading of
  truncated harness output; the raw JSON gives 7.*

## Global micro-motion (2026-10-21)
- **Nav rail:** one active indicator (fill + accent bar) slides between items by transform;
  items no longer draw their own selected fill.
- **Segmented control:** one pill slides to the chosen segment. Segments keep their natural
  widths ("Upload" / "Record with webcam" differ a lot; equal widths overflowed the capture
  header at 390 px), so the pill is painted at each segment's measured place: paint only, no
  relayout. A segment fills itself only until the pill's first measurement exists.
- **Buttons:** press scale 0.98 (was 0.97) over `fast`; release already eased out. **Cards:**
  already border-colour on hover only, no shadow except the focus ring: unchanged.
- **Routes:** a 12 px slide only within new screening → processing → results → report (forward
  from the right, back from the left); every other move, nav-rail jumps included, is the
  D-031 fade-through. The run → result hand-off keeps its own (no route motion, the result
  reveals itself).
- **AnimatedCount** (shared): a number that changes while on screen moves to its new value
  over `long`; it shows its first value as is (a page visit is not a change). Used by the
  session page's counts. Screen readers get the final value.
- **Removed a decorative loop:** `SkeletonBox` (design-system gallery only) breathed forever;
  it is now static (rule 3).
- **Not separately harness-measured:** none of this runs during the pipeline or in the 3 s
  after it (the hand-off route is unchanged). The final confirmation run (below) measures the
  build with all of it in.

## Bounded bisect of the 244 ms (2026-10-21, owner rule: demo trial A first, then at most one
## diagnostic and one 20-run confirmation dataset set; if not isolated, keep only the
## painter-free parts)
Builds: **V0** = the branch after the global micro-motion (11e846a, no processing motion);
**V1** = V0 + the full processing-screen motion re-applied (the revert reverted, conflicts
resolved; saved as a patch outside the repo, `~/aclscreen-motion-captures/bisect/`). Each
no-dataset session is a fresh headed Chrome launch with the harness's long-task observer and
heartbeat, read 3 s after the result arrives; long tasks are timed against the click and the
result's arrival.

| Sessions (10 each) | V0 worst / runs with a long task | V1 worst / runs with a long task |
|---|---|---|
| Demo trial A | 62 ms / 9 (all ≈ 75 ms before the result: the results mount) | 54 ms / 6 (same task) |
| Generated test-pattern upload (single view, ends `NO_POSE`; preview, first-frame decode and sweep all run) | **185 ms** / 1 (session 1, 401 ms after the result), then 0 / 0 on a warm re-run | 0 / 0 |

- **The animation alone does not spike**, so the painters were not pre-warmed (the owner's
  rule made pre-warming conditional on that).
- **A cold first-session task exists without any processing motion** (V0's 185 ms, gone when
  re-run warm). The 244 ms fits that pattern (run 1 of the first set after a new build), but
  this is inference, not a reproduction.
- **Diagnostic dataset set (V1, full processing motion, 10 runs, harness unchanged):** worst
  NFR4 **53 ms**, 4 long tasks (baseline: 4), NFR3 median 14.21 s [max 14.32 s], heartbeat
  max 68 ms, 0 external requests, empty storage. **The 244 ms did not reproduce.**
- **Verdict under the owner's rule: not isolated** (never reproduced, so no part of the
  processing motion could be pinned). Kept: the painter-free parts only, the stepper's
  connector draw-on and the stage-time count-up (f980f4a). Cut: scan sweep, landing strip,
  progress-bound demo skeleton, first-frame preview (and the 480 px thumbnail), the
  overlapping hand-off and its skippable hold. **Consequence:** the processing preview keeps
  D-031's wall-clock loop of the canned skeleton, which rule 3 of this decision would forbid;
  it stays because the owner's bisect rule keeps only the painter-free parts.
- **Reduced motion, stepper:** a state change under zero durations leaves a one-frame ticker
  tail (the step glyph's switcher, unchanged since D-031) with nothing moving; it is gone on
  the next frame. The tests state this.

### 20-run confirmation of the final build (f980f4a): not completed
- Attempt 1 crashed in the harness (Node exit); the log was truncated by the session's own
  `tail`, so the failing step is unknown. No result file was written.
- Attempt 2 (full log, `~/aclscreen-motion-captures/nfr/confirm_final_20.log`): run 1
  completed (NFR3 13.84 s, NFR4 52 ms, heartbeat 62 ms, belowCutoff, 0 external, empty
  storage); run 2 timed out after 30 s waiting for the capture page's "Two-view" button, before
  any clip was chosen, and the harness exited.
- Not reproduced without the dataset: 6 of 6 fresh contexts in one browser on the same build
  found and clicked "Two-view" with no page errors. The same harness ran 40 of 40 runs on the
  other builds of this work, including V1, which contains all of the results and global
  micro-motion code. **No further dataset set was run: the budget is spent; the owner decides.**

### Found on the way (pre-existing, not changed)
- The nav rail's buttons expose their label twice to assistive technology ("Session\nSession";
  the same on the shell before this work). A screen-reader defect outside this decision.

## Owner follow-up (2026-10-21): restore the pieces that add no new painter
The owner did not apply the full processing-motion patch. Each piece was classified by
whether it adds a new `CustomPainter`; those that do not are restored (ec341b4), and no
motion is gated to demo trials.

| Piece | New CustomPainter? | Now |
|---|---|---|
| Stepper connector draw-on (`Transform` scale) | no | kept (f980f4a) |
| Stage-time count-up (`AnimatedCount`) | no | kept (f980f4a) |
| Scan sweep (2 px `ColoredBox` moved by `Transform.translate`, only while pose is active) | no | restored |
| Demo skeleton bound to pose progress (the existing `SkeletonPainter`, not a new one) | no | restored |
| A recording's first frame in the preview (`Image.memory` fade; 480 px thumbnail; subtitle "Video from this device") | no | restored |
| Overlapping hand-off and its click/key-skippable hold (transform and opacity, one clock) | no | restored |
| Landing strip: event markers, window band, knee trace (`_LandingStripPainter`) | **yes** | **out** |

- **The hold is D-031's again** (500 ms completed, 1 s failed): with no strip there is nothing
  to draw during it. The result arrives at 40 % of the 250 ms exit.
- **Not gated:** the sweep and the hand-off run on every run. The skeleton shows only on demo
  trials because a recording has no landmarks in the UI until the pipeline exposes them (the
  `PoseFrame` hook above); a recording shows its own first frame instead.
- **Rule 3 holds again:** the canned skeleton no longer loops on wall-clock time; the one
  ongoing motion is the sweep, bound to the pose stage.

## Separate finding: a cold first-session long task, independent of the motion
On the build with **no** processing motion (V0), the first fresh-browser session of the
test-pattern set had a **185 ms** task 401 ms after the result arrived; the nine after it
had none, and a warm re-run of the same ten had none. So a first session after a build (or
after a while) can carry a long task that the motion did not cause. From here on, harness
sets are reported **cold (run 1) and warm (runs 2–n) separately**. The 244 ms that cut the
processing motion was run 1 of its set: consistent with this, not proven by it.

## The "Two-view" timeout (confirmation attempt 2, run 2): root-cause work
- **What failed:** after run 1 completed normally, run 2 (a fresh context in the same
  browser) waited 30 s for the capture page's "Two-view" button and the harness exited. This
  is before any clip is chosen. Attempt 1's failing step is unknown (log truncated by the
  session).
- **Not reproduced without the dataset (0 misses in 36 sessions on the final build):**
  - 20 fresh contexts in one browser with the harness's own start (network idle, service
    worker ready, 800 ms, semantics placeholder click, CDP `Performance.enable`): Flutter's
    first frame landed at ≈ 0.4 s, long before the click; the button was found every time.
  - 10 consecutive harness-shaped runs with a generated test-pattern clip (Two-view, side
    Left, two uploads, Run screening, result, close): all completed.
  - 6 earlier fresh-context checks: all found it.
- **Phase 3 not implicated:** the capture page's segmented pill, buttons and route slides
  worked in every one of those sessions, and the harness ran 10 of 10 on the diagnostic build,
  which contains all of the global micro-motion. No orphaned browser processes were found.
- **No code bug identified, so no fix.** The one path not replayable without the dataset is a
  full successful real run immediately before the next context. Not root-caused.
- **Status: unreproduced, with 19 clean post-real-run transitions.** In the final 20-run
  confirmation (below), each of runs 2–20 opened a fresh context and the capture page right
  after a full successful real run in the same browser (the exact transition that failed),
  and found "Two-view" every time: 19 of 19.
- **Evidence for next time:** the harness now writes a text dump of the page when a run fails
  (route, Flutter first frame, semantics on or off and its labels, the hook's phase, the ARIA
  tree) to the temp folder; never a screenshot (d0ca0de).
- **Found while checking:** the nav rail's doubled labels (fixed separately, 7a96268); the
  harness never clicks the nav rail, so this was not the cause.

## 20-run confirmation of the final build (2026-10-21, the last extra dataset set)
Final build: everything above plus the no-new-painter restore and the nav-label fix
(7a96268; e2e build ff853834d9d28e22). Harness unchanged, restarted from zero, Chrome headed,
CPU delegate. **20 of 20 runs completed; no failures, no retries.** Log and JSON outside the
repo (`~/aclscreen-motion-captures/nfr/confirm2_final_20.*`).

| | Cold (run 1) | Warm (runs 2–20) | Baseline, 10 runs (for reference) |
|---|---|---|---|
| NFR3 wall time, median [max] | 14.54 s (14,544 ms) | 14.65 s [**16.12 s**] | 14.54 s (14,541.5 ms) [15.08 s] |
| Runs at or over 15 s (NFR3 < 15 s) | 0 | **3 of 19** (16.12, 15.23, 15.18 s) | 1 of 10 |
| Pose stage, median | 14.32 s | 14.46 s | 14.39 s |
| NFR4 longest main-thread task, worst | none ≥ 50 ms | **54 ms** | 52 ms |
| Runs with a long task (≥ 50 ms) | 0 | 11 of 19 (one task each) | 4 of 10 |
| Heartbeat gap, worst | 51 ms | 67 ms | 67 ms |
| State, external requests, storage | belowCutoff, 0, empty | belowCutoff ×19, 0, empty | belowCutoff ×10, 0, empty |

- **NFR4 passes the pre-declared rule** (worst 54 ms ≤ 100 ms) cold and warm. The final build
  keeps its motion.
- **More runs carry one 50–54 ms task** than at baseline (11 of 19 warm against 4 of 10),
  in line with the results phase (7 of 10). Reported, not a rule breach.
- **NFR3 is exceeded in 3 of 20 runs (worst 16.12 s).** The excess is inside the pose stage
  (the worst run's pipeline time was 16.0 s); NFR3's clock stops before the completion hold.
  The diagnostic build, which also ran the scan sweep during pose, had the fastest pose stage
  of all sets (median 14.01 s), so there is no evidence here that the motion slows pose; it
  looks like CPU pose-time variance on this machine, which was already at the limit at
  baseline (1 of 10 over). That is an inference. NFR3 had no pre-declared fail rule in this
  decision, so nothing was cut on it; it is reported for the owner and for Ch4.
- **The cold run's 14.54 s is its own measurement, not the baseline median copied across:**
  run 1's raw `wallMs` is 14,544 (JSON and the harness's log line agree); the baseline median
  is 14,541.5 ms, the middle of ten different runs. They differ by 2.5 ms and round alike.

## Delegate: every motion check here ran on CPU
All harness sets in this decision ran on the **CPU** pose delegate, the app default since
D-032, so the motion was measured against the slower, main-thread-heavier pipeline. The
headline numbers reported elsewhere on **GPU** (D-027: end to end 8.3 s, longest task 71 ms,
max 84) were not re-measured with this motion. **Re-measure the GPU headline numbers once at
code freeze**, with the same harness, cold and warm reported separately, before they go into
Ch4.

## Addendum (2026-10-21): page entrances on every nav page
Not a new decision: the same Reveal clock and RevealIn, extended to the pages the nav opens.

- **What was added.** Home, New screening, Session, Methodology and Report each wrap their
  content in one `Reveal` (one controller per page) and mark their first blocks with
  `RevealIn.slot(n)`: each rises `Space.x3` (12 px) and fades in over `base`, `stagger` apart,
  in reading order. `Reveal.total` is now a constructor parameter; the results reveal keeps
  the default (`Motion.revealCap`), pages pass `Reveal.pageTotal`. The hand-over fraction
  (0.4) moved into `Motion.handover`, shared by route transitions, the processing hand-off and
  page entrances. No new duration or curve literal, no new painter, no new dependency.
- **The 0.7 s cap, and why.** Pages are revisited many times in a session (the results reveal
  is seen once per run), so a page entrance must be short enough never to feel like a wait:
  it starts after `0.4 × base` (100 ms, when the route's fade-through hands over, so the two do
  not double-fade), staggers at most six blocks, and ends at
  `0.4 × base + 5 × stagger + base` = 100 + 350 + 250 = **700 ms**, derived from tokens.
  There are six steps: every block from the sixth on enters with the sixth, so the total
  stays 0.7 s and nothing shows before the blocks above it. (The first version drew blocks
  past the sixth at rest from the first frame, so Home's footer appeared before the blocks
  above it; changed at the owner's review, 2026-10-21. Home's view-all button, Home's footer
  and Methodology's closing disclaimer now take slots.) Tested: Home's footer is not fully
  visible on the first frame (a check that failed on the first version), moves in step with
  the sixth block, and is fully visible at rest.
- **When it plays.** Only when the page is navigated to (a new route makes a new page state);
  rebuilds, resizes and provider refreshes don't replay it (tested). A past result opened from
  Session history is unchanged (no reveal). Reduced motion: at rest on the first frame. Any
  pointer down or key press skips to rest.
- **Never blocks input.** Transform and opacity only; no `IgnorePointer`, no delayed enabling.
  Tested on the capture page, opened both by URL (the harness's way) and by navigation: on
  the page's first frame, mid-entrance and at rest, "Two-view", "Choose file" and the upload
  zone answer hit tests, and a tap on Two-view changes the setup from single view to two-view.
  (On in-app navigation the router builds the page one frame after `go()`; its first frame is
  the next one, and it is tappable there.)
- **Harness check (no dataset clip).** On a release build of this branch, 10 consecutive
  harness-shaped runs with a generated test-pattern clip (Two-view, side Left, two uploads,
  Run screening, result, close): **10 of 10 completed**, both on the first version and again
  after the sixth-step change. Video of switching through every page
  on demo trial A: `~/aclscreen-motion-captures/pages/pages-nav-demo-a.webm`.
- **Not measured:** no NFR dataset set was run for this (the entrance runs before a run starts
  and after it ends; the harness's 3 s post-completion window stays on the results screen).
