# D-031 UI motion and visual polish: tokens, no animation library, no traffic light, no ring

- **ID:** D-031 (written as D-030 on branch `ui-motion-polish`; see Numbering)
- **Date:** 2026-10-19
- **Status:** ACCEPTED (owner decision 2026-10-19; SV sign-off pending)

Recorded before any code on branch `ui-motion-polish`. It changes how the app moves and is
laid out, not what it shows: no pipeline, model, rule, threshold or result wording changes.
Only `app/lib/design_system/`, `app/lib/app/` and `app/lib/features/` are touched.

**Numbering.** This decision was written and committed as D-030 on `ui-motion-polish`
(commits 7b6986c to d20228b say D-030). Meanwhile PR #3 merged a different D-030 (local
serving, offline cache and cross-browser evaluation) into the main line. At the merge
this one was renumbered D-031, with every code and doc reference that this branch added;
the pushed commit messages were left as they are (no history rewrite).

## What changed
1. **Direction: "precision lab instrument".** The existing graphite + one-accent palette,
   sharp radii and mono labels stay. Motion is used to explain a change of state (a stage
   finishing, a result arriving, a jump to a frame), not to decorate.
2. **Motion tokens** in `app/lib/design_system/tokens.dart`, used by every animation; no
   other duration or curve literal in `lib/`. The exceptions are not motion: runtime
   timeouts, video frame timing, and tooltip hover delays (how long before a tooltip
   opens, not how it moves):

   | Token | Value | Use |
   |---|---|---|
   | `Motion.fast` | 150 ms | hover, focus, press, small state swaps |
   | `Motion.base` | 250 ms | route transitions, stage changes, expanding panels |
   | `Motion.slow` | 500 ms | the result reveal's main moves; the processing hand-off pause |
   | `Motion.stagger` | 40 ms | offset between list rows that enter together |
   | `Motion.standard` | ease-out cubic | state changes, enters |
   | `Motion.emphasized` | `Cubic(0.2, 0, 0, 1)` | reveals (score scale, count-up) |
   | `Motion.exit` | ease-in cubic | leaves |

3. **Reduced motion.** When the OS asks for reduced motion
   (`MediaQuery.disableAnimations`), every token duration is zero via `context.motion()`:
   no movement, no fades, count-ups show the final value. Only transform and opacity are
   animated (`FadeTransition` / `SlideTransition` / `Transform`); painted figures sit in a
   `RepaintBoundary`.
4. **No animation library.** Flutter Web paints to a canvas, so CSS transitions and the
   View Transitions API do not apply; Flutter's own implicit and explicit animations are
   the platform-native tool. `flutter_animate` was considered and rejected: it is syntax
   over `AnimationController`, which the SDK already has, and every dependency widens the
   privacy audit (`app/pubspec.yaml`).
5. **Result reveal order.** Scale point and range grow in, the estimate counts up to the
   precision the scale shows (one decimal), and only after the count has landed does the
   state badge appear, so no intermediate number is shown next to a state it would not
   produce.

6. **Joint highlight on the skeleton.** Hovering or selecting a LESS row rings the joints
   the item is judged on. A flagged item's ring uses the one risk colour; any other item's
   ring is neutral ink (graphite in the light theme, near-white in the dark), never the
   accent. The first version ringed non-flagged items in the accent (volt / olive green);
   beside the orange flagged ring that read as a pass/fail traffic light, which the
   README colour policy and D-018 reject. Changed 2026-10-19 at the owner's review.

7. **Results layout at projector size (Phase 3).** The demo is 1280×720. The window width
   includes the 232 px nav rail, so the score card and player split 1:1 below the max
   content width (1440 px) and 1:2 above; "What moved the estimate" and the LESS
   checklist sit side by side only from 1440 px (a checklist row wraps below 460 px),
   stacked otherwise. The Report action moved from its own row into the top bar beside
   the trial title (tablet and up; on a phone it stays at the top of the page). The
   whole result (score, range, state, explanation, disclaimer) now fits above the fold
   at 720 px.

## Considered and rejected
- **Traffic-light palette (low / moderate / high in green / amber / red).** Rejected.
  The app has one risk colour, and "below the cut-off" is neutral (app/README design
  decisions). Green would read as "safe", which a screen cannot claim. Bands would also
  re-introduce the graded verdict D-018 removed. The model's 95 % limits of agreement span
  about ±2.4 points, and it never estimated ≥ 5. So the honest outputs are
  the five D-018 states, not risk levels.
- **Score ring / radial gauge that fills.** Rejected. A ring reads as "percent of
  something full" and hides the two things the result actually is: an estimate with a
  range, and its relation to the cut-off. The existing linear 0–19 scale with whisker and
  cut-off line is animated instead.
- **Shared-element (Hero) route transitions.** Deferred. They need a `HeroController` on
  the `ShellRoute` and add little over a fade-slide for a linear flow.
- **Animated scrubbing to a LESS item's frame.** Rejected. The playhead indicator glides;
  the video seeks once to the target frame. Scrubbing through frames would decode
  intermediate frames for no information.

## Thesis sections to update
- Ch3 UI design (motion and visual system).
- Ch4 implementation (UI layer).

## SV sign-off date
Pending.
