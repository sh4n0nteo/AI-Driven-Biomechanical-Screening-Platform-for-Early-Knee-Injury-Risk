# D-036 A validated HDR correction (write-up only, not built)

- **ID:** D-036
- **Date:** 2026-10-27
- **Status:** PROPOSED (write-up only; owner asked for no code; SV sign-off pending)

## Problem
D-034 refuses HDR uploads (HLG / PQ transfer, Dolby Vision). Measured on a generated HLG
pattern, Chrome's `createImageBitmap` renders HLG reference white at 168 / 255 instead of
235 (mean patch error 50.9 / 255, against 29.4 for no conversion at all). Recent iPhones
record HDR by default, so refusing it costs users a settings change and costs the project
every HDR clip already recorded.

## Why pixels are not the criterion
A gain that makes the pattern's patches match SDR again is easy to fit. It does not show
that BlazePose's landmarks, and therefore the angles, events and the classifier's inputs,
come out the same as from an SDR recording. The model reads landmarks, not colours; a
correction is accepted only on landmark agreement.

## Proposal
1. **Paired real clips.** The same jumps recorded at the same time by two phones side by
   side (or one phone recording SDR and HDR alternately, which is weaker: different jumps).
   Public data only (CLAUDE.md non-negotiable 3): the owner's own recordings, with consent,
   are not public data, so this needs either an ethics route or a public paired dataset. If
   neither exists, this decision stays unbuilt and HDR stays refused.
2. **Candidate corrections, fixed before any comparison:** (a) a single gain on the
   converted sRGB so HLG reference white (75 %) maps to SDR white, derived from BT.2408, not
   fitted; (b) Chrome's conversion unchanged (the control).
3. **Criterion, pre-registered:** per landmark, the difference between HDR and SDR
   recordings of the same jump (after D-023 synchronisation), compared with the difference
   between two SDR recordings of the same jump (the noise floor). Accept a correction only
   if its landmark, knee-angle-at-IC and IC-frame differences are within that floor, with
   the limits written here before the paired clips are run.
4. **If accepted:** the correction lives in `pose_worker.js` (drawn before detection, like
   the resize), its constant in `shared/`, and the upload block is lifted for HLG only. PQ
   stays refused unless separately validated.

## What it would invalidate
D-034 section 2 (HDR refused) for whichever transfer passes.

## Thesis sections to update
Ch3 Stage A (input conversion); Ch5 limitations (HDR refused until validated).

## SV sign-off date
