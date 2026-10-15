/// /#/dev/pose: the pose parity harness page (D-019), not linked in the UI.
/// The web implementation is behind a conditional import (package:web).
library;

export 'pose_dev_page_stub.dart' if (dart.library.js_interop) 'pose_dev_page_web.dart';
