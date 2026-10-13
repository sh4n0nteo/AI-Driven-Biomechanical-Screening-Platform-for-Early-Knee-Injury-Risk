import 'dart:typed_data';

import 'report_output.dart';

/// Outside a browser (tests) there is nothing to print to.
class _StubOutput implements ReportOutput {
  @override
  Future<bool> print(Uint8List pdf) async => false;

  @override
  void download(Uint8List pdf, String fileName) {}
}

ReportOutput create() => _StubOutput();
