import '../domain/capture.dart';
import '../domain/features.dart';
import '../domain/less.dart';
import '../domain/less_rules.dart';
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
  static String get lessCutoffCitation =>
      'Cut-off: LESS ≥ $lessThreshold (${citation(lessThresholdCitation)}).';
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
    'Medial knee position at initial contact',
    'Lateral trunk flexion at initial contact',
    'Stance width: wide',
    'Stance width: narrow',
    'Foot position: toe-out',
    'Foot position: toe-in',
    'Symmetric initial foot contact',
    'Knee flexion displacement',
    'Hip flexion displacement',
    'Trunk flexion displacement',
    'Medial knee displacement',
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
  static const checklistDisagrees =
      'The model and the LESS checklist disagree on this landing. Review the video at the marked frames.';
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

  // ---------------------------------------------------------------------------
  // Home
  // ---------------------------------------------------------------------------
  static const homeTitle = 'Landing screen';
  static const homeSubtitle =
      'Film a drop vertical jump, and the landing is checked against the LESS checklist in this browser.';
  static const homeSessionTitle = 'This session';
  static String viewAllTrials(int n) => 'View all $n trials';

  // Report
  static const reportTitle = 'Screening report';
  static const reportOpen = 'Report';
  static const reportBack = 'Back to result';
  static const reportPrint = 'Print';
  static const reportDownload = 'Download PDF';
  static const reportPreparing = 'Preparing the PDF';
  static const reportPreviewNote =
      'A4 preview. The PDF is built in this browser and is not uploaded or saved anywhere.';
  static const reportPrintBlocked =
      'This browser would not print the PDF from the page. Download it and print it from your PDF viewer.';
  static String reportGenerated(String when) =>
      'Generated on this device, $when. Not saved anywhere: this file is the only copy.';
  static String reportPage(int n, int of) => 'Page $n of $of';
  static const reportDemoStamp = 'DEMO DATA · synthetic landmarks and a demo model';
  static const reportResult = 'Result';
  static const reportChecklist = 'LESS checklist';
  static const reportQuality = 'Quality and provenance';
  static const reportColItem = 'Item';
  static const reportColResult = 'Result';
  static const reportColPoints = 'Points';
  static const reportColStatus = 'Rule status';
  static const reportChecklistNote =
      'Rule status: Published = the published LESS criterion. Provisional = uses an operational value. '
      'Operationalised = built from the published definition. The Methodology page lists every rule.';
  static const reportFileStem = 'landing-screen';
  static const reportLowestGroup = 'mean over the clip, lowest joint group';

  // Runtime details drawer
  static const runtimeTitle = 'Runtime details';
  static const runtimeShortcut = 'Ctrl or ⌘ + .';
  static String runtimeTooltip(String shortcut) => '$runtimeTitle ($shortcut)';
  static const runtimeSubtitle = 'How this build is running in this browser.';
  static const runtimePipeline = 'Pipeline';
  static const runtimeLastRun = 'Last run';
  static const runtimeBrowser = 'This browser';
  static const runtimeNoRun = 'No screening has run in this tab yet.';
  static const runtimeData = 'Data';
  static const runtimeDataDemo = 'Demo: synthetic landmarks';
  static const runtimeDataReal = 'Video from this device';
  static const runtimeTotal = 'Total';
  static const runtimeSimulated = 'simulated';
  static const runtimeThroughput = 'Pose throughput';
  static String runtimeFramesPerSecond(String v) => '$v frames/s';
  static const runtimeOtherOrigins = 'Requests to other origins';
  static const runtimeSameOrigin = 'Requests to this origin';
  static const runtimeSinceLoad = 'Since this tab loaded, from the browser\'s own request log.';
  static const runtimeHeap = 'JavaScript heap in use';
  static const runtimeHeapNote = 'With the mock pipeline; the real pose model will add its weights.';
  static const runtimeModelMemory = 'Model weights in memory';
  static const runtimeModelNone = 'None (mock pipeline)';
  static const runtimeThreads = 'CPU threads';
  static const runtimeNotReported = 'Not reported by this browser';
  static const runtimeUnavailable = 'Browser details are only available in the web build.';
  static const runtimeRefresh = 'Refresh';
  static const close = 'Close';

  // Session page
  static const sessionTitle = 'This session';
  static const sessionSubtitle =
      'Every trial screened in this tab, newest first. They live only in this tab\'s memory.';
  static const sessionDisagrees = 'Disagrees';
  static const sessionStatTrials = 'Trials';
  static const sessionStatFlagged = 'Elevated-risk pattern';
  static const sessionStatNotFlagged = 'Not flagged';
  static const sessionStatUnable = 'Unable to assess';
  static const sessionStatDisagree = 'Model and checklist disagree';
  static const clearSession = 'Clear session';
  static const clearSessionTitle = 'Clear this session?';
  static String clearSessionBody(int n) =>
      'All $n ${n == 1 ? 'trial' : 'trials'} in this tab will be removed. Nothing was saved, so they cannot be '
      'recovered.';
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
  static const webcamIdleTitle = 'Record the front view with this camera';
  static const webcamIdleBody =
      'Place the device about 3 m in front of the box, at hip height, so the whole body stays in frame from '
      'the box to the rebound.';
  static const webcamTurnOn = 'Turn on camera';
  static const webcamTurnOff = 'Turn off camera';
  static const webcamRequesting = 'Waiting for camera permission';
  static const webcamRecord = 'Record (3 s countdown)';
  static const webcamStop = 'Stop';
  static const webcamCancelCountdown = 'Cancel';
  static String webcamRecording(String seconds) => 'Recording · $seconds s';
  static String webcamMaxNote(int max) => 'Stops automatically at $max s.';
  static const webcamUseClip = 'Use this clip';
  static const webcamRecordAgain = 'Record again';
  static String webcamClipReady(String seconds, String detail) => 'Clip ready · $seconds s$detail';
  static const webcamDeniedTitle = 'Camera access was blocked';
  static const webcamDeniedBody =
      "Allow camera access for this page in the browser's site settings, then try again. Or upload a clip "
      'instead.';
  static const webcamUnavailableTitle = 'No camera available';
  static const webcamUnavailableBody =
      'This browser or device has no camera this page can use. Cameras need a secure page (https or '
      'localhost). Upload a clip instead.';
  static const webcamUploadInstead = 'Upload instead';
  static const webcamPrivacy =
      'The camera feed stays in this tab. The recording is kept in memory only and cleared when the tab closes.';
  static const webcamTwoViewNote =
      'One camera records one view. The recording fills the front view; upload the side view, or switch to '
      'single-view frontal.';
  static const webcamFraming = 'Whole body in frame, box included';
  static const webcamRecDot = 'REC';
  static const preflightFullBody = 'Whole body in frame, from head to feet, for the whole jump';
  static const preflightCameraHeight = 'Camera at hip height, on a tripod, not moving';
  static const preflightFrameRate = '60 frames per second recommended (30 minimum)';
  static const preflightClothing = 'Fitted clothing that contrasts with the background';
  static const demoTrialsBody = 'Built-in synthetic trials for demonstration. No file is needed.';
  static const demoTrialA = 'A · Elevated pattern';
  static const demoTrialB = 'B · Single view';
  static const demoTrialC = 'C · Low confidence';
  static const demoTrialD = 'D · Model and checklist disagree';
  static const demoTrialE = 'E · No landing';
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

  // ---------------------------------------------------------------------------
  // Failure screens (unable to assess)
  // ---------------------------------------------------------------------------
  static const failQualityTitle = 'Body landmarks were too uncertain to score this landing';
  static const failQualityBody =
      'Some joints could not be tracked reliably during the landing, so no result was produced. This is a '
      'video problem, not a finding about the athlete.';
  static const failLandingTitle = 'No landing was found in this clip';
  static const failLandingBody =
      'The screen looks for a drop from a raised box onto the floor. The feet never dropped from a raised '
      'surface, so initial contact and peak knee flexion could not be found.';
  static const failWhatFailed = 'What failed';
  static const failWhatChecked = 'What was checked';
  static const failHowToRecord = 'How to re-record';
  static String failSpanTitle(String group, String view) => '$group, $view camera';
  static String failSpanFrames(int start, int end, String fromS, String toS) =>
      'Frames $start to $end ($fromS to $toS s)';
  static String failSpanConfidence(int lowestPct, int gatePct) =>
      'Lowest confidence $lowestPct% (gate $gatePct%)';
  static String failShowSpan(int frame) => 'Show frame $frame';
  static String cameraName(CameraView v) => v == CameraView.frontal ? 'front' : 'side';
  static const failLandingChecks = <String>[
    'Both feet start on a surface above the landing floor.',
    'The feet drop onto the floor and stay there for the landing.',
    'Peak knee flexion follows within 0.4 s of contact.',
  ];
  static const failQualityTips = <String>[
    'Keep the whole body in frame, feet included, from the box to the rebound.',
    'Film in even light and avoid a bright window or lamp behind the athlete.',
    'Make the feet and ankles easy to see: contrasting shoes and floor, no long trousers over the ankles.',
  ];
  static const failLandingTips = <String>[
    'Start recording with the athlete standing on the box, and keep the box in frame.',
    'Record one drop vertical jump per clip: step off the box, land, jump straight up.',
    'Keep the camera still and level, at about hip height.',
  ];
  static const timelineLowConfidence = 'Low confidence';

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
  static const unitHipWidth = '\u00D7 hip width';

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

  // ---------------------------------------------------------------------------
  // Methodology
  // ---------------------------------------------------------------------------
  static const methodologyTitle = 'Methodology';
  static const methodologySubtitle =
      'How a landing is screened, which rules the checklist uses, where each threshold comes from, '
      'and what the screen cannot do.';

  static const methodScopeTitle = 'What this screen does';
  static const methodDoesLabel = 'Does';
  static const methodDoesNotLabel = 'Does not';
  static const methodDoes = <String>[
    'Tracks body landmarks in a drop vertical jump video, on this device.',
    'Measures joint angles at initial contact and at peak knee flexion.',
    'Flags landings whose pattern agrees with an elevated Landing Error Scoring System (LESS) score.',
    'Shows which measurements moved the result, and the LESS checklist behind it.',
  ];
  static const methodDoesNot = <String>[
    'Assess injury, forecast future injury or replace a qualified clinician.',
    'Measure 3D joint angles. Angles are 2D projections in the camera image.',
    'Upload, store or share any video or result.',
  ];

  static const methodPipelineTitle = 'Pipeline';
  static const methodPipelineSteps = <(String, String)>[
    ('Validate video', 'Format, length, resolution and frame rate.'),
    ('Detect pose', '33 body landmarks per frame, with a confidence gate.'),
    ('Find landing events', 'Initial contact and peak knee flexion.'),
    ('Measure kinematics', 'Knee, hip and trunk angles, stance width, contact timing.'),
    ('Score', 'The classifier flags or does not flag the landing.'),
    ('Explain', 'Feature attributions and the rule-based LESS checklist.'),
  ];

  static const methodDecisionTitle = 'How the decision is made';
  static const methodClassifierLabel = 'Classifier';
  static const methodClassifierCutoff =
      "The classifier's cut-off is selected on validation data to maximise recall at a minimum precision.";
  static String methodDemoCutoff(String value) =>
      'Demo build: the mock model has no validation set and uses a placeholder cut-off of $value.';
  static const methodChecklistLabel = 'LESS checklist';
  static const methodBaseline =
      'The checklist applies the 17 LESS rules to the video kinematics. It is the rule-based baseline '
      'the model is compared against.';
  static const methodReferenceLabels =
      'Reference labels come from the same rules applied to marker-based motion capture (OpenCap), '
      'not from expert raters.';
  static const methodSensitivityLabel = 'Sensitivity analysis';
  static String methodSensitivity(List<int> cutoffs) =>
      'Agreement is also reported at LESS ≥ ${cutoffs.join(' and ≥ ')}. These alternatives never decide '
      'a verdict.';
  static const methodDisagreementLabel = 'When they disagree';
  static const methodDisagreement =
      'If the classifier and the checklist point different ways, the result says so and confidence is '
      'capped at Moderate. The two are not blended into one number.';

  static const methodRulesTitle = 'LESS checklist rules';
  static const methodRulesIntro =
      'Every threshold lives in one rules file that this app and the analysis pipeline both read. Each item '
      'is tagged with where its rule comes from.';
  static const methodColItem = 'Item';
  static const methodColRule = 'Automated rule';
  static const methodColSource = 'Source';
  static const tagPublished = 'Published';
  static const tagProvisional = 'Provisional';
  static const tagOperationalised = 'Operationalised';
  static String tagLabel(LessItemSource s) => switch (s) {
    LessItemSource.published => tagPublished,
    LessItemSource.provisional => tagProvisional,
    LessItemSource.operationalised => tagOperationalised,
  };
  static String tagNote(LessItemSource s) => switch (s) {
    LessItemSource.published =>
      'The rule is the published criterion: a number or a definition stated in the cited LESS publication.',
    LessItemSource.provisional =>
      'The rule needs a value LESS does not publish (a threshold, tolerance, margin or bands). An '
          'operational choice, to be recalibrated on expert item-level scores if they become available.',
    LessItemSource.operationalised =>
      'Built from the published definition using the other items. The overlap with those items is part of '
          'LESS itself, not an artefact of this implementation.',
  };

  /// Which part of an item's rule is published and which is chosen here.
  static String basisNote(LessRuleBasis b) => switch (b) {
    LessRuleBasis.numeric => citation(LessCitation.padua2009),
    LessRuleBasis.definition => '${citation(LessCitation.padua2009)} (definition)',
    LessRuleBasis.definitionTolerance => 'Published definition, provisional tolerance',
    LessRuleBasis.definitionMargin => 'Published definition, provisional margin',
    LessRuleBasis.operational => 'Provisional threshold',
    LessRuleBasis.tolerance => 'Provisional tolerance',
    LessRuleBasis.bands => 'Provisional bands (no published numbers)',
    LessRuleBasis.rule => 'Built from the published definition',
  };

  static String citation(LessCitation c) => switch (c) {
    LessCitation.padua2009 => 'Padua et al., 2009',
    LessCitation.padua2015 => 'Padua et al., 2015',
  };

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  static String _pct(double v) => '${(v * 100).round()}%';
  static String _items(List<LessItem> items, {String conjunction = 'or'}) {
    final n = [for (final i in items) '${i.number}'];
    return n.length < 2 ? n.join() : '${n.sublist(0, n.length - 1).join(', ')} $conjunction ${n.last}';
  }

  /// The automated rule for each item, built from the installed rule set.
  static String lessRule(LessItem item) => switch (item) {
    LessItem.kneeFlexionIc => 'Error if knee flexion is below ${_n(LessRules.kneeFlexionIcMinDeg.value)}°',
    LessItem.hipFlexionIc =>
      'Error if hip flexion is ${_n(LessRules.hipInLineMaxDeg.value)}° or less (thigh in line with trunk)',
    LessItem.trunkFlexionIc =>
      'Error if trunk flexion is ${_n(LessRules.trunkUprightMaxDeg.value)}° or less (trunk vertical or extended)',
    LessItem.anklePlantarFlexionIc =>
      'Error if the foot is flatter than ${_n(LessRules.toeFirstMinDeg.value)}° at contact (heel first or flat)',
    LessItem.medialKneePositionIc =>
      'Error if the knee is more than ${_n(LessRules.medialKneeTolerance.value)} hip widths medial to the '
          'hip–midfoot line',
    LessItem.lateralTrunkFlexionIc =>
      'Error if the trunk leans sideways more than ${_n(LessRules.trunkLateralIcMaxDeg.value)}°',
    LessItem.stanceWidthWide =>
      'Error if the feet are more than ${_pct(LessRules.stanceWideMargin.value)} wider than shoulder width',
    LessItem.stanceWidthNarrow =>
      'Error if the feet are more than ${_pct(LessRules.stanceNarrowMargin.value)} narrower than shoulder width',
    LessItem.footPositionToeOut =>
      'Error if the foot turns out more than ${_n(LessRules.toeOutMaxDeg.value)}°',
    LessItem.footPositionToeIn => 'Error if the foot turns in more than ${_n(LessRules.toeInMaxDeg.value)}°',
    LessItem.symmetricFootContact =>
      'Error if the feet land more than ${_n(LessRules.contactOffsetMaxMs.value)} ms apart, or one lands '
          'toe-first and the other does not',
    LessItem.kneeFlexionDisplacement =>
      'Error if the knee flexes less than ${_n(LessRules.kneeFlexionDisplacementMinDeg.value)}° after contact',
    LessItem.hipFlexionDisplacement => _notGreater('hip', LessRules.hipMinIncreaseDeg.value),
    LessItem.trunkFlexionDisplacement => _notGreater('trunk', LessRules.trunkMinIncreaseDeg.value),
    LessItem.medialKneeDisplacement =>
      'Error if, at its most medial point, the knee is more than '
          '${_n(LessRules.medialKneeDisplacementTolerance.value)} hip widths medial to the hip–midfoot line',
    LessItem.jointDisplacement =>
      'Trunk + hip + knee flexion from contact to peak: ${_n(LessRules.jointSoftMinSumDeg.value)}° or more is '
          'soft (0), ${_n(LessRules.jointStiffBelowSumDeg.value)}° to ${_n(LessRules.jointSoftMinSumDeg.value)}° '
          'average (1), below ${_n(LessRules.jointStiffBelowSumDeg.value)}° stiff (2)',
    LessItem.overallImpression => _overallRule(LessRules.current.overallImpression),
  };

  static String _notGreater(String segment, double v) => v == 0
      ? 'Error if $segment flexion at peak knee flexion is not greater than at contact'
      : 'Error if $segment flexion increases by ${_n(v)}° or less from contact to peak knee flexion';

  static String _overallRule(OverallImpressionRule r) =>
      'Excellent (0): soft landing (item 16 = 0) and none of items ${_items(r.frontalTransverseItems)} flagged. '
      'Poor (2): item ${r.largeMotionItem.number} flagged, or a stiff landing (item 16 = 2) with any of them. '
      'Otherwise average (1)';

  static const methodMedialKneeNote =
      "Medial knee position is measured relative to the hip–midfoot line, so stance width doesn't confound it "
      '(a literal vertical through the midfoot flags most wide-stance landings).';
  static String methodNormaliserNote(LengthNormaliser n) => switch (n) {
    LengthNormaliser.hipWidth =>
      'Frontal-plane distances are in hip widths, measured in the same frame. Unlike thigh length, hip width '
          'does not shorten in the front view as the knee bends.',
  };

  /// What item 17's overlap with other items means for the score, derived
  /// from the installed rule.
  static String methodOverlapNote(OverallImpressionRule r) =>
      'Item 17 reuses items ${_items([...r.frontalTransverseItems, LessItem.jointDisplacement], conjunction: 'and')}, '
      'as the published definition does; the '
      'overlap is part of LESS itself, not an artefact of this implementation. So a flagged item '
      '${r.largeMotionItem.number} adds 3 points (1, plus 2 for item 17), and a stiff landing with any of those '
      'items flagged scores at least 5 from them alone. A soft landing with none of them flagged scores 0 for '
      'item 17.';
  static const methodMedialRedundancyNote =
      'Items 5 and 15 apply one rule at contact and at the most medial point, so a knee flagged at contact is '
      'always flagged at item 15 too. With item 17 that is 4 points from one observation.';

  static const methodLimitationsTitle = 'Limitations';
  static const methodLimitations = <String>[
    'Single-view capture estimates knee flexion from the frontal view, to within about ±7°. '
        'Hip, trunk and ankle items and joint displacement (item 16) need the side view and are skipped; '
        'item 17 is scored only when the missing items could not change it.',
    'Contact timing is limited by the frame rate: at 60 fps one frame is 16.7 ms, so item 11 is decided '
        'within one frame of its threshold.',
    'Provisional values are operational choices, not published criteria. They will be recalibrated '
        'if expert item-level scores become available.',
    'Angles are 2D projections in the camera image, so camera placement changes them.',
  ];

  static const methodDataTitle = 'Data and versions';
  static const methodDataReference = 'Reference labels';
  static const methodDataReferenceValue = 'LESS rules applied to marker-based motion capture (OpenCap)';
  static const methodDataPrevalence = 'Prevalence check';
  static const methodDataPrevalenceValue = 'Limroongreungrat dataset (item-level LESS scores, no video)';
  static const methodDataDemo = 'This build';
  static const methodDataDemoValue = 'Synthetic landmarks and a demo model. No real athlete data.';
}
