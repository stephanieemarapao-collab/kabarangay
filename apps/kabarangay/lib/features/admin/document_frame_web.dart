import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Whether this build can show and print document pages.
const canShowDocumentPages = true;

class DocumentFrameController {
  web.HTMLIFrameElement? _frame;

  bool get ready => _frame?.contentWindow != null;

  /// Opens the browser's print dialog for the document only.
  Future<void> print() async {
    final w = _frame?.contentWindow;
    if (w == null) return;
    w.focus();
    w.print();
  }
}

class DocumentFrame extends StatefulWidget {
  const DocumentFrame({super.key, required this.html, this.controller});
  final String html;
  final DocumentFrameController? controller;

  @override
  State<DocumentFrame> createState() => _DocumentFrameState();
}

class _DocumentFrameState extends State<DocumentFrame> {
  web.HTMLIFrameElement? _frame;

  @override
  void didUpdateWidget(DocumentFrame old) {
    super.didUpdateWidget(old);
    if (old.html != widget.html) _frame?.srcdoc = widget.html.toJS;
    if (old.controller != widget.controller) widget.controller?._frame = _frame;
  }

  @override
  void dispose() {
    if (widget.controller?._frame == _frame) widget.controller?._frame = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: (Object e) {
          final f = e as web.HTMLIFrameElement;
          f.style
            ..border = '0'
            ..width = '100%'
            ..height = '100%'
            ..backgroundColor = '#dfe3e8';
          f.title = 'Document preview';
          f.srcdoc = widget.html.toJS;
          _frame = f;
          widget.controller?._frame = f;
        },
      );
}
