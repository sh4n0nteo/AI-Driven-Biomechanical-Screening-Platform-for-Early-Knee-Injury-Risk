import 'package:acl_screening/app/startup_failure.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A bundled file that fails its check stops the app; the tab says why
/// instead of staying blank (D-031 error states).
void main() {
  for (final size in const [Size(1280, 720), Size(390, 800)]) {
    testWidgets('startup failure names the problem at ${size.width.toInt()} px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const StartupFailure(error: FormatException('model_v1c_d.json: SHA-256 mismatch')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(S.startupFailedTitle), findsOneWidget);
      expect(find.text('FormatException: model_v1c_d.json: SHA-256 mismatch'), findsOneWidget);
    });
  }
}
