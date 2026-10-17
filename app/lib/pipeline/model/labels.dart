/// Plain-language label for every model input column (D-022), for showing
/// TreeSHAP attributions. One line per column of feature_dictionary.csv, in
/// its order (labels_test checks coverage).
///
/// Observation wording only: each label says what was measured in the video,
/// never what it means for the person (CLAUDE.md non-negotiable 2). "Larger"
/// / "smaller" leg = the per-leg aggregation of D-016 / D-014 §2, not a
/// judgement. Not wired into any screen yet; when it is, the strings move to
/// l10n/strings.dart with the rest of the copy.
library;

const featureLabels = <String, String>{
  'knee_flex_ic': 'Knee bend at first contact (smaller leg)',
  'knee_flex_kfmax': 'Knee bend at deepest point (mean of legs)',
  'knee_flex_disp': 'Knee bend gained from first contact to deepest point',
  'hip_flex_ic': 'Hip bend at first contact',
  'hip_flex_kfmax': 'Hip bend at deepest knee bend',
  'hip_flex_disp': 'Hip bend gained after first contact',
  'trunk_flex_ic': 'Forward trunk lean at first contact',
  'trunk_flex_kfmax': 'Forward trunk lean at deepest knee bend',
  'trunk_flex_disp': 'Forward trunk lean gained after first contact',
  'foot_angle_ic': 'Foot angle to the floor at first contact (smaller foot)',
  'sagittal_disp_total': 'Knee, hip and trunk bend gained after first contact, combined',
  'time_to_kfmax_ms': 'Time from first contact to deepest knee bend',
  'knee_medial_offset_ic_worse': 'Knee position inside the foot at first contact (larger leg)',
  'knee_medial_offset_ic_asym': 'Left-right difference in knee position at first contact',
  'knee_medial_offset_max_worse': 'Largest inward knee position during landing (larger leg)',
  'knee_medial_offset_max_asym': 'Left-right difference in largest inward knee position',
  'knee_medial_offset_change': 'Inward knee movement after first contact (larger leg)',
  'fppa_ic_worse': 'Knee angle seen from the front at first contact (larger leg)',
  'fppa_kfmax_worse': 'Knee angle seen from the front at deepest knee bend (larger leg)',
  'fppa_change': 'Change in front-view knee angle during landing (larger leg)',
  'kasr_ic': 'Knee-to-ankle width ratio at first contact',
  'kasr_kfmax': 'Knee-to-ankle width ratio at deepest knee bend',
  'trunk_lateral_ic': 'Sideways trunk lean at first contact',
  'stance_width_ic': 'Foot spacing at first contact, in shoulder widths',
  'foot_prog_max_worse': 'Toe-out angle during landing (larger foot)',
  'foot_prog_min_worse': 'Toe-in angle during landing (larger foot)',
  'contact_offset_ms': 'Time between the two feet touching down',
  'item1': 'Checklist item 1: knee flexion at initial contact',
  'item2': 'Checklist item 2: hip flexion at initial contact',
  'item3': 'Checklist item 3: trunk flexion at initial contact',
  'item4': 'Checklist item 4: ankle plantar flexion at initial contact',
  'item5': 'Checklist item 5: medial knee position at initial contact',
  'item6': 'Checklist item 6: lateral trunk flexion at initial contact',
  'item7': 'Checklist item 7: stance width, wide',
  'item8': 'Checklist item 8: stance width, narrow',
  'item9': 'Checklist item 9: foot position, toe-out',
  'item10': 'Checklist item 10: foot position, toe-in',
  'item11': 'Checklist item 11: symmetric initial foot contact',
  'item12': 'Checklist item 12: knee flexion displacement',
  'item13': 'Checklist item 13: hip flexion displacement',
  'item14': 'Checklist item 14: trunk flexion displacement',
  'item15': 'Checklist item 15: medial knee displacement',
  'item16': 'Checklist item 16: joint displacement',
  'item17': 'Checklist item 17: overall impression',
  'checklist_total': 'Video checklist total',
  'n_measured': 'Number of checklist items the video could measure',
};
