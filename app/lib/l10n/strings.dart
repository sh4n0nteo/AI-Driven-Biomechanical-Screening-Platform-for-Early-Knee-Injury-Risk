import '../domain/capture.dart';
import '../domain/features.dart';
import '../domain/less.dart';
import '../domain/less_rules.dart';
import '../domain/model_eval.dart';
import '../domain/pose_delegate.dart';
import '../domain/quality.dart';
import '../domain/screening_result.dart';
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

  // Expected time (D-032): measured during this run on this device.
  static const measuringSpeed = 'Measuring the speed on this device';
  static String expectedTime(int seconds, int clips) =>
      'About $seconds s for ${clips == 2 ? 'two clips' : 'one clip'} on this device';
  static String elapsedTime(int seconds) => 'Elapsed $seconds s';

  /// FR12. Shown on every result screen.
  static const disclaimerTitle = 'Screening aid, not a clinical assessment';
  static const disclaimerBody =
      'This tool estimates the score the Landing Error Scoring System (LESS) rules give '
      'on lab motion capture of a landing, with a range. It does not assess injury, '
      'forecast future injury or replace assessment by a qualified clinician.';

  // ---------------------------------------------------------------------------
  // Score states (always shown as colour + icon + text; D-018). The labels
  // never say plain "LESS": the "mocap-rule LESS" qualifier lives in the card
  // title, and the cut-off is named once, from the rule file.
  // ---------------------------------------------------------------------------
  static String get stateAbove => 'Above the cut-off ($lessThreshold)';
  static String get stateBelow => 'Below the cut-off ($lessThreshold)';
  static String get stateInconclusive => 'Inconclusive: range crosses the cut-off ($lessThreshold)';
  static const stateChecklistOnly = 'Checklist only: no estimated score from a single camera';
  static const verdictInsufficient = 'Unable to assess';
  static const toneAboveShort = 'Above cut-off';
  static const toneBelowShort = 'Below cut-off';
  static const toneInconclusiveShort = 'Inconclusive';
  static const toneChecklistOnlyShort = 'Checklist only';
  static const toneInsufficientShort = 'Insufficient quality';
  static const stateAboveBody = 'The whole range is at or above the cut-off.';
  static const stateBelowBody = 'The whole range is below the cut-off.';

  /// Inconclusive: where the estimate sits, which end of the range crosses
  /// the cut-off, and where to look next. Never a call on either side.
  static String stateInconclusiveBody(String estimate, String lower, String upper, int cutoff) {
    final below = double.parse(estimate) < cutoff;
    return below
        ? 'The estimate, $estimate, is below the cut-off, but the lab value could be as high as $upper. '
              'A score of $cutoff or more cannot be ruled out, so this landing is not placed on either side. '
              'To see what drove it, check which items the video checklist scored and what moved the estimate, below.'
        : 'The estimate, $estimate, is at or above the cut-off, but the lab value could be as low as $lower. '
              'A score below $cutoff cannot be ruled out, so this landing is not placed on either side. '
              'To see what drove it, check which items the video checklist scored and what moved the estimate, below.';
  }

  static String stateChecklistOnlyBody(ModelEval e) =>
      'With one camera no score is estimated: on test data, the single-camera model ${versusAverage(e.singleViewVersusAverage)} '
      '(error ${_n2(e.singleViewMaeD)} against ${_n2(e.singleViewMaeA0)}). Only the video checklist is shown.';

  /// How a model compared with giving every jump the training average.
  static String versusAverage(VersusAverage v) => switch (v) {
    VersusAverage.better => 'was closer to the lab value than giving every jump the average',
    VersusAverage.equal => 'did no better than giving every jump the average',
    VersusAverage.worse => 'was further from the lab value than giving every jump the average',
  };

  static String _n2(double v) => v.toStringAsFixed(2);
  static const verdictInsufficientBody =
      'The video quality was not high enough to assess this landing reliably.';

  // Score card
  static const scoreTitle = 'Estimated mocap-rule LESS score';
  static const scoreSubtitle = 'lab-referenced: LESS rules applied to lab motion capture';
  static String scoreLine(String estimate, String lower, String upper) =>
      '$estimate (range $lower to $upper)';
  static String scoreScaleLabel(String estimate, String lower, String upper, int cutoff) =>
      'Estimate $estimate, range $lower to $upper, cut-off $cutoff';
  static String scaleCutoff(int cutoff) => 'Cut-off $cutoff';

  /// Under the score line: what the cut-off on the scale is and how it is used.
  static String get cutoffExplainer =>
      'The cut-off ($lessThreshold) is the published LESS threshold (${citation(lessThresholdCitation)}): '
      'a score of $lessThreshold or more means many landing-technique errors. The result compares the whole '
      'range with it.';

  // ---------------------------------------------------------------------------
  // LESS
  // ---------------------------------------------------------------------------
  static String checklistErrors(int n) => 'Video checklist: $n ${n == 1 ? 'error' : 'errors'}';

  /// The video checklist's bias against mocap-rule LESS on test data
  /// (positive = over-count), worded by its sign.
  static String checklistBias(double bias) => bias >= 0
      ? 'On test data, the video checklist over-counted by about ${bias.toStringAsFixed(1)} errors on average.'
      : 'On test data, the video checklist under-counted by about ${(-bias).toStringAsFixed(1)} errors on average.';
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
  static const driversTitle = 'What moved the estimate';
  static String driversCaveat(int subjects) =>
      'These describe this model on $subjects people, not established risk factors.';
  static const raisesEstimate = 'Raises the estimate';
  static const lowersEstimate = 'Lowers the estimate';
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
  static const singleViewNote =
      'Single view: side-view items are estimated or not measurable, and no score is estimated.';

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
  static const reportChecklist = 'Video checklist';
  static const reportEstimate = 'Estimated mocap-rule LESS score';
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
  static const runtimeHeapNote = 'After a demo run: no pose model ran, so its weights are not counted.';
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
  static const sessionStatTrials = 'Trials';
  static const sessionStatBelow = 'Below the cut-off';
  static const sessionStatInconclusive = 'Inconclusive';
  static const sessionStatAbove = 'Above the cut-off';
  static const sessionStatChecklistOnly = 'Checklist only';
  static const sessionStatUnable = 'Unable to assess';
  static const clearSession = 'Clear session';
  static const clearSessionTitle = 'Clear this session?';
  static String clearSessionBody(int n) =>
      'All $n ${n == 1 ? 'trial' : 'trials'} in this tab will be removed. Nothing was saved, so they cannot be '
      'recovered.';
  static const homeColTrial = 'Trial';
  static const homeColTime = 'Time';
  static const homeColCapture = 'Capture';
  static const homeColResult = 'Result';
  static const homeColEstimate = 'Estimate (range)';
  static const notAvailable = '—';
  static const footerVersion = 'Version';
  static const footerModel = 'Model build';
  static const buildLabel = 'Build';
  static const buildDevelopment = 'development build';
  static const buildChecking = 'checking…';

  // ---------------------------------------------------------------------------
  // New screening
  // ---------------------------------------------------------------------------
  static const newTitle = 'New screening';
  static const newSubtitle = 'Choose how the jump was filmed, add the clip, then run the screening.';
  static const newStepCapture = 'Capture setup';
  static const newStepVideo = 'Video';
  static const newStepChecklist = 'Before you film';
  static const newStepDemo = 'Demo trials';
  static const twoViewTradeoff =
      'Use front and side recordings of the same jump for a score estimate, its range and the full checklist.';
  static const singleViewTradeoff =
      'One camera. Side-view items are estimated or skipped, and no score is estimated.';
  static const diagramCameraFront = 'Front';
  static const diagramCameraSide = 'Side';
  static const diagramBox = 'Box';
  static const diagramLanding = 'Landing';
  static const tabUpload = 'Upload';
  static const tabWebcam = 'Record with webcam';
  static const slotFrontal = 'Front camera';
  static const slotSagittal = 'Side camera';
  static const dropHint = 'Drop a video here or choose a file';
  static const dropFormats = 'MP4 or MOV · 1.5 to 12 s · 60 fps recommended';
  static const chooseFile = 'Choose file';
  static const replaceFile = 'Replace';
  static const removeFile = 'Remove';
  static const readingMetadata = 'Reading video details';
  static String clipSummary(String duration, String size) => '$duration · $size';
  static String megabytes(String mb) => '$mb MB';
  static String secondsShort(String s) => '$s s';
  static const webcamUploadInstead = 'Upload instead';
  static const webcamOffTitle = 'Webcam recording is off';
  static const webcamOffBody =
      "This browser records the webcam at a varying frame rate, which the pose model can't time frame by "
      'frame. Record with the camera app at 60 fps, then upload the clip.';
  static const preflightFullBody = 'Whole body in frame, from head to feet, for the whole jump';
  static const preflightCameraHeight = 'Camera at hip height, on a tripod, not moving';
  static const preflightFrameRate = '60 frames per second recommended (30 minimum)';
  static const preflightClothing = 'Fitted clothing that contrasts with the background';
  static const demoTrialsBody = 'Built-in synthetic trials for demonstration. No file is needed.';
  static const demoTrialA = 'A · Range crosses the cut-off';
  static const demoTrialB = 'B · Single view';
  static const demoTrialC = 'C · Low landmark quality';
  static const demoTrialD = 'D · Below the cut-off';
  static const demoTrialE = 'E · No landing';
  static const runScreening = 'Run screening';
  static const sideCameraQuestion = "The side camera is on the participant's:";
  static String participantSide(ParticipantSide s) => s == ParticipantSide.left ? 'Left' : 'Right';
  static String diagramSideOf(ParticipantSide s) =>
      s == ParticipantSide.left ? "participant's left" : "participant's right";

  static String validationMessage(ValidationCode code) => switch (code) {
    ValidationCode.unsupportedFormat => 'This file type is not supported. Use MP4 or MOV.',
    ValidationCode.tooShort => 'The clip is shorter than $minClipSeconds s. Include the whole jump.',
    ValidationCode.tooLong => 'The clip is longer than ${maxClipSeconds.toInt()} s. Trim it to the jump.',
    ValidationCode.resolutionTooLow => 'The video is below ${minShortSidePx}p. Film at 720p or higher.',
    ValidationCode.frameRateTooLow => 'The frame rate is below ${minFps.toInt()} fps. Contact can be missed.',
    ValidationCode.frameRateBelowRecommended =>
      'Below ${recommendedFps.toInt()} fps. Results may be less precise.',
    ValidationCode.missingSideView => 'Two-view capture needs a side camera clip as well.',
    ValidationCode.missingSideCameraSide =>
      "Choose which of the participant's sides the side camera films (left or right).",
    ValidationCode.frameRateMismatch =>
      'The two clips have different frame rates. Record both at the same frame rate (for example both at 60 fps).',
    ValidationCode.orientationMismatch =>
      'The two clips have different orientations or shapes. Record both in the same orientation '
          '(both landscape or both portrait).',
    ValidationCode.frameRateNotMultiple =>
      'This frame rate cannot be analysed. Record at 60, 120 or 240 fps (higher rates are analysed at 60 fps).',
    ValidationCode.hdrVideo =>
      'This video is HDR, which the pose model is not validated on. '
          'iPhone: Settings → Camera → Record Video → HDR Video: off, then record again.',
    ValidationCode.unsupportedCodecDolbyVision =>
      'This video is Dolby Vision HDR, which the pose model cannot read. '
          'iPhone: Settings → Camera → Record Video → HDR Video: off, then record again.',
    ValidationCode.unsupportedCodecAv1 =>
      'This video is AV1, which the pose model cannot read yet. Export it as H.264 (MP4 or MOV) and upload that.',
  };

  // Pose delegate (D-020): which inference backend produced a result.
  static const poseDelegateLabel = 'Pose delegate';
  static String poseDelegateValue(Provenance p) {
    final d = p.delegate;
    final base = switch (d.fallback) {
      null => d.delegate == PoseDelegate.gpu ? 'GPU (WebGL2)' : 'CPU (WASM)',
      DelegateFallback.webgl2Unavailable => 'CPU (WASM fallback: no WebGL2 in this browser)',
      DelegateFallback.gpuInitFailed => 'CPU (WASM fallback: the GPU model failed to start)',
    };
    return p.poseRan ? base : '$base · demo data: no pose model ran';
  }

  /// Short form for narrow stats: the delegate, with the rest as a caption.
  static String poseDelegateShort(Provenance p) => p.delegate.delegate.wire;
  static String poseDelegateCaption(Provenance p) => [
    switch (p.delegate.fallback) {
      null => p.delegate.delegate == PoseDelegate.gpu ? 'WebGL2' : 'WASM',
      DelegateFallback.webgl2Unavailable => 'WASM fallback: no WebGL2',
      DelegateFallback.gpuInitFailed => 'WASM fallback: GPU failed to start',
    },
    if (!p.poseRan) 'demo data: no pose model ran',
  ].join(' · ');

  static String poseDelegateRangeNote(PoseDelegate d) =>
      'The range uses the limits measured on ${d.wire} landmarks.';

  // ---------------------------------------------------------------------------
  // Processing
  // ---------------------------------------------------------------------------
  static const processingTitle = 'Screening in progress';
  static const processingSubtitle =
      'Every step runs in this browser tab. The video never leaves this device.';
  static const processingPreview = 'Pose preview';
  static const processingPreviewNote = 'Synthetic skeleton (demo data)';
  static const cancelScreening = 'Cancel screening';
  static const startupFailedTitle = 'The screening tool could not start';
  static const startupFailedBody =
      'A file bundled with the app failed its check, so nothing will run. '
      'Rebuild the app from the repository; the problem is below.';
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
  static List<String> howToRead(ModelEval e, PoseDelegate d) => [
    'This estimates what the LESS rules would score if this landing were measured with lab motion '
        'capture. It is not a LESS score from a trained rater.',
    'It does not forecast injury. A result below the cut-off does not mean the athlete is safe.',
    'The range comes from testing on ${e.subjects} adults: the lab value fell inside it for about 95 % '
        'of their jumps. With so few people, the true spread may be wider.',
    'The range is about ±${e.limitsFor(d).halfWidth.toStringAsFixed(1)} points wide, so '
        'most results will be inconclusive or below the cut-off.',
  ];
  static String lessMeasurableLine(int measured) =>
      '$measured of $lessItemCount items measurable in this view';
  static const resultsPlayer = 'Landing';
  static const playerFront = 'Front';
  static const playerSide = 'Side';
  static const playerTrackedNote = 'Body landmarks tracked from your recording';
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
  static const reviewFramesTitle = 'Review landing frames';
  static const reviewFramesAction = 'Inspect flagged frames';
  static const previousFlaggedItem = 'Previous item';
  static const nextFlaggedItem = 'Next item';
  static String checklistReviewBody(ScreeningResult r) =>
      'The video checklist scored ${r.explanation!.less.score} points. After correction for its average '
      'over-count, it scored ${_n2(r.adjustedChecklist!)}, reaching the ${r.score.cutoff}-point review cut-off.';
  static String reviewProgress(LessItemResult row, int current, int count) =>
      'Flagged item $current of $count · ${lessItems[row.item.number - 1]} · frame ${row.frame! + 1}';
  static String attributionFootnote(String base, String output) =>
      'Contributions in points of estimated score. Base value $base + contributions = $output.';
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
  static const failVideoTitle = "This video can't be read";
  static const failVideoBody =
      'The browser could not decode this file frame by frame at one constant frame rate, so no result was '
      'produced. This is a video problem, not a finding about the athlete.';
  static const failVideoTips = <String>[
    'Export or record the clip as H.264 MP4 at a constant 60 fps.',
    'On an iPhone: Settings > Camera > Formats > Most Compatible.',
    'HEVC ("High Efficiency") clips need a browser that decodes HEVC, such as Google Chrome on a Mac.',
    'HDR video is not supported. iPhone: Settings → Camera → Record Video → HDR Video: off.',
    'Upload the original recording; trimming apps often re-encode at a variable frame rate.',
  ];
  static const failDecodeTitle = "The video couldn't be read frame by frame";
  static const failDecodeBody =
      'A frame the file lists never came out of the decoder, so the frames could not be matched to their '
      'times and no result was produced. This is a video problem, not a finding about the athlete.';
  static const failDecodeTips = <String>[
    'Try again with other tabs and apps closed.',
    'Export the clip again from the camera app (H.264 MP4, constant 60 fps).',
    'Use the original recording rather than a copy sent through a messaging app.',
  ];
  static const failNoPoseTitle = 'No person was found';
  static const failNoPoseBody =
      'The pose model did not find a person in any frame, so no result was produced.';
  static const failNoPoseTips = <String>[
    'Keep the whole body in frame, from the box to the rebound.',
    'Film in even light, with no bright window or lamp behind the athlete.',
    'Place the camera about 3 to 4 m from the landing spot.',
  ];
  static const failSyncTitle = "The two clips couldn't be lined up";
  static const failSyncBody =
      'The front and side clips are matched by the up-and-down movement both cameras see. Their timings did '
      'not agree, so a result could be scored at the wrong moment and none was produced.';
  static const failSyncOverlapBody =
      'The front and side clips were lined up, but the side clip does not cover the whole landing, so no '
      'result was produced.';
  static const failSyncTips = <String>[
    'Start both cameras, then jump. Stop them after the rebound.',
    'Keep both feet, knees and hips in view in both cameras for the whole jump.',
    'Record both clips at the same frame rate and in the same orientation.',
  ];
  static const failGeometryTitle = "The body landmarks couldn't be measured";
  static const failGeometryBody =
      'Some landmarks landed on top of each other, so an angle had no defined value and no result was '
      'produced. This is a video problem, not a finding about the athlete.';
  static const failGeometryTips = <String>[
    'Keep the whole body visible, not cut off at the frame edge.',
    'Place the camera at about hip height, level, facing the athlete.',
    "Don't stand too close: the whole jump should fit in the frame.",
  ];
  static String failCode(String code, String? detail) =>
      detail == null || detail.isEmpty ? 'Reason code $code' : 'Reason code $code \u00B7 $detail';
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
  static String driverSentence(FeatureId id, {required bool raisesEstimate}) {
    String side(String leftText, String rightText) => id.name.endsWith('Left') ? leftText : rightText;
    return switch (id) {
      FeatureId.fppaIcLeft || FeatureId.fppaIcRight =>
        raisesEstimate
            ? side('Left knee moved inward at initial contact', 'Right knee moved inward at initial contact')
            : side(
                'Left knee stayed over the foot at initial contact',
                'Right knee stayed over the foot at initial contact',
              ),
      FeatureId.kneeFlexionIcLeft || FeatureId.kneeFlexionIcRight =>
        raisesEstimate
            ? side(
                'Left knee was fairly straight at initial contact',
                'Right knee was fairly straight at initial contact',
              )
            : side(
                'Left knee was well bent at initial contact',
                'Right knee was well bent at initial contact',
              ),
      FeatureId.stanceWidthIc =>
        raisesEstimate
            ? 'Feet landed closer together than shoulder width'
            : 'Feet landed about shoulder width apart',
      FeatureId.trunkFlexionIc =>
        raisesEstimate
            ? 'Trunk was fairly upright at initial contact'
            : 'Trunk leaned forward at initial contact',
      FeatureId.kneeFlexionDisplacement =>
        raisesEstimate ? 'Knees bent less through the landing' : 'Knees bent deeply through the landing',
      FeatureId.valgusDisplacement =>
        raisesEstimate
            ? 'Knees moved further inward during the landing'
            : 'Knees held their alignment during the landing',
      FeatureId.contactOffset =>
        raisesEstimate ? 'Feet touched down at different times' : 'Feet touched down together',
      _ => id.name,
    };
  }

  /// Plain-language label for every input column of the shipped model (D-022),
  /// for its TreeSHAP attributions, in feature_dictionary.csv order
  /// (labels_test). Observation wording only: each says what was measured in
  /// the video, never what it means for the person (non-negotiable 2).
  /// "Larger" / "smaller" leg = the per-leg aggregation of D-016 / D-014 §2.
  static const featureColumnLabels = <String, String>{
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
  static const unitPoints = 'pts';
  static const notMeasuredShort = 'not measured';
  static const noValue = '\u2014';
  static const playerNoLandmarks =
      'No body landmarks: the run stopped before the pose model produced a frame.';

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
  static const gallerySectionVerdict = 'Result badges';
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
    'Estimates the score the Landing Error Scoring System (LESS) rules give on lab motion capture, '
        'with a range, and says whether the range is below, across or above the cut-off.',
    'Shows which measurements moved the estimate, and the LESS checklist scored on the video.',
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
    ('Score', 'The model estimates the mocap-rule LESS total and its range.'),
    ('Explain', 'Feature attributions and the rule-based LESS checklist.'),
  ];

  static String methodPerformanceTitle(ModelEval e) => 'How well this works (${e.displayName})';
  static String methodPerformanceIntro(ModelEval e) =>
      'Tested on ${e.modelsRows} two-view jumps from ${e.subjects} adults, repeated ${e.resamplings} times '
      'with different people held out, on landmarks from the ${e.defaultDelegate.wire} pose delegate this app '
      "uses by default, with the two cameras lined up by the app's own sync. Average error against "
      'mocap-rule LESS, in points, mean ± SD over the repeats. Lower is better.';
  static const methodColModel = 'Compared';
  static const methodColError = 'Average error';
  static const methodColMeaning = 'What it means';
  static String methodModelName(LadderModel m, ModelEval e) => switch (m) {
    LadderModel.a0 => 'Average only',
    LadderModel.a => 'Video checklist',
    LadderModel.aPrime => 'Video checklist, bias-corrected',
    LadderModel.d => '${e.displayName[0].toUpperCase()}${e.displayName.substring(1)} (this app)',
  };
  static String methodModelSentence(LadderModel m, ModelEval e) => switch (m) {
    LadderModel.a0 => 'Gives every jump the same average score. The bar any method has to beat.',
    LadderModel.a =>
      'The LESS rules applied to the video. It over-counts by about '
          '${e.checklistBiasFor(e.defaultDelegate, twoView: true).toStringAsFixed(1)} errors.',
    LadderModel.aPrime =>
      'The checklist minus its average over-count. ${switch (e.aPrimeVersusAverage) {
        VersusAverage.better => 'Lower average error than the average.',
        VersusAverage.equal => 'No lower average error than the average.',
        VersusAverage.worse => 'Still a higher average error than the average.',
      }}',
    LadderModel.d => 'Estimates the score from video measurements. ${_dVersusAverage(e)}',
  };

  /// Model D against the training average, as the JSON's numbers say.
  static String _dVersusAverage(ModelEval e) {
    final d = e.models[LadderModel.d]!.maeMean;
    final a0 = e.models[LadderModel.a0]!.maeMean;
    return switch (e.twoViewVersusAverage) {
      VersusAverage.better => 'Lower average error than the average, by only ${_n2(a0 - d)} points.',
      VersusAverage.equal => 'No lower average error than the average.',
      VersusAverage.worse => 'Higher average error than the average, by ${_n2(d - a0)} points.',
    };
  }

  static String methodError(double mean, double sd) =>
      '${mean.toStringAsFixed(2)} ± ${sd.toStringAsFixed(2)}';
  static const methodRangeLabel = 'The range';
  static String methodRange(ModelEval e) {
    String between(AgreementLimits l) =>
        '${l.upper.toStringAsFixed(2)} below and ${(-l.lower).toStringAsFixed(2)} above the estimate';
    final cpu = e.limitsFor(PoseDelegate.cpu);
    final gpu = e.limitsFor(PoseDelegate.gpu);
    return "The range shown with each estimate is ${e.displayName}'s 95 % limits of agreement with lab motion "
        'capture, measured separately for each pose delegate. On CPU landmarks (the default) the lab value was '
        'between ${between(cpu)} for about 95 % of test jumps; on GPU landmarks (only when asked for in the page '
        'address) between ${between(gpu)}. '
        'Each result uses the limits of the delegate that produced it. The result compares the whole range, '
        'not the estimate, with the cut-off.';
  }

  static const methodModelLimitsLabel = 'What these numbers cannot show';
  static List<String> methodModelLimits(ModelEval e) => [
    'Tested on ${e.subjects} adults only. Results may not hold for other people, cameras or ages.',
    _significanceLine(e),
    'The range spans about ±${e.limitsFor(e.defaultDelegate).halfWidth.toStringAsFixed(1)} points around the '
        'estimate.',
    ?_delegateLine(e),
    // Provenance of the training landmarks (D-020, D-026), not a result.
    'The model was trained on landmarks from this app running in a browser on one Apple M4 computer '
        "(CPU delegate), with the two cameras lined up by the app's own sync, the same way the app lines "
        'them up for every two-view screening. The GPU delegate was checked on the same machine. Other GPUs '
        'are untested.',
    'Only ${e.trialsAtOrAboveCutoff} of ${e.trialsLabelled} lab-scored jumps were at ${e.cutoff} or more, and '
        'the model estimated ${e.modelTrialsAtOrAboveCutoff == 0 ? 'no' : '${e.modelTrialsAtOrAboveCutoff}'} '
        'test jump at ${e.cutoff} or more.',
    'With one camera the model ${versusAverage(e.singleViewVersusAverage)} (error ${_n2(e.singleViewMaeD)} '
        'against ${_n2(e.singleViewMaeA0)}), so single-view results show the checklist only.',
    'Agreement is with LESS rules applied to lab motion capture, not with LESS scored by trained raters.',
  ];

  /// What the subject-level permutation test says, from the JSON's numbers:
  /// the test's own rows and delegate, then the default delegate's numbers.
  static String _significanceLine(ModelEval e) {
    final sig = e.significance;
    final d = e.models[LadderModel.d]!.maeMean;
    final a0 = e.models[LadderModel.a0]!.maeMean;
    final where = sig.measuredOn == e.defaultDelegate
        ? 'measured on ${sig.measuredOn.wire} landmarks'
        : 'measured on ${sig.measuredOn.wire} landmarks, the ones it was trained on; no permutation test was '
              'pre-registered for ${e.defaultDelegate.wire}';
    final compared = sig.maeD < sig.maeA0
        ? 'slightly lower than'
        : sig.maeD == sig.maeA0
        ? 'the same as'
        : 'higher than';
    final verdict = sig.pValue < 0.05 ? 'and this held in a' : 'but not significantly in a';
    // Within a factor of two of the 0.05 threshold either way: said, not hidden.
    final near = sig.pValue >= 0.025 && sig.pValue < 0.1
        ? ' The advantage is small and p is near the 0.05 threshold.'
        : '';
    final defaultDelegate = sig.measuredOn == e.defaultDelegate
        ? ''
        : ' The same comparison on ${e.defaultDelegate.wire} landmarks (this app\'s default, ${e.modelsRows} '
              'jumps): ${_n2(d)} against ${_n2(a0)}.';
    return 'On these ${e.subjects} people, the model\'s average error is $compared giving every jump the '
        'training average (${_n2(sig.maeD)} against ${_n2(sig.maeA0)} over ${sig.rows} jumps), $verdict '
        'subject-level permutation test '
        '(p = ${sig.pValue.toStringAsFixed(3)}, ${sig.permutations} permutations, $where).$near$defaultDelegate';
  }

  /// The default delegate's agreement against the training delegate's, on the
  /// same rows (D-026 c); none when the default is the training delegate.
  static String? _delegateLine(ModelEval e) {
    final (cpuIcc, cpuMae) = (e.cpuOnSameRowsIccD, e.cpuOnSameRowsMaeD);
    if (cpuIcc == null || cpuMae == null) return null;
    final d = e.models[LadderModel.d]!;
    final lower = d.iccMean < cpuIcc ? 'lower' : 'not lower';
    return 'Agreement on ${e.defaultDelegate.wire} landmarks is $lower than on the CPU landmarks the model was '
        'trained on: on the same ${e.modelsRows} jumps, ICC ${_n2(d.iccMean)} against '
        '${_n2(cpuIcc)}, average error ${_n2(d.maeMean)} against ${_n2(cpuMae)}.';
  }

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
      'the result shown.';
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
  static const methodDataEvaluation = 'Model evaluation';
  static String methodDataEvaluationValue(String version, String commit) =>
      '$version, results commit $commit';
  static const methodDataDemo = 'Demo trials';
  static const methodDataDemoValue =
      'The built-in demo trials A to E: synthetic landmarks and a demo model, labelled as demo data. Uploads run the real pipeline.';
}
