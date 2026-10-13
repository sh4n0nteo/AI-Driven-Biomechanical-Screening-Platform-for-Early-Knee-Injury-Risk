import '../domain/screening_config.dart';

/// Every user-visible string in the app.
///
/// Kept in one file so the wording can be reviewed against the
/// "no over-claiming" rule in a single pass. Copy rules: plain English,
/// sentence case, no exclamation marks, describe what was observed and its
/// association with ACL loading, never cause or outcome.
abstract final class S {
  // ---------------------------------------------------------------------------
  // Product
  // ---------------------------------------------------------------------------
  static const productName = 'Landing Screen';
  static const productTagline = 'Drop-vertical-jump screening against the LESS checklist';
  static const researchPrototype = 'Research prototype';
  static const versionLabel = 'Version';
  static const modelBuildLabel = 'Model build';
  static const rulesVersionLabel = 'Rules version';

  // ---------------------------------------------------------------------------
  // Trust signals
  // ---------------------------------------------------------------------------
  static const demoData = 'Demo data';
  static const demoDataTooltip =
      'Results come from a synthetic mock pipeline, not from a trained model. '
      'Use for interface review only.';
  static const onDevice = 'On-device';
  static const onDeviceTooltip = 'Video is processed in this browser tab. Nothing is uploaded.';
  static const privacyStatement = 'Processed on this device. Nothing is uploaded or saved.';
  static const sessionNotSaved = 'Nothing is saved. Closing this tab clears the session.';
  static const runningOnDevice = 'Running on this device';

  /// FR12. Shown on every result screen.
  static const disclaimerTitle = 'Screening aid, not a clinical assessment';
  static const disclaimerBody =
      'This tool flags landing patterns that agree with the Landing Error Scoring '
      'System (LESS). It does not assess injury, forecast future injury or replace '
      'assessment by a qualified clinician.';

  // ---------------------------------------------------------------------------
  // Risk states (always shown as colour + icon + text)
  // ---------------------------------------------------------------------------
  static const verdictElevated = 'Elevated-risk landing pattern';
  static const verdictTypical = 'No elevated-risk pattern flagged';
  static const verdictInsufficient = 'Unable to assess';
  static const toneElevatedShort = 'Elevated';
  static const toneTypicalShort = 'Not flagged';
  static const toneInsufficientShort = 'Insufficient quality';
  static const verdictElevatedBody =
      'This landing shows movement patterns associated with higher ACL loading.';
  static const verdictTypicalBody = 'This landing did not show the movement patterns this screen looks for.';
  static const verdictInsufficientBody =
      'The video quality was not high enough to assess this landing reliably.';

  // Confidence band. Always prefixed with "Confidence" so it is never read as
  // a risk level.
  static const confidence = 'Confidence';
  static const confidenceLow = 'Low';
  static const confidenceModerate = 'Moderate';
  static const confidenceHigh = 'High';
  static String confidenceLabel(String band) => '$confidence: $band';
  static String calibratedScoreTooltip(String score) =>
      'Calibrated score $score on a 0 to 1 scale. The band reflects distance from '
      'the decision threshold, landmark quality and capture setup.';

  // ---------------------------------------------------------------------------
  // LESS
  // ---------------------------------------------------------------------------
  static String lessScoreLine(int score) => 'LESS score: $score (flagged at $lessThreshold or more)';
  static const lessCutoffCitation = 'Cut-off: LESS ≥ $lessThreshold (Padua et al., 2015).';
  static const lessGroupInitialContact = 'Initial contact';
  static const lessGroupPeakFlexion = 'Peak flexion';
  static const lessGroupOverall = 'Overall';
  static const lessFlagged = 'Flagged';
  static const lessNotFlagged = 'Not flagged';
  static const lessNotMeasurable = 'Not measurable in this view';
  static const lessEstimated = 'Estimated';
  static const lessEstimatedTooltip =
      'Estimated from the frontal view only. A side view is needed to measure this directly.';
  static String lessPoints(int points) => points == 1 ? '1 pt' : '$points pts';
  static String lessJumpToFrame(int frame) => 'Show in player, frame $frame';

