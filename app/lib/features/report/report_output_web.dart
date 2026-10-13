import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../l10n/strings.dart';
import 'report_output.dart';

class _WebOutput implements ReportOutput {
  web.HTMLIFrameElement? _frame;
  String? _frameUrl;

  String _blobUrl(Uint8List pdf) =>
      web.URL.createObjectURL(web.Blob([pdf.toJS].toJS, web.BlobPropertyBag(type: 'application/pdf')));

  /// Loads the PDF into a hidden same-origin iframe and prints that frame,
  /// so only the report is printed, not the app around it.
  @override
  Future<bool> print(Uint8List pdf) async {
    _release();
    final url = _blobUrl(pdf);
    final frame = web.HTMLIFrameElement()
      ..src = url
      ..title = S.reportTitle
      ..style.position = 'fixed'
      ..style.right = '0'
      ..style.bottom = '0'
      ..style.width = '0'
      ..style.height = '0'
      ..style.border = '0';
    final loaded = Completer<void>();
    frame.onload = ((web.Event _) => loaded.complete()).toJS;
    web.document.body!.append(frame);
    _frame = frame;
    _frameUrl = url;
    try {
      await loaded.future.timeout(const Duration(seconds: 10));
      // The built-in PDF viewer needs a moment after load before it prints.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      frame.contentWindow!.print();
      return true;
    } on Object {
      _release();
      return false;
    }
  }

  @override
  void download(Uint8List pdf, String fileName) {
    final url = _blobUrl(pdf);
    final a = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName;
    web.document.body!.append(a);
    a.click();
    a.remove();
    // Give the download a moment to start before the blob is released.
    Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
  }

  void _release() {
    _frame?.remove();
    if (_frameUrl case final url?) web.URL.revokeObjectURL(url);
    _frame = null;
    _frameUrl = null;
  }
}

ReportOutput create() => _WebOutput();
