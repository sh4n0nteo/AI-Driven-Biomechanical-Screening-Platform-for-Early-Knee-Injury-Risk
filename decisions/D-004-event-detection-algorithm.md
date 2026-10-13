# D-004 Initial-contact detection algorithm

- **ID:** D-004
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
CP1 specifies the ankle vertical-velocity zero-crossing held for k frames. The app's
Dart detector (`app/lib/domain/landing_events.dart`) uses a ground-position
tolerance (`groundToleranceFraction`), tuned on synthetic data. Decide by evidence:
in P3, run both against force-plate initial contact on OpenCap; the one with more
trials within ±2 frames becomes the spec, and the other implementation is changed
to match. Until then neither is "correct".

## Why
The spec and the implementation already disagree, and the app's value was tuned only
on synthetic data. Force-plate contact on OpenCap is an independent reference that
can settle it.

## What it invalidates
Ch3 §3.4.2 (if the position method wins).

## Thesis sections to update
Ch3 §3.4.2.

## SV sign-off date
