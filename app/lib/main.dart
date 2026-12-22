import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/bundled_files.dart';
import 'app/startup_failure.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await installBundledFiles(rootBundle.loadString);
  } catch (e) {
    // The app still refuses to run on a bad bundled file; it says so instead
    // of leaving the tab blank (D-031 error states).
    runApp(StartupFailure(error: e));
    return;
  }
  runApp(const ProviderScope(child: ScreeningApp()));
}
