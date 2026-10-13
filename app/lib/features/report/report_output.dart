/// Hands the report PDF to the browser: print it, or save it as a file. The
/// bytes become an in-memory blob: URL; nothing leaves the device.
library;

import 'dart:typed_data';

import 'report_output_stub.dart' if (dart.library.js_interop) 'report_output_web.dart' as impl;

abstract interface class ReportOutput {
  /// Opens the browser's print dialog for the PDF. Returns false if the
  /// browser refused (the screen then suggests downloading instead).
  Future<bool> print(Uint8List pdf);

  /// Saves the PDF through the browser's download flow.
  void download(Uint8List pdf, String fileName);
}

ReportOutput createReportOutput() => impl.create();
