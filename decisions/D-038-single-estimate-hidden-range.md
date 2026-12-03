# D-038 Show the estimate as one number; the range decides the state but is not drawn

- **ID:** D-038
- **Date:** 2026-12-01
- **Status:** REJECTED (owner decision 2026-12-03: range restored; see Reversal)

Amends D-018 §1–3 (and D-037's "keep a numerical score, agreement interval and its
explanation together") for what the user sees. Written before the app code changes. No change
to the model, the limits, the cut-off or the state rule.

## What changed
1. **Shown:** the estimate as one number ("3.2") and a point on the 0–19 scale. The range
   line ("range 0.9 to 6.2") and the whisker are removed everywhere a score is shown: the
   results card, the session list ("Estimate" column) and the report (screen and PDF).
2. **Kept, not shown:** the range is still computed exactly as D-018 §2 says, and the state
   still compares the **range**, not the estimate, with the cut-off. The state rule in
   `app/lib/domain/score.dart` is unchanged.
3. **Disclaimer under the number:** "Estimate only: the lab value is usually within about
   ±N points of it", with N the half-width of the limits of the run's pose delegate.
4. **Wording:** states and bodies talk about the typical error instead of a range the user
   can't see. "Inconclusive: range crosses the cut-off (5)" becomes "Inconclusive: too close
   to the cut-off (5) to call". The methodology page keeps the full limits of agreement and
   says the result compares them, not the estimate, with the cut-off.

## Why
The owner judged that a range like "0.9 to 6.2" reads as noise to the user and doesn't help
them read the result. One number with a plain statement of its typical error is easier to
read.

D-018 rejected "verdict from the estimate + disclaimer" because the model never estimates
≥ 5, so a point-vs-cut-off state would say "below the cut-off" for every trial (D-018, Why).
That alternative is still rejected: the state keeps using the range, so a borderline trial
still says "Inconclusive". Only the drawing of the range goes. The uncertainty stays on the
screen as the typical-error sentence, so the weak result is still reported (CLAUDE.md rule 8).

**Rejected alternative:** state from the estimate alone. Same reason as D-018.

## What it invalidates
- D-018 §1 "with a range" and §3 state label "Inconclusive: range crosses the cut-off (5)".
- D-037 "keep a numerical score, agreement interval and its explanation together" (the
  interval is now stated as a typical error, not drawn).

## Thesis sections to update
- Ch3 UI design (results screen, report, session list).
- Ch4 (app evaluation: what is shown and why).

## SV sign-off date

## Reversal (2026-12-03)
Shipped in PR #13, then reverted by owner decision. The range is shown again exactly as
D-018 specifies. On review, the range felt uninformative because nothing on the card said
what the cut-off (5) it is compared with is. The fix kept instead: one line on the score card
explaining the cut-off (published LESS threshold, Padua et al. 2015). That line changes copy
only, not the output, the state rule or the cut-off, so it needs no decision of its own.
Removing the cut-off from the app was considered and rejected: without it the state, and so
the range, has nothing to be read against.
