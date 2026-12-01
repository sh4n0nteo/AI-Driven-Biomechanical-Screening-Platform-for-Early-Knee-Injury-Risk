# D-037 · Evaluate item calibration and add an independent checklist review cue

Date 2026-11-27. Status PROPOSED.

The existing browser CPU evaluation is already known. Its two-view tree estimates average landing scores well relative to a training-mean baseline, but none of its point estimates reached the existing five-point threshold. The fold-fitted, bias-corrected checklist did reach that threshold on some higher-scoring trials. This is an exploratory follow-up on the same cohort.

Use the fixed 20 participant-grouped three-fold splits, clinical rule configuration and aligned CPU inclusion decisions already in the repository. Compare one additional model using the complete paired item records. Estimate each reference item's expected points given its video item, weight each training participant equally and shrink each observed category by one participant-equivalent toward the training marginal. Missing or previously unseen video observations receive the training marginal. Sum the 17 expected scores. Fit all quantities inside each training fold. Assess both camera configurations. Keep the existing five-point cutoff and report MAE together with false and missed reviews at that cutoff.

Keep a numerical score, agreement interval and its explanation together. Consider a separate frame-review action when the complete two-view CPU checklist crosses the established cutoff after its training-derived offset. Show the evidence in the results and exported report. Review is a prompt to inspect the recording. There are no prospective injury outcomes or independent participants for external validation in this archive.

Record results, denominators, the calibration used for new recordings and the release decision alongside the reproducible evaluation.
