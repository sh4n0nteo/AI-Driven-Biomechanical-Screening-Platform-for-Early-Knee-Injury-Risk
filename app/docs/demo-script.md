# Demo script (local, Chrome)

Four moments, in click order, about 5 minutes. Moments 1 to 3 use the built-in demo
trials; moment 4 is a live upload, with a fallback if it fails. Design reasoning: D-031.

## Before the room (once, on the demo machine)

1. Build the release bundle from the main checkout (D-029: local only):
   ```bash
   cd app
   ./tool/fetch_vendor.sh     # once per checkout: the pose runtime (D-019); needs network
   ./tool/build_web.sh        # release build + strict CSP
   node tool/serve.mjs        # the static host (D-030): http://127.0.0.1:8080/
   ```
   The demo trials run without the pose runtime; the live upload (moment 4) needs it.
   Never present from `flutter run` (a debug build is several times slower).
2. A synthetic test-pattern clip, the fallback for moment 4 (CLAUDE.md: never a
   participant or dataset clip for testing):
   ```bash
   ffmpeg -f lavfi -i testsrc2=size=720x1280:rate=60:duration=3 \
          -c:v libx264 -pix_fmt yuv420p ~/Desktop/test-pattern.mp4
   ```

## Pre-demo checklist (every time, in this order)

- [ ] Laptop on mains power; **macOS Low Power Mode off** (System Settings → Battery).
      With it on, Chrome was capped at 30 frames per second in testing.
- [ ] **Pose runtime installed and the release build passes:** in `app/`,
      `./tool/check_hashes.sh vendor && ./tool/check_hashes.sh model` prints no
      mismatch, and `./tool/build_web.sh` finishes without error. Without the runtime
      the live upload fails.
- [ ] **Profile or release build** served locally (above), not `flutter run`.
- [ ] **Phones for moment 4:** both set to H.264 (iPhone: Settings → Camera → Formats →
      **Most Compatible**; HEVC is refused) and the same frame rate, 60 fps
      (Settings → Camera → Record Video → 1080p at 60 fps). AirDrop on.
- [ ] **Default address only:** `http://127.0.0.1:8080/`, with no `?delegate=` in it. The
      demo shows the default path, CPU pose (D-032): the delegate the model was trained
      and evaluated on, and the range the app shows by default. `?delegate=gpu` is for
      checks only.
- [ ] Chrome: open `http://127.0.0.1:8080/` in a **fresh Incognito window**, or press
      **Cmd+Shift+R** (hard reload), so the newest build loads. The app keeps an offline
      copy of itself (D-030 service worker), so after a rebuild an ordinary reload can
      still show the previous build; Incognito always starts clean.
- [ ] Projector at 1280×720 or more; Chrome full screen (**Ctrl+Cmd+F**). Check light
      vs dark in the room; light usually survives a washed-out projector better
      (theme button, top right).
- [ ] OS "Reduce motion" **off** (System Settings → Accessibility → Display), or the
      animations are skipped. (Turning it on is itself a good accessibility point.)
- [ ] **Warm-up, after the reload:** run demo trial A once and **open one report
      once**. The first report of a page load costs one ~190 ms frame (first build
      of the A4 preview); afterwards it opens smoothly. Then go back to Home.
      Results stay in the tab's memory, so don't reload again before presenting.

## The moments

### 1. A screening, start to result (about 60 s)
New screening → **A · Range crosses the cut-off**.
- *Processing:* "Each step is a real pipeline stage reporting real progress, not a
  timer. Nothing below a step moves when it starts or finishes."
- *Hand-off and reveal:* "The point travels to the estimate, the range grows out of it,
  and only then does the state appear, so the screen never shows a number beside a
  state that number wouldn't give. One risk colour; inconclusive is drawn, not coloured."

### 2. From a checklist item to the body (about 60 s)
Scroll to the **LESS checklist** and click **05 · Medial knee position at initial
contact** (flagged).
- "The playhead glides to the frame so you can follow it; the video seeks once."
- "The joints this item is judged on are ringed: in the risk colour because it's
  flagged." Click **03 · Trunk flexion** (not flagged): "a neutral ring; no green,
  so the screen never says safe."
- Optional: press **Tab** into "What moved the estimate", then **Enter**: everything
  clickable is keyboard reachable, with a visible focus ring.

### 3. An honest failure (about 45 s)
New screening → **C · Low landmark quality**.
- "When the landmarks are too uncertain, the screen refuses to score. It shows which
  joints, when (the hatched band on the timeline), and how to refilm." Click
  **Show frame 37**.

### 4. Live upload: the presenter's own drop jump (about 90 s)
**Box:** a box or step about **30 cm** high (the LESS protocol height). Lower than that,
the drop may be too small to count as a landing (D-032), and the app now correctly says
"The drop was too small to detect a landing" instead of guessing one. Check both feet
leave the box and stay in frame: if only one foot's landing is seen, the result is
checklist only (D-033).

A helper films the presenter doing one drop vertical jump off the box, on two phones
at once: one in front, one to the side at hip height, whole body in frame
(the placement diagram on the New screening page shows where). Keep each clip 1.5 to
12 s, start and stop both phones around the same jump. **Keep them short (about 3 s
around the jump):** CPU pose time grows with every frame (73 ms per frame on this laptop).
- AirDrop both clips to the laptop. New screening → **Two-view** → drop the front
  clip on **Front camera**, the side clip on **Side camera** → choose which side of
  the presenter the side phone filmed → **Run screening**.
- "This is the real pipeline on a clip filmed a minute ago: pose, landing events,
  kinematics, the model and the checklist, all in this tab. Nothing is uploaded or
  saved."
- *While it runs, read the time line out* (under the steps): "About … s for two clips on
  this device · Elapsed … s". The expected time is measured during this run on this
  laptop, from the frames done so far; it isn't a stored figure. On CPU expect tens of
  seconds for two clips, not the few seconds of the demo trials. Say why: "CPU pose is
  slower than the spec's 40 ms per frame. We kept it because it's what the model was
  trained and evaluated on (D-032)."
- *Narrate the stages as they tick*, so the wait is the explanation:
  1. **Validate video:** format, length, resolution, frame rate.
  2. **Detect pose:** 33 body landmarks per frame, both clips at once, each in its own
     worker; the bar is the share of frames done.
  3. **Find landing events:** initial contact and peak knee flexion, from the ankle's
     drop and the knee angle.
  4. **Measure kinematics:** knee, hip and trunk angles, stance width, contact timing.
  5. **Score:** the model's estimate of the mocap-rule LESS total, and its range.
  6. **Explain:** what moved the estimate, and the 17-item checklist.
- If the result is "Unable to assess", that's the honest path from moment 3: read out
  the reason it gives.

**Fallback if the live run can't happen** (phones, AirDrop or the clip fails
validation): drag `~/Desktop/test-pattern.mp4` over the window to show the drop zone,
the first-frame preview and the validation messages, then **don't press Run** (a test
pattern has no person in it). Say what the live run would have shown and point back
to the trial A result.

Close with the **Report** button (top bar, on a result): the A4 preview fades in; the
PDF is built in the browser.
