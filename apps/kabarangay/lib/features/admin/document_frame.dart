/// Shows a printable document page (HTML) and prints it.
///
/// On the website the page is shown in an isolated frame, so printing
/// sends only the document to the printer: no sidebar, buttons or notes.
/// The Android app shows a note instead.
library;

export 'document_frame_stub.dart'
    if (dart.library.js_interop) 'document_frame_web.dart';
