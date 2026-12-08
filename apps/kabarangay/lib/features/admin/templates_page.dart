import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'admin_shell.dart';
import 'common.dart';
import 'document_editor_page.dart' show busyFilledButton, editorBox, showDocumentPreview;
import 'document_frame.dart';

const _maxDocxBytes = 10 * 1024 * 1024;

String _sourceLabel(String? s) => switch (s) {
      'upload' => 'Uploaded Word template',
      'custom' => 'Customized template',
      _ => 'Built-in template',
    };

Color _sourceColor(String? s) => switch (s) {
      'upload' => KbColors.teal700,
      'custom' => KbColors.info,
      _ => KbColors.textMuted,
    };

String _size(Object? bytes) {
  final b = (bytes as num?)?.toInt() ?? 0;
  if (b >= 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(b / 1024).ceil()} KB';
}

/// Document Template Management: one template per document type.
class TemplatesPage extends ConsumerStatefulWidget {
  const TemplatesPage({super.key});

  @override
  ConsumerState<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends ConsumerState<TemplatesPage> {
  int _version = 0;

  Future<void> _delete(Map<String, dynamic> t) async {
    final type = t['documentType'] as Map<String, dynamic>;
    final ok = await confirm(context,
        title: 'Delete this template?',
        message: '${type['name']} will go back to its built-in format. '
            'Documents already prepared and saved are not changed.',
        action: 'Delete template',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await ref.read(apiClientProvider).delete('/api/admin/document-templates/${type['id']}');
      if (!mounted) return;
      showMessage(context, 'Template deleted. ${type['name']} now uses the built-in format.');
      setState(() => _version++);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return AdminPage(children: [
      const AdminPageHeader(
        title: 'Document Templates',
        subtitle: 'Upload and edit the format used for each document. '
            'Requests are prepared from these templates.',
      ),
      if (!canEditDocuments)
        const Padding(
          padding: EdgeInsets.only(bottom: KbSpace.md),
          child: KbAlert(
            message: 'Open KaBarangay on the website to upload, edit and print templates.',
            color: KbColors.info,
            icon: Icons.info_outline,
          ),
        ),
      SectionCard(
        child: Loader<Map<String, dynamic>>(
          key: ValueKey(_version),
          load: () => api.get('/api/admin/document-templates'),
          builder: (context, data, reload) {
            final items = (data['items'] as List).cast<Map<String, dynamic>>();
            if (items.isEmpty) {
              return const EmptyState(
                  icon: Icons.article_outlined,
                  message: 'Add a document type under Document Requests first.');
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text(
                'Each document type has one template. Upload the barangay\'s Word (.docx) format, '
                'or edit the built-in one. Insert fields such as Resident Name or Purpose so they '
                'are filled in automatically for each request.',
                style: TextStyle(color: KbColors.textMuted),
              ),
              const SizedBox(height: KbSpace.md),
              HeaderRow(children: [
                const Expanded(flex: 3, child: Text('DOCUMENT TYPE')),
                if (wide) const Expanded(flex: 3, child: Text('TEMPLATE')),
                if (wide) const SizedBox(width: 200, child: Text('PAYMENT')),
                const SizedBox(width: 96),
              ]),
              for (final t in items) _row(context, t, wide),
            ]);
          },
        ),
      ),
    ]);
  }

  Widget _row(BuildContext context, Map<String, dynamic> t, bool wide) {
    final type = t['documentType'] as Map<String, dynamic>;
    final source = t['source'] as String?;
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      StatusBadge(label: _sourceLabel(source), color: _sourceColor(source)),
      if (t['fileName'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('${t['fileName']} · ${_size(t['fileSize'])}',
              style: const TextStyle(fontSize: 13)),
        ),
      if (t['updatedAt'] != null)
        Text(
            'Saved ${formatDateTime(t['updatedAt'])}${t['updatedBy'] != null ? ' by ${t['updatedBy']}' : ''}',
            style: const TextStyle(color: KbColors.textMuted, fontSize: 12.5)),
    ]);
    return ListRow(
      onTap: () => context.go('/admin/templates/${type['id']}'),
      children: [
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${type['name']}',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: type['isActive'] == true ? null : KbColors.textMuted)),
            if (type['isActive'] != true)
              const Text('Hidden from residents',
                  style: TextStyle(color: KbColors.textMuted, fontSize: 12.5)),
            if (!wide) ...[const SizedBox(height: 6), info],
          ]),
        ),
        if (wide) Expanded(flex: 3, child: info),
        if (wide)
          SizedBox(
              width: 200,
              // A long fee shrinks the badge instead of covering the buttons.
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: PaymentNote(type['requiresPayment'] == true, amount: type['feeAmount']))),
        SizedBox(
          width: 96,
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            IconButton(
              tooltip: 'Edit template',
              icon: const Icon(Icons.edit_document, color: KbColors.teal700),
              onPressed: () => context.go('/admin/templates/${type['id']}'),
            ),
            if (source != 'builtin')
              IconButton(
                tooltip: 'Delete template',
                icon: const Icon(Icons.delete_outline, color: KbColors.error),
                onPressed: () => _delete(t),
              ),
          ]),
        ),
      ],
    );
  }
}

