import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

/// Whether this build can show and print document pages.
const canShowDocumentPages = false;

class DocumentFrameController {
  bool get ready => false;
  Future<void> print() async {}
}

class DocumentFrame extends StatelessWidget {
  const DocumentFrame({super.key, required this.html, this.controller});
  final String html;
  final DocumentFrameController? controller;

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(KbSpace.lg),
          child: Text(
            'Open KaBarangay on the website to preview and print documents.',
            textAlign: TextAlign.center,
            style: TextStyle(color: KbColors.textMuted),
          ),
        ),
      );
}
