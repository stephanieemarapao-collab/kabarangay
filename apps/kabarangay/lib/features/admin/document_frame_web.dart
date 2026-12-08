import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../core/popup_routes.dart';

/// Whether this build can edit, preview and print documents.
const canEditDocuments = true;

/// Drives one document editor frame (web/doc_editor.html).
class DocEditorController {
  web.HTMLIFrameElement? _frame;
  Completer<void> _ready = Completer<void>();

  /// Called when the user changes the document.
  VoidCallback? onChanged;

  JSObject? get _win => _frame?.contentWindow as JSObject?;

  Future<void> get ready => _ready.future;

  bool _active = true;

  /// The frame sits above Flutter's own layers, so it would catch the clicks
  /// meant for a dialog or menu drawn over it. Off while one is open.
  void _setActive(bool active) {
    _active = active;
    _frame?.style.pointerEvents = active ? 'auto' : 'none';
  }

  void _attach(web.HTMLIFrameElement f) {
    if (_ready.isCompleted) _ready = Completer<void>();
    _frame = f;
    _setActive(_active);
    f.addEventListener(
      'load',
      ((web.Event _) {
        final w = _win;
        if (w == null) return;
        w['kbOnChange'] = (() => onChanged?.call()).toJS;
        if (!_ready.isCompleted) _ready.complete();
      }).toJS,
    );
  }

  /// Shows [html]. [mode] is `template` (fields shown as markers, Insert
  /// field available) or `document`. [readOnly] hides the toolbar (preview).
  Future<void> load({
    required String html,
    String mode = 'document',
    List<Map<String, String>> fields = const [],
    bool readOnly = false,
  }) async {
    await ready;
    _win?.callMethod(
      'kbInit'.toJS,
      {'html': html, 'mode': mode, 'fields': fields, 'readOnly': readOnly}.jsify(),
    );
  }

  /// The edited document.
  Future<String> getHtml() async {
    await ready;
    return (_win!.callMethod('kbGetHtml'.toJS) as JSString).toDart;
  }

  /// Converts a Word file and shows it. Returns an error message, or null.
  Future<String?> importDocx(Uint8List bytes) async {
    await ready;
    final p = _win!.callMethod('kbImportDocx'.toJS, base64Encode(bytes).toJS) as JSPromise;
    final r = (await p.toDart) as JSObject;
    if ((r['ok'] as JSBoolean).toDart) return null;
    return (r['error'] as JSString?)?.toDart ?? 'The file could not be read.';
  }

  /// Opens the browser's print dialog for the document only.
  void print() => _win?.callMethod('kbPrint'.toJS);
}

/// The editor frame. Size it with its parent.
class DocEditor extends StatelessWidget {
  const DocEditor({super.key, required this.controller});
  final DocEditorController controller;

  @override
  Widget build(BuildContext context) {
    final own = ModalRoute.of(context);
    return ValueListenableBuilder<Route<dynamic>?>(
      // Takes clicks only when no dialog or menu is open above it.
      valueListenable: PopupRouteTracker.top,
      builder: (_, top, child) {
        controller._setActive(top == null || top == own);
        return child!;
      },
      child: HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: (Object e) {
          final f = e as web.HTMLIFrameElement;
          f.style
            ..border = '0'
            ..width = '100%'
            ..height = '100%'
            ..backgroundColor = '#dfe3e8';
          f.title = 'Document editor';
          controller._attach(f);
          f.src = 'doc_editor.html';
        },
      ),
    );
  }
}

/// Lets the user choose a .docx file. Returns (name, bytes) or null.
Future<(String, Uint8List)?> pickDocxFile() {
  final done = Completer<(String, Uint8List)?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.docx,application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  Future<void> read() async {
    final f = input.files?.item(0);
    if (f == null) {
      if (!done.isCompleted) done.complete(null);
      return;
    }
    final buf = await f.arrayBuffer().toDart;
    if (!done.isCompleted) done.complete((f.name, buf.toDart.asUint8List()));
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      read();
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!done.isCompleted) done.complete(null);
    }).toJS,
  );
  input.click();
  return done.future;
}
