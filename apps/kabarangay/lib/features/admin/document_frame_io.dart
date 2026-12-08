import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Whether this build can edit, preview and print documents.
const canEditDocuments = true;

/// Drives one document editor (web/doc_editor.html, bundled with the app)
/// shown in a web view. Same page and same commands as on the website.
class DocEditorController {
  DocEditorController() {
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFDFE3E8))
      ..addJavaScriptChannel('KbBridge', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) => _loaded()))
      ..loadFlutterAsset('web/doc_editor.html');
  }

  late final WebViewController _web;
  final _ready = Completer<void>();
  final _pending = <int, Completer<Object?>>{};
  var _nextId = 0;

  /// Called when the user changes the document.
  VoidCallback? onChanged;

  Future<void> get ready => _ready.future;

  Future<void> _loaded() async {
    if (_ready.isCompleted) return;
    await _web.runJavaScript(
      "window.kbOnChange = function () { KbBridge.postMessage('{\"change\":true}'); };",
    );
    _ready.complete();
  }

  void _onMessage(String raw) {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    if (m['change'] == true) {
      onChanged?.call();
      return;
    }
    final c = _pending.remove(m['id']);
    if (c == null) return;
    if (m['ok'] == true) {
      c.complete(m['v']);
    } else {
      c.completeError(Exception(m['e'] ?? 'Editor error'));
    }
  }

  /// Runs [expr] (a value or a promise) in the page and returns its result.
  Future<Object?> _call(String expr) async {
    await ready;
    final id = ++_nextId;
    final c = _pending[id] = Completer<Object?>();
    await _web.runJavaScript('''
Promise.resolve().then(function () { return $expr; }).then(
  function (v) { KbBridge.postMessage(JSON.stringify({id: $id, ok: true, v: v === undefined ? null : v})); },
  function (e) { KbBridge.postMessage(JSON.stringify({id: $id, ok: false, e: String((e && e.message) || e)})); });
''');
    return c.future;
  }

  /// Shows [html]. [mode] is `template` (fields shown as markers, Insert
  /// field available) or `document`. [readOnly] hides the toolbar (preview).
  Future<void> load({
    required String html,
    String mode = 'document',
    List<Map<String, String>> fields = const [],
    bool readOnly = false,
  }) async {
    final opts = jsonEncode({'html': html, 'mode': mode, 'fields': fields, 'readOnly': readOnly});
    await _call('window.kbInit($opts)');
  }

  /// The edited document.
  Future<String> getHtml() async => (await _call('window.kbGetHtml()') as String?) ?? '';

  /// Converts a Word file and shows it. Returns an error message, or null.
  Future<String?> importDocx(Uint8List bytes) async {
    try {
      final r = await _call('window.kbImportDocx(${jsonEncode(base64Encode(bytes))})');
      if (r is Map && r['ok'] == true) return null;
      return (r is Map ? r['error'] as String? : null) ?? 'The file could not be read.';
    } catch (_) {
      return 'The file could not be read.';
    }
  }

  /// Opens Android's print screen for the document only, without the
  /// toolbar. Print to a printer the phone can reach, or save as PDF.
  Future<void> print() async {
    final html = await _call('''(function () {
  document.getElementById('doc').style.zoom = 1;
  var d = document.documentElement.cloneNode(true);
  d.querySelectorAll('script,#toolbar').forEach(function (n) { n.remove(); });
  return '<!DOCTYPE html>' + d.outerHTML;
})()''') as String;
    await Printing.layoutPdf(
      name: 'KaBarangay document',
      // Deprecated but still supported on Android, where it renders with the
      // system WebView, so the page's print styles apply as on the website.
      // ignore: deprecated_member_use
      onLayout: (format) => Printing.convertHtml(format: format, html: html),
    );
  }
}

/// The editor. Size it with its parent.
class DocEditor extends StatelessWidget {
  const DocEditor({super.key, required this.controller});
  final DocEditorController controller;

  @override
  Widget build(BuildContext context) => WebViewWidget(
        controller: controller._web,
        // The editor scrolls and selects text itself; keep its gestures.
        gestureRecognizers: {Factory<EagerGestureRecognizer>(() => EagerGestureRecognizer())},
      );
}

/// Lets the user choose a .docx file from the phone. Returns (name, bytes) or null.
Future<(String, Uint8List)?> pickDocxFile() async {
  final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['docx']);
  if (f == null) return null;
  return (f.name, await f.readAsBytes());
}