  /// LESS item names, in published order (1..17).
  static const lessItems = <String>[
    'Knee flexion at initial contact',
    'Hip flexion at initial contact',
    'Trunk flexion at initial contact',
    'Ankle plantar flexion at initial contact',
    'Knee valgus at initial contact',
    'Lateral trunk flexion at initial contact',
    'Stance width: wide',
    'Stance width: narrow',
    'Foot position: toe-in',
    'Foot position: toe-out',
    'Symmetric initial foot contact',
    'Knee flexion displacement',
    'Hip flexion at peak knee flexion',
    'Trunk flexion at peak knee flexion',
    'Knee valgus displacement',
    'Joint displacement',
    'Overall impression',
  ];

  // ---------------------------------------------------------------------------
  // Attributions ("What drove this result")
  // ---------------------------------------------------------------------------
  static const driversTitle = 'What drove this result';
  static const towardElevated = 'Toward elevated';
  static const towardTypical = 'Toward not flagged';
  static const showAll = 'Show all';
  static const showFewer = 'Show fewer';

  // ---------------------------------------------------------------------------
  // Pipeline stages
  // ---------------------------------------------------------------------------
  static const stageValidate = 'Validate video';
  static const stagePose = 'Detect pose';
  static const stageEvents = 'Find landing events';
  static const stageKinematics = 'Measure kinematics';
  static const stageScore = 'Score';
  static const stageExplain = 'Explain';
  static const stagePending = 'Waiting';
  static const stageFailed = 'Stopped';
  static String stageMs(int ms) => '$ms ms';
  static String stagePercent(int pct) => '$pct%';

  // ---------------------------------------------------------------------------
  // Capture configuration
  // ---------------------------------------------------------------------------
  static const captureTwoView = 'Two-view';
  static const captureTwoViewLong = 'Two-view (frontal + side)';
  static const captureSingleView = 'Single-view frontal';
  static const singleViewNote = 'Single view: sagittal items are estimated, so confidence is reduced.';

  // ---------------------------------------------------------------------------
  // Generic
  // ---------------------------------------------------------------------------
  static const startScreening = 'Start a screening';
  static const tryAgain = 'Try again';
  static const useDemoTrial = 'Use a demo trial';
  static const cancel = 'Cancel';
  static const viewReport = 'View report';
  static const continueLabel = 'Continue';
  static const learnMore = 'Learn more';
  static const illustrative = 'Illustrative';
  static const illustrativeRange = 'Typical range (illustrative)';
  static const themeLight = 'Light';
  static const themeDark = 'Dark';
  static const themeSideBySide = 'Side by side';

  static const emptySessionTitle = 'No screenings yet';
  static const emptySessionBody =
      'Trials you run in this tab appear here. They are cleared when the tab closes.';

  // ---------------------------------------------------------------------------
  // Units (number and unit are rendered separately; see MeasureText)
  // ---------------------------------------------------------------------------
  static const unitDegrees = '\u00B0';
  static const unitCm = 'cm';
  static const unitFrames = 'frames';
  static const unitSeconds = 's';
  static const unitMs = 'ms';
  static const unitFps = 'fps';
  static const unitShoulderWidth = '\u00D7 shoulder';

  // ---------------------------------------------------------------------------
  // Accessibility labels
  // ---------------------------------------------------------------------------
  static String lessItemSemantics(int number, String name, String state) => 'Item $number, $name: $state';
  static const stepWaiting = 'waiting';
  static const stepInProgress = 'in progress';
  static const stepComplete = 'complete';
  static const stepStopped = 'stopped';

