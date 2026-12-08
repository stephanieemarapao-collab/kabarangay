/// The in-browser document editor (web/doc_editor.html): edit templates and
/// prepared documents as real pages, preview them and print them.
///
/// On the website it runs in a frame, and in the Android app in a web view
/// that loads the same page from the app's assets. Either way printing sends
/// only the document to the printer: no sidebar, buttons or notes.
library;

export 'document_frame_stub.dart'
    if (dart.library.js_interop) 'document_frame_web.dart'
    if (dart.library.io) 'document_frame_io.dart';
