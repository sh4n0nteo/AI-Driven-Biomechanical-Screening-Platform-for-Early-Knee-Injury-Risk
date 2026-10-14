# D-010 Operationalising CP1's initial-contact method

- **ID:** D-010
- **Date:** 2026-10-14
- **Status:** ACCEPTED (decided and accepted by the project owner on 2026-10-14; SV sign-off pending)

## What changed
CP1 §3.4.2 (verbatim):

> "IC is taken as the first frame following the descent at which v(t) crosses zero from
> negative to non-negative and remains non-negative for k consecutive frames, with k set to
> remove any single-frame noise. The candidate frame is then refined to the local minimum of
> ankle vertical position within a small neighborhood of frames."
> v(t) = [y(t+Δt) − y(t−Δt)] / (2Δt)

CP1 leaves k, the neighbourhood and "the descent" open. They are set once, before any IC
result on OpenCap exists, minimally:

| Parameter | Value | Constant (`shared/pipeline_config.json`) | Source |
|---|---|---|---|
| k (hold) | 2 frames: the smallest k that rejects a single-frame crossing | `IC_VELOCITY_HOLD_FRAMES` | cp1-proposal |
| Refinement neighbourhood | ±2 frames around the candidate | `IC_REFINE_HALF_WINDOW_FRAMES` | cp1-proposal |
| "The descent" | see below; midpoint fraction 0.5 | `IC_DESCENT_MIDPOINT_FRACTION` | operational |

**"The descent"** is the first fall of the ankle from its starting height (the box) through
the midpoint between starting and lowest ankle height:
- **Starting height** = the first valid frame of the filtered signal. There is no averaging
  window, so no extra parameter.
- **Lowest height** = the minimum over the clip.
- **The descent passes** the level `start − 0.5 × (start − lowest)`.
- **Peak downward velocity** is searched from the first valid frame to the end of the descent
  window.
- **The descent window ends** at the first frame after the midpoint crossing where vertical
  velocity is ≥ 0 (the next upward crossing). The rebound jump comes after that rise, so its
  landing is excluded.
- **The CP1 search** (crossing + k-hold + refinement) starts after the peak downward velocity.

The same descent window bounds candidate (iii), impact: peak upward acceleration of the
ankle between peak downward velocity and the end of the window. The ankle is used, not the
heel: it is gated in both views (D-009), and CP1 names the ankle.

Candidate (ii) is a faithful port of the app's rule (`app/lib/domain/landing_events.dart`,
`detectLandingEvents`), unchanged. Its two constants are now also in the shared file
(`APP_GROUND_TOLERANCE_FRACTION` = 0.006, `APP_MIN_DROP_HEIGHT_FRACTION` = 0.04), with the
same values as the app's `screening_config.dart`.

Image y increases downward. All three candidates work on vertical height UP
(height = −image y for video, +Y for the .trc), so "downward velocity" is negative.

## Why
The project owner first specified "search after the frame of peak downward ankle velocity",
which ignored the rebound jump. That was the owner's error, not CP1's text. The data
(checked before any IC result) show that the peak downward velocity over the whole clip is
often not the drop:
- **Mocap ankle markers:** for 54 of 120 feet (8 of 10 subjects), it falls 1.0–1.4 s after
  force-plate IC, on the rebound landing.
- **Video:** it is the clip end (IC + 60 to + 82 frames) for 12 frontal trial-feet, and 25–78
  frames from IC for 27 of 50 lateral near feet.
- **Consequence:** without a definition of "the descent", candidates (i) and (iii) would
  search after the wrong descent by construction.

The midpoint rule uses relative heights, so it works the same on pixels and millimetres and
the mocap floor can run the identical detector.

**What this means for the deployed app.** The app's detector (candidate ii) faces the same
two-landing problem on real clips. It takes the first frame at which the foot reaches
"ground" after being elevated, but its ground level is the lowest foot position over the
**whole clip**. If any later frame sits lower than the first landing by more than the
tolerance (0.006 × image height = 7.7 px at 1280), the first landing never counts as on the
ground. IC then lands on a later frame, typically the rebound landing. The cause can be the
rebound landing itself, a deep squat or one bad frame.

This is confirmed on the real Dart code: in the golden case `later_lower_ground`
(`ml/tests/data/app_landing_events_golden.json`), `detectLandingEvents` returns IC = frame 54
(the rebound landing) instead of 25 (the drop). So the app needs an explicit descent window
too (this rule, or an equivalent). Any change to the app goes through D-004's outcome and an
app session.

## What it invalidates
Nothing in CP1. It fills in parameters CP1 leaves open. D-004's candidate list is unchanged.

## Thesis sections to update
Ch3 §3.4.2: state k = 2, the ±2-frame refinement and the descent definition, quoting this
decision.

## SV sign-off date
(pending)
