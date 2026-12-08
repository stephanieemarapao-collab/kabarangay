/// The in-browser document editor (web/doc_editor.html): edit templates and
/// prepared documents as real pages, preview them and print them.
///
/// On the website it runs in a frame, so printing sends only the document
/// to the printer: no sidebar, buttons or notes. The Android app shows a note.
library;

export 'document_frame_stub.dart'
    if (dart.library.js_interop) 'document_frame_web.dart';
