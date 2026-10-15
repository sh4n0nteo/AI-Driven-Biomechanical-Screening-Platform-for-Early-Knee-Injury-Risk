/// MediaPipe PoseLandmarker in a Web Worker (D-019), behind a conditional
/// import: the web implementation uses package:web; the stub keeps the Dart VM
/// (tests) compiling.
library;

export 'browser_pose_estimator_stub.dart' if (dart.library.js_interop) 'browser_pose_estimator_web.dart';
