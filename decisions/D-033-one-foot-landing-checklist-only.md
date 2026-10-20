# D-033 A one-foot landing is checklist-only

- **ID:** D-033
- **Date:** 2026-10-20
- **Status:** ACCEPTED (owner decisions 2026-10-20: the item table and the wording rules;
  2026-10-21: the far_leg_no_ic two-view outcome below; SV sign-off pending)
- **Amends:** D-027 (per-foot `NO_DESCENT` / `NO_IC` / `NO_KFMAX_IN_WINDOW` are not
  failures; the trial continues with the other foot). Applies D-018's "checklist only"
  state to a new case.

Recorded before any code.

## Why
- **D-032 makes this case real.** A foot that stays on the box, or is hidden behind it, now
  gets `NO_DESCENT` instead of a jitter IC. So D-027's "continue with the other foot" is now
  reached, and the app then scores the trial as if both feet had landed:
  - two-leg items are computed from one leg;
  - an estimate is shown from a feature row unlike any the model was evaluated on.
- **No trial in the evaluation had one foot.** In the D-032 audit's 1,296 trial ×
  configuration × landmark-source rows, not one has exactly one foot with an IC, under d010
  or d032 (`ml/spikes/2026-10-20-descent-d032/audit/events.csv`). The limits of agreement say
  nothing about one-foot trials, so no estimate and no range are shown (D-018: a number is
  shown only where the evaluation supports it).
- **The checklist still says something true** about the leg that did land, as long as each
  item is labelled with what it was measured on, and items that need both feet aren't shown
  as scored.

## What changes
1. **Trigger:** exactly one foot has an IC (the other `NO_DESCENT`, `DESCENT_GAP`, `NO_IC` or
   `NO_KFMAX_IN_WINDOW`). Two-view and single view alike. No foot: unchanged, `NO_EVENTS`.
2. **State:** D-018 "checklist only". No estimate, no range, the model isn't run and has no
   attributions.
3. **Items** (owner-approved table):

   | Class | Items | Shown as |
   |---|---|---|
   | Per-foot, scored from the visible leg | 1, 4, 5, 9, 10, 15 | scored, tagged "Right leg only" / "Left leg only" |
   | Two-foot (bilateral or a two-leg average) | 2, 7, 8, 11, 12, 13 | not assessable: one foot's landing wasn't detected |
   | Built from two-foot items | 16 (adds 12 and 13), 17 (uses 16) | not assessable |
   | Trunk, at the visible foot's contact | 3, 6, 14 | scored (a whole-body measure, not two-sided) |

4. **No error count anywhere** for a one-foot trial: not on Results, not in the report, not
   in a caption. A total over some items reads as the trial's LESS total, and it isn't one.
   Only the flagged items are listed.
5. **Notice**, on Results and in the report, in the failure-card style: what happened, then
   how to refilm. For example: "Only the right foot's landing was detected. Items that need
   both feet aren't assessed, and no score is estimated." Tip: "Make sure both feet stay in
   frame and aren't hidden behind the box."
6. **No foot cleared the minimum drop** (every foot `NO_DESCENT` → `NO_EVENTS`): the reason
   names it and how to fix it, for example "The drop was too small to detect a landing. Use a
   box about 30 cm high." (the LESS protocol height; D-032 measured 29–31 cm in the OpenCap
   trials).
7. Two fixes found on the way, not decisions: the player caption says "(demo data)" only for
   demo results, and the report's empty fact label becomes "Measurable items".

## What it doesn't change
- The pipeline's per-foot events, features and the model. Python is untouched: the
  training set has no one-foot trial.
- Two-foot trials, single-view checklist-only trials, and every failure.

## Evidence (after the code)
- App tests: the adapter's item masking and tags, the notice, no count in any text, the
  "drop too small" reason.
- Goldens, outputs stated before they're generated:
  - `far_leg_no_ic`: both feet `DESCENT_GAP`, `NO_EVENTS`, unable to assess, in both views
    (wrong for the app's two-view path: see Outcome);
  - `one_foot_on_box`: left foot `NO_DESCENT` (realistic jitter now fails the drop
    threshold), right foot IC 30, checklist only with the masking above.
  If the code gives anything else, it's reported, not adjusted.

## Outcome (2026-10-20/21)
- **`one_foot_on_box`:** left foot `NO_DESCENT`, right foot IC 30 (KFmax 44), checklist only
  with the masking above, in both views. As stated.
- **`far_leg_no_ic`:** the port gives `DESCENT_GAP` on both feet and `NO_EVENTS` in both
  views, and the app's single view gives that too. As stated.
  **The two-view expectation was wrong.** Losing frontal frames 14–34 (the frame-level gate)
  leaves the app's two-view sync, which Python doesn't have and which runs before events, too
  few tracks: unable to assess, `SYNC_TOO_FEW_TRACKS`. The owner accepted this as the expected
  two-view result (2026-10-21); the golden and the code are unchanged, and the test asserts it.
- **`low_step`** (D-032): every foot `NO_DESCENT` gives "The drop was too small to detect a
  landing" with the 30 cm fix. Single view; the 30-frame clip is too short for the two-view sync.

## What it invalidates
- D-027's "the trial continues with the other foot" for scoring: it continues, as
  checklist only.
- app/README's state table (a third route into "checklist only").

## Thesis sections to update
- Ch3 UI design (result states), Ch3 exclusion and per-foot handling, Ch5 limitations (one-
  foot trials are outside the evaluated population).

## SV sign-off date
Pending.
