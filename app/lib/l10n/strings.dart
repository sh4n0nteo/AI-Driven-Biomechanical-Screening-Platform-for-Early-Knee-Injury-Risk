import '../domain/capture.dart';
import '../domain/features.dart';
import '../domain/less.dart';
import '../domain/quality.dart';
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
  // Shell
  // ---------------------------------------------------------------------------
  static const navHome = 'Home';
  static const navNewScreening = 'New screening';
  static const navSession = 'Session';
  static const navMethodology = 'Methodology';
  static const navMenu = 'Menu';
  static const toggleTheme = 'Switch light or dark theme';
  static String trialContext(String id) => 'Trial $id';
  static String demoTrialName(String id) => 'Demo trial $id';
  static const uploadedTrial = 'Uploaded clip';
  static const comingNextBuild = 'Arrives in the next build';
  static const comingNextBuildBody = 'This screen is part of the next build phase.';

  // ---------------------------------------------------------------------------
  // Home
  // ---------------------------------------------------------------------------
  static const homeTitle = 'Landing screen';
  static const homeSubtitle =
      'Film a drop vertical jump, and the landing is checked against the LESS checklist in this browser.';
  static const homeSessionTitle = 'This session';
  static const homeColTrial = 'Trial';
  static const homeColTime = 'Time';
  static const homeColCapture = 'Capture';
  static const homeColResult = 'Result';
  static const homeColLess = 'LESS';
  static const homeColConfidence = 'Confidence';
  static const notAvailable = '—';
  static const footerVersion = 'Version';
  static const footerModel = 'Model build';

  // ---------------------------------------------------------------------------
  // New screening
  // ---------------------------------------------------------------------------
  static const newTitle = 'New screening';
  static const newSubtitle = 'Choose how the jump was filmed, add the clip, then run the screening.';
  static const newStepCapture = 'Capture setup';
  static const newStepVideo = 'Video';
  static const newStepChecklist = 'Before you film';
  static const newStepDemo = 'Demo trials';
  static const twoViewTradeoff = 'Every LESS item is measured. Needs two cameras filmed at the same time.';
  static const singleViewTradeoff =
      'One camera. Side-view items are estimated or skipped, so confidence is lower.';
  static const diagramCameraFront = 'Front';
  static const diagramCameraSide = 'Side';
  static const diagramBox = 'Box';
  static const diagramLanding = 'Landing';
  static const tabUpload = 'Upload';
  static const tabWebcam = 'Record with webcam';
  static const slotFrontal = 'Front camera';
  static const slotSagittal = 'Side camera';
  static const dropHint = 'Drop a video here or choose a file';
  static const dropFormats = 'MP4, MOV or WebM · 1.5 to 12 s · 60 fps recommended';
  static const chooseFile = 'Choose file';
  static const replaceFile = 'Replace';
  static const removeFile = 'Remove';
  static const readingMetadata = 'Reading video details';
  static String clipSummary(String duration, String size) => '$duration · $size';
  static String megabytes(String mb) => '$mb MB';
  static String secondsShort(String s) => '$s s';
  static const webcamStubTitle = 'Webcam recording';
  static const webcamStubBody =
      'Recording in the browser arrives in a later build. Upload a clip or use a demo trial for now.';
  static const preflightFullBody = 'Whole body in frame, from head to feet, for the whole jump';
  static const preflightCameraHeight = 'Camera at hip height, on a tripod, not moving';
  static const preflightFrameRate = '60 frames per second recommended (30 minimum)';
  static const preflightClothing = 'Fitted clothing that contrasts with the background';
  static const demoTrialsBody = 'Built-in synthetic trials for demonstration. No file is needed.';
  static const demoTrialA = 'A · Elevated pattern';
  static const demoTrialB = 'B · Single view';
  static const demoTrialC = 'C · Low confidence';
  static const demoTrialD = 'D · No landing';
  static const runScreening = 'Run screening';
  static const uploadDemoNote =
      'Demo mode: uploaded clips are checked, then a synthetic movement is analysed in their place.';

  static String validationMessage(ValidationCode code) => switch (code) {
    ValidationCode.unsupportedFormat => 'This file type is not supported. Use MP4, MOV or WebM.',
    ValidationCode.tooShort => 'The clip is shorter than $minClipSeconds s. Include the whole jump.',
    ValidationCode.tooLong => 'The clip is longer than ${maxClipSeconds.toInt()} s. Trim it to the jump.',
    ValidationCode.resolutionTooLow => 'The video is below ${minShortSidePx}p. Film at 720p or higher.',
    ValidationCode.frameRateTooLow => 'The frame rate is below ${minFps.toInt()} fps. Contact can be missed.',
    ValidationCode.frameRateBelowRecommended =>
      'Below ${recommendedFps.toInt()} fps. Results may be less precise.',
    ValidationCode.missingSideView => 'Two-view capture needs a side camera clip as well.',
  };

  // ---------------------------------------------------------------------------
  // Processing
  // ---------------------------------------------------------------------------
  static const processingTitle = 'Screening in progress';
  static const processingSubtitle =
      'Every step runs in this browser tab. The video never leaves this device.';
  static const processingPreview = 'Pose preview';
  static const processingPreviewNote = 'Synthetic skeleton (demo data)';
  static const cancelScreening = 'Cancel screening';
  static const noRunTitle = 'No screening is running';
  static const noRunBody = 'Start a screening from the New screening page.';
  static const stageFailedQuality = 'Landmarks fell below the confidence gate';
  static const stageFailedLanding = 'No landing was found in the clip';
  static const runFailedTitle = 'The screening could not run';
  static const runFailedValidation = 'The video did not pass the checks:';
  static const runFailedSystem = 'Something went wrong in this browser. Try again, or use a demo trial.';

  // ---------------------------------------------------------------------------
  // Results
  // ---------------------------------------------------------------------------
  static const resultsVerdict = 'Result';
  static const howToReadTitle = 'How to read this result';
  static const howToReadBody =
      'This result says whether this landing shows movement patterns that agree with an elevated LESS '
      'score. It is not a forecast that the athlete will be injured, and a landing without a flag does '
      'not mean the athlete is safe. Use it alongside clinical judgement and other assessments, and '
      're-screen if the clip quality was limited.';
  static String lessMeasurableLine(int measured) =>
      '$measured of $lessItemCount items measurable in this view';
  static const resultsPlayer = 'Landing';
  static const playerFront = 'Front';
  static const playerSide = 'Side';
  static const playerSyntheticNote = 'Synthetic skeleton on a neutral backdrop (demo data)';
  static const play = 'Play';
  static const pause = 'Pause';
  static const stepBack = 'Previous frame';
  static const stepForward = 'Next frame';
  static const jumpToIc = 'Go to initial contact';
  static const jumpToKfmax = 'Go to peak knee flexion';
  static const markerIc = 'IC';
  static const markerKfmax = 'KFmax';
  static const markerIcLong = 'Initial contact';
  static const markerKfmaxLong = 'Peak knee flexion';
  static String frameCounter(int frame, int total, int ms) => 'Frame $frame / $total · $ms ms';
  static const playerKeysHint = 'Keyboard';
  static const readoutKnee = 'Knee flexion';
  static const readoutFppa = 'FPPA';
  static const left = 'Left';
  static const right = 'Right';
  static const leftShort = 'L';
  static const rightShort = 'R';
  static const lessChecklist = 'LESS checklist';
  static String attributionFootnote(String base, String output) =>
      'Contributions in model output units (log-odds). Base value $base + contributions = $output.';
  static const gateLabel = 'Gate';
  static const belowGate = 'Below gate';
  static String framesOf(int a, int b) => '$a / $b';
  static const curvesTitle = 'Kinematic curves';
  static const curvesSubtitle = 'Landing phase, from just before initial contact to after peak knee flexion.';
  static const curveKnee = 'Knee flexion';
  static const curveFppa = 'Frontal-plane projection angle';
  static const landingPhase = 'Landing phase';
  static String curveSummary(String name, String left, String right, String ic, String peak) =>
      '$name over the landing phase. Left peaks at $left, right at $right. '
      'Initial contact at $ic, peak knee flexion at $peak of the phase.';
  static const qualityTitle = 'Quality and provenance';
  static const landmarkConfidence = 'Landmark confidence';
  static const framesAnalysed = 'Frames analysed';
  static const frameRate = 'Frame rate';
  static const captureLabel = 'Capture';
  static const processingTime = 'Processing time';
  static String processedOnDevice(String seconds) => 'Processed on this device in $seconds s';
  static const modelLabel = 'Model';
  static const rulesLabel = 'LESS rules';
  static const backendLabel = 'Compute';
  static const trialNotFoundTitle = 'This trial is no longer available';
  static const trialNotFoundBody =
      'Results live only in this tab. Reloading or closing the tab clears them. Run the screening again to see it.';
  static const backHome = 'Back to home';
  static const unableBody = 'The quality checks did not pass, so no result was produced for this landing.';

  static String jointGroup(JointGroup g) => switch (g) {
    JointGroup.head => 'Head',
    JointGroup.shoulders => 'Shoulders',
    JointGroup.hips => 'Hips',
    JointGroup.knees => 'Knees',
    JointGroup.ankles => 'Ankles',
    JointGroup.feet => 'Feet',
  };

  static String captureName(CaptureConfig c) =>
      c == CaptureConfig.twoView ? captureTwoView : captureSingleView;

  static String lessGroup(LessGroup g) => switch (g) {
    LessGroup.initialContact => lessGroupInitialContact,
    LessGroup.peakFlexion => lessGroupPeakFlexion,
    LessGroup.overall => lessGroupOverall,
  };

  /// Plain-language description of what was observed for a feature.
  /// Describes the observation and its direction only, never a cause.
  static String driverSentence(FeatureId id, {required bool towardElevated}) {
    String side(String leftText, String rightText) => id.name.endsWith('Left') ? leftText : rightText;
    return switch (id) {
      FeatureId.fppaIcLeft || FeatureId.fppaIcRight =>
        towardElevated
            ? side('Left knee moved inward at initial contact', 'Right knee moved inward at initial contact')
            : side(
                'Left knee stayed over the foot at initial contact',
                'Right knee stayed over the foot at initial contact',
              ),
      FeatureId.kneeFlexionIcLeft || FeatureId.kneeFlexionIcRight =>
        towardElevated
            ? side(
                'Left knee was fairly straight at initial contact',
                'Right knee was fairly straight at initial contact',
              )
            : side(
                'Left knee was well bent at initial contact',
                'Right knee was well bent at initial contact',
              ),
      FeatureId.stanceWidthIc =>
        towardElevated
            ? 'Feet landed closer together than shoulder width'
            : 'Feet landed about shoulder width apart',
      FeatureId.trunkFlexionIc =>
        towardElevated
            ? 'Trunk was fairly upright at initial contact'
            : 'Trunk leaned forward at initial contact',
      FeatureId.kneeFlexionDisplacement =>
        towardElevated ? 'Knees bent less through the landing' : 'Knees bent deeply through the landing',
      FeatureId.valgusDisplacement =>
        towardElevated
            ? 'Knees moved further inward during the landing'
            : 'Knees held their alignment during the landing',
      FeatureId.contactOffset =>
        towardElevated ? 'Feet touched down at different times' : 'Feet touched down together',
      _ => id.name,
    };
  }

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
