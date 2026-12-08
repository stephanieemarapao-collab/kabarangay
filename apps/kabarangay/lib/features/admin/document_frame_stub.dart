import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

/// Whether this build can edit, preview and print documents.
const canEditDocuments = false;

class DocEditorController {
  VoidCallback? onChanged;
  Future<void> get ready async {}
  Future<void> load({
    required String html,
    String mode = 'document',
    List<Map<String, String>> fields = const [],
    bool readOnly = false,
  }) async {}
  Future<String> getHtml() async => '';
  Future<String?> importDocx(Uint8List bytes) async => 'Open KaBarangay on the website to do this.';
  void print() {}
}

class DocEditor extends StatelessWidget {
  const DocEditor({super.key, required this.controller});
  final DocEditorController controller;

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(KbSpace.lg),
          child: Text(
            'Open KaBarangay on the website to edit, preview and print documents.',
            textAlign: TextAlign.center,
            style: TextStyle(color: KbColors.textMuted),
          ),
        ),
      );
}

Future<(String, Uint8List)?> pickDocxFile() async => null;
