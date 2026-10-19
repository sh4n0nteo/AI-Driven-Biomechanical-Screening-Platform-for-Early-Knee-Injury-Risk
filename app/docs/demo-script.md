# Demo script (local, Chrome)

Four moments, in click order, about 4 minutes. Every moment uses the built-in
demo trials, so nothing depends on a real clip. Design reasoning: D-030.

## Before the room (once, on the demo machine)

1. Build the release bundle from the main checkout (D-029: local only):
   ```bash
   cd app
   ./tool/fetch_vendor.sh     # once per checkout: the pose runtime (D-019); needs network
   ./tool/build_web.sh        # release build + strict CSP
   python3 -m http.server -d build/web 8080
   ```
   The demo trials run without the pose runtime; a real upload needs it. Never present
   from `flutter run` (a debug build is several times slower).
2. A synthetic test-pattern clip for moment 4 (CLAUDE.md: never a participant or
   dataset clip):
   ```bash
   ffmpeg -f lavfi -i testsrc2=size=720x1280:rate=60:duration=3 \
          -c:v libx264 -pix_fmt yuv420p ~/Desktop/test-pattern.mp4
   ```

## Pre-demo checklist (every time, in this order)

- [ ] Laptop on mains power; **macOS Low Power Mode off** (System Settings → Battery).
      With it on, Chrome was capped at 30 frames per second in testing.
- [ ] **Profile or release build** served locally (above), not `flutter run`.
- [ ] Chrome: open `http://localhost:8080` in a **fresh Incognito window**, or press
      **Cmd+Shift+R** (hard reload), so the newest build loads.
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

### 4. Upload (about 30 s)
New screening → drag `~/Desktop/test-pattern.mp4` over the window.
- "The drop zone answers the drag; the card shows the clip's first frame, made in
  this tab. Nothing is uploaded or saved." Point at the validation messages.

Close with the **Report** button (top bar, on a result): the A4 preview fades in; the
PDF is built in the browser.