/// Upload, edit, preview and print the template of one document type.
class TemplateEditorPage extends ConsumerStatefulWidget {
  const TemplateEditorPage({super.key, required this.typeId, this.initialFile});
  final int typeId;

  /// A Word file chosen when adding or editing the document type: opened
  /// right away, saved with the template on Save Changes.
  final (String, Uint8List)? initialFile;

  @override
  ConsumerState<TemplateEditorPage> createState() => _TemplateEditorPageState();
}

class _TemplateEditorPageState extends ConsumerState<TemplateEditorPage> {
  final _editor = DocEditorController();
  Map<String, dynamic>? _data;
  Object? _loadError;
  bool _dirty = false;
  bool _busy = false;
  String? _error;

  /// A newly chosen .docx, sent with the next save.
  (String, Uint8List)? _pendingFile;
  bool _firstLoad = true;

  ApiClient get _api => ref.read(apiClientProvider);
  String get _path => '/api/admin/document-templates/${widget.typeId}';
  Map<String, dynamic> get _type => _data!['documentType'] as Map<String, dynamic>;
  List<Map<String, String>> get _fields => [
        for (final f in (_data!['fields'] as List).cast<Map<String, dynamic>>())
          {'key': '${f['key']}', 'label': '${f['label']}'}
      ];

  @override
  void initState() {
    super.initState();
    _editor.onChanged = () {
      if (!_dirty && mounted) setState(() => _dirty = true);
    };
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await _api.get(_path);
      if (!mounted) return;
      setState(() {
        _data = d;
        _loadError = null;
        _dirty = false;
        _pendingFile = null;
      });
      await _show(d['html'] as String);
      if (widget.initialFile case (final name, final bytes)? when _firstLoad) {
        _firstLoad = false;
        await _importFile(name, bytes);
      }
      _firstLoad = false;
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  Future<void> _show(String html) => _editor.load(html: html, mode: 'template', fields: _fields);

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final html = await _editor.getHtml();
      await _api.put(_path, {
        'html': html,
        if (_pendingFile case (final name, final bytes)?)
          'file': {'name': name, 'data': base64Encode(bytes)},
      });
      if (!mounted) return;
      showMessage(context, 'Template saved. New documents for ${_type['name']} will use it.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.fields['file'] ?? e.fields['html'] ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    final picked = await pickDocxFile();
    if (picked == null || !mounted) return;
    await _importFile(picked.$1, picked.$2);
  }

  Future<void> _importFile(String name, Uint8List bytes) async {
    if (!name.toLowerCase().endsWith('.docx')) {
      setState(() => _error = 'Choose a Word document (.docx). Older .doc files: open them in Word and Save As .docx.');
      return;
    }
    if (bytes.length > _maxDocxBytes) {
      setState(() => _error = 'The file must be 10 MB or smaller.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await _editor.importDocx(bytes);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (problem != null) {
        _error = 'Could not open $name: $problem';
      } else {
        _pendingFile = (name, bytes);
        _dirty = true;
      }
    });
    if (problem == null) {
      showMessage(context, '$name loaded. Check it, insert fields, then press Save Changes.');
    }
  }