  // ---------------------------------------------------------------------------
  // Design system gallery (/design-system)
  // ---------------------------------------------------------------------------
  static const galleryTitle = 'Design system';
  static const gallerySubtitle =
      'Tokens and components in every state. Light and dark come from the same tokens.';
  static const gallerySectionColour = 'Colour';
  static const gallerySectionNeutrals = 'Neutrals';
  static const gallerySectionBrand = 'Brand';
  static const gallerySectionSemantic = 'Semantic';
  static const gallerySectionType = 'Typography';
  static const gallerySectionSpacing = 'Spacing and radius';
  static const gallerySectionIcons = 'Icons';
  static const gallerySectionButtons = 'Buttons';
  static const gallerySectionChips = 'Chips and badges';
  static const gallerySectionVerdict = 'Verdict badges';
  static const gallerySectionStats = 'Stats';
  static const gallerySectionCards = 'Cards';
  static const gallerySectionAttribution = 'Attribution rows';
  static const gallerySectionLess = 'LESS item rows';
  static const gallerySectionStepper = 'Stepper';
  static const gallerySectionEmpty = 'Empty state';
  static const gallerySectionFeedback = 'Callouts, banners and loading';
  static const gallerySectionControls = 'Controls';
  static const galleryStateDefault = 'Default';
  static const galleryStateDisabled = 'Disabled';
  static const galleryStateLoading = 'Loading';
  static const galleryPrimary = 'Primary';
  static const gallerySecondary = 'Secondary';
  static const galleryGhost = 'Ghost';
  static const gallerySmall = 'Small';
  static const galleryTypeSample = 'Peak knee flexion 61.8\u00B0';
  static const galleryCardTitle = 'Quality and provenance';
  static const galleryCardBody =
      'Cards use a 1px border instead of a shadow. Shadows are reserved for overlays.';
  static const galleryKeyboard = 'Keyboard';
  static const galleryAccent = 'Accent';
  static const accentMonochrome = 'Monochrome';
  static const accentSteel = 'Steel';
  static const accentOrange = 'Orange';
  static const accentMonochromeNote =
      'Actions are ink on light and near-white on dark. Colour appears only where it carries meaning.';
  static const accentSteelNote =
      'A muted blue-grey for actions and focus. The orange and teal risk pair is unchanged.';
  static const accentOrangeNote =
      'Orange becomes the action colour, so risk moves to magenta (elevated) and blue (not flagged). '
      'That pair is harder to tell apart for some colour-vision deficiencies.';
  static const galleryHover = 'Hover';
  static const galleryFocus = 'Focus';
  static const galleryIcon = 'Icon';
  static const gallerySelected = 'Selected';
  static const gallerySelectable = 'Selectable';
  static const galleryInteractive = 'Interactive';
  static const galleryNarrow = 'Narrow (under 520 px)';
  static const galleryOverlayShadow = 'Overlay shadow';
  static const galleryRadiusControl = 'Control 2';
  static const galleryRadiusCard = 'Card 4';
  static const galleryTabular = 'Tabular';
  static const gallerySwatchSample = 'Aa 24.3\u00B0';
  static const galleryStatCaption = 'Left, at frame 61';
  static const galleryStepFailedDetail = 'Foot landmarks below the confidence gate, frames 58 to 84';
  static const galleryTrialLabelHint = 'Trial label (optional)';
  static const galleryKeysPlayer = ['\u2190', '\u2192', 'I', 'K', 'Space'];
  static const galleryKeysRuntime = ['Ctrl', '.'];
  static const gallerySystemError = 'System error (app faults only, never risk)';
  static const gallerySystemErrorBody = 'The video could not be decoded in this browser.';
  static const galleryInfoBody = 'Reference bands are illustrative until literature values are wired in.';

  // Sample content used by the gallery (mirrors fixture wording).
  static const sampleDriverValgus = 'Knees moved inward at initial contact';
  static const sampleDriverFlexion = 'Knees were fairly straight at initial contact';
  static const sampleDriverStance = 'Feet landed closer together than shoulder width';
  static const sampleDriverTrunk = 'Trunk stayed upright through the landing';
  static const sampleStatKneeFlexion = 'Knee flexion at IC';
  static const sampleStatFppa = 'FPPA at IC';
  static const sampleStatStance = 'Stance width';
  static const sampleStatFrames = 'Frames analysed';
}