  Future<void> _restoreFile() async {
    final ok = await confirm(context,
        title: 'Restore the uploaded file?',
        message: 'The template will be replaced with the original formatting of '
            '${_data!['fileName']}. Your edits are lost when you save.',
        action: 'Restore');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await _api.getBytes('$_path/file');
      final problem = await _editor.importDocx(bytes);
      if (!mounted) return;
      setState(() {
        if (problem != null) {
          _error = problem;
        } else {
          _dirty = true;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useBuiltIn() async {
    final ok = await confirm(context,
        title: 'Start from the built-in format?',
        message: 'The editor will show the built-in ${_type['name']} format. '
            'Nothing changes until you press Save Changes.',
        action: 'Load built-in');
    if (!ok) return;
    await _show(_data!['builtInHtml'] as String);
    if (mounted) setState(() => _dirty = true);
  }

  Future<void> _delete() async {
    final ok = await confirm(context,
        title: 'Delete this template?',
        message: '${_type['name']} will go back to its built-in format. '
            'Documents already prepared and saved are not changed.',
        action: 'Delete template',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await _api.delete(_path);
      if (!mounted) return;
      showMessage(context, 'Template deleted.');
      await _load();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _cancel() async {
    if (!_dirty) {
      context.go('/admin/templates');
      return;
    }
    setState(() => _pendingFile = null);
    await _show(_data!['html'] as String);
    if (!mounted) return;
    setState(() => _dirty = false);
    showMessage(context, 'Unsaved changes were discarded.');
  }

  Future<void> _back() async {
    if (_dirty &&
        !await confirm(context,
            title: 'Leave without saving?',
            message: 'Your unsaved changes to this template will be lost.',
            action: 'Leave',
            danger: true)) {
      return;
    }
    if (mounted) context.go('/admin/templates');
  }

  Future<void> _preview() async {
    final html = await _editor.getHtml();
    if (!mounted) return;
    await showDocumentPreview(context,
        html: html,
        title: '${_type['name']} template',
        subtitle: 'Fields print as blank lines. Prepare a request to fill them in.',
        mode: 'template',
        requiresPayment: _type['requiresPayment'] == true,
        feeAmount: _type['feeAmount'],
        unsaved: _dirty);
  }

  @override
  Widget build(BuildContext context) {
    final back = Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
          onPressed: _back, icon: const Icon(Icons.arrow_back), label: const Text('Back to templates')),
    );
    if (_data == null) {
      return AdminPage(children: [
        back,
        if (_loadError != null)
          SectionCard(
            child: Column(children: [
              KbAlert(
                  message: _loadError is ApiException
                      ? (_loadError as ApiException).message
                      : 'Could not load the template.'),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ]),
          )
        else
          const SkeletonList(),
      ]);
    }
    final source = _data!['source'] as String?;
    final hasFile = _data!['fileName'] != null;
    final height = (MediaQuery.sizeOf(context).height - 150).clamp(560.0, 1400.0);
    final outlined = OutlinedButton.styleFrom(minimumSize: const Size(0, 48));
    return AdminPage(children: [
      back,
      AdminPageHeader(title: '${_type['name']} Template', subtitle: 'Document Template Management'),
      Wrap(
        spacing: KbSpace.sm,
        runSpacing: KbSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusBadge(label: _sourceLabel(source), color: _sourceColor(source)),
          PaymentNote(_type['requiresPayment'] == true, amount: _type['feeAmount']),
          if (hasFile)
            Text('${_data!['fileName']} · ${_size(_data!['fileSize'])}',
                style: const TextStyle(fontSize: 13)),
          if (_data!['updatedAt'] != null)
            Text(
                'Saved ${formatDateTime(_data!['updatedAt'])}'
                '${_data!['updatedBy'] != null ? ' by ${_data!['updatedBy']}' : ''}',
                style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
          if (_pendingFile != null)
            StatusBadge(label: 'New file: ${_pendingFile!.$1} (not saved yet)', color: KbColors.warning),
          if (_dirty) const StatusBadge(label: 'Unsaved changes', color: KbColors.info),
        ],
      ),
      const SizedBox(height: KbSpace.md),
      if (_error != null) KbAlert(message: _error!),
      Wrap(spacing: KbSpace.sm, runSpacing: KbSpace.sm, children: [
        busyFilledButton(
            busy: _busy, onPressed: _dirty ? _save : null, icon: Icons.save_outlined, label: 'Save Changes'),
        OutlinedButton.icon(
            style: outlined,
            onPressed: _busy ? null : _cancel,
            icon: const Icon(Icons.close),
            label: const Text('Cancel')),
        OutlinedButton.icon(
            style: outlined,
            onPressed: _busy || !canEditDocuments ? null : _upload,
            icon: const Icon(Icons.upload_file),
            label: Text(hasFile || _pendingFile != null ? 'Replace Word File' : 'Upload Word File (.docx)')),
        if (hasFile)
          OutlinedButton.icon(
              style: outlined,
              onPressed: _busy || !canEditDocuments ? null : _restoreFile,
              icon: const Icon(Icons.history),
              label: const Text('Restore Uploaded File')),
        OutlinedButton.icon(
            style: outlined,
            onPressed: _busy || !canEditDocuments ? null : _useBuiltIn,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Use Built-in Format')),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _busy || !canEditDocuments ? null : _preview,
          icon: const Icon(Icons.visibility_outlined),
          label: const Text('Preview & Print'),
        ),
        if (source != 'builtin')
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: KbColors.error, minimumSize: const Size(0, 48)),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete Template'),
          ),
      ]),
      const SizedBox(height: KbSpace.sm),
      const Text(
        'Edit directly on the page. Use “+ Insert field” for details filled in from each request '
        '(Resident Name, Age, Address, Purpose, Date Issued…). In a Word file you can also type '
        'them as {{Resident Name}}.',
        style: TextStyle(color: KbColors.textMuted, fontSize: 13),
      ),
      const SizedBox(height: KbSpace.md),
      editorBox(height, DocEditor(controller: _editor)),
    ]);
  }
}
