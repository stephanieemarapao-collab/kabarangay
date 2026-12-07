import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import 'admin_shell.dart';
import 'common.dart';
import 'document_frame.dart';
import 'document_render.dart';

/// Prepare the document for one request: edit it on its template, save,
/// preview it as a real page, and print it.
class DocumentEditorPage extends ConsumerStatefulWidget {
  const DocumentEditorPage({super.key, required this.reference, this.openPreview = false});
  final String reference;

  /// Open the preview as soon as the document is loaded.
  final bool openPreview;

  @override
  ConsumerState<DocumentEditorPage> createState() => _DocumentEditorPageState();
}

/// Text fields of a document, grouped as they appear in the form.
const _textFields = <String, String>{
  'headerCountry': 'Line 1',
  'headerProvince': 'Line 2 (province)',
  'headerMunicipality': 'Line 3 (municipality)',
  'headerBarangay': 'Barangay name',
  'headerOffice': 'Office',
  'title': 'Document title',
  'salutation': 'Salutation',
  'controlNo': 'Control / reference no.',
  'residentName': 'Full name',
  'residentAddress': 'Address',
  'residentPurok': 'Purok',
  'residentAge': 'Age',
  'residentContact': 'Contact number',
  'emergencyContact': 'In case of emergency (name and number)',
  'body': 'Document content',
  'purpose': 'Purpose of issuance',
  'purposeText': 'Purpose statement',
  'issuedText': 'Issuance statement',
  'signatoryName': 'Signatory name',
  'signatoryTitle': 'Signatory position',
  'footerNote': 'Footer note',
};
const _dateFields = {
  'residentBirthDate': 'Date of birth',
  'issueDate': 'Date of issuance',
  'validUntil': 'Valid until',
};

class _DocumentEditorPageState extends ConsumerState<DocumentEditorPage> {
  Map<String, dynamic>? _data;
  Object? _loadError;

  final _ctrl = {for (final k in _textFields.keys) k: TextEditingController()};
  final _dates = <String, String>{};
  String _paper = 'letter';

  /// The last saved document (or the default, if never saved).
  Map<String, String> _saved = {};
  Map<String, String> _fieldErrors = {};
  String? _error;
  bool _busy = false;

  String _previewHtml = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    for (final c in _ctrl.values) {
      c.addListener(_changed);
    }
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  ApiClient get _api => ref.read(apiClientProvider);
  String get _path => '/api/admin/document-requests/${widget.reference}/document';
  String get _templateKey => _data?['templateKey'] as String? ?? 'certification';
  bool get _editable => _data?['editable'] == true;
  Map<String, dynamic> get _request => _data!['request'] as Map<String, dynamic>;

  static Map<String, String> _strings(Object? m) =>
      {for (final e in (m as Map).entries) e.key.toString(): '${e.value ?? ''}'};

  Future<void> _load() async {
    try {
      final d = await _api.get(_path);
      if (!mounted) return;
      setState(() {
        _data = d;
        _loadError = null;
      });
      _apply(_strings(d['content']), saved: true);
      if (widget.openPreview) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _preview());
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// Puts [content] into the form (and remembers it as saved if [saved]).
  void _apply(Map<String, String> content, {bool saved = false}) {
    if (saved) _saved = Map.of(content);
    for (final e in _ctrl.entries) {
      e.value.removeListener(_changed);
      e.value.text = content[e.key] ?? '';
      e.value.addListener(_changed);
    }
    _dates
      ..clear()
      ..addAll({for (final k in _dateFields.keys) k: content[k] ?? ''});
    _paper = paperOptions.containsKey(content['paperSize']) ? content['paperSize']! : 'letter';
    _fieldErrors = {};
    _error = null;
    _previewHtml = renderDocumentHtml(_templateKey, _current);
    setState(() {});
  }

  Map<String, String> get _current => {
        for (final k in _saved.keys) k: _saved[k]!,
        for (final e in _ctrl.entries) e.key: e.value.text,
        ..._dates,
        'paperSize': _paper,
      };

  bool get _dirty {
    final cur = _current;
    return cur.entries.any((e) => (_saved[e.key] ?? '') != e.value);
  }

  void _changed() {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _previewHtml = renderDocumentHtml(_templateKey, _current));
    });
  }

  Future<bool> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = {};
    });
    try {
      final d = await _api.put(_path, {'content': _current});
      if (!mounted) return false;
      setState(() => _data = d);
      _apply(_strings(d['content']), saved: true);
      showMessage(context, 'Document saved.');
      return true;
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _fieldErrors = e.fields;
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cancel() {
    if (_dirty) {
      _apply(_saved);
      showMessage(context, 'Unsaved changes were discarded.');
    } else {
      context.go('/admin/documents/${widget.reference}');
    }
  }

  Future<void> _reset() async {
    final ok = await confirm(context,
        title: 'Reset to default template?',
        message: 'All fields will be replaced with the default ${_data!['templateName']} '
            'filled in from this request. Your saved copy is kept until you press Save Changes.',
        action: 'Reset fields');
    if (!ok || !mounted) return;
    _apply(_strings(_data!['defaultContent']));
    _changed();
    showMessage(context, 'Default template loaded. Press Save Changes to keep it.');
  }

  Future<void> _back() async {
    if (_dirty &&
        !await confirm(context,
            title: 'Leave without saving?',
            message: 'Your unsaved changes to this document will be lost.',
            action: 'Leave',
            danger: true)) {
      return;
    }
    if (mounted) context.go('/admin/documents/${widget.reference}');
  }

  Future<void> _preview() async {
    if (_dirty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Save changes first?'),
          content: const Text(
              'The preview shows the last saved version of this document. '
              'Save your changes to see them in the preview.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Keep editing')),
            OutlinedButton(
                onPressed: () => Navigator.pop(c, 'saved'),
                child: const Text('Preview saved version')),
            FilledButton(
                onPressed: () => Navigator.pop(c, 'save'),
                child: const Text('Save and preview')),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice == 'save' && !await _save()) return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _PreviewDialog(
        reference: widget.reference,
        html: renderDocumentHtml(_templateKey, _saved),
        title: _saved['title'] ?? '',
        residentName: _saved['residentName'] ?? '',
        requiresPayment: _request['documentType']['requiresPayment'] == true,
        canPrint: _editable,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final backButton = Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
          onPressed: _back,
          icon: const Icon(Icons.arrow_back),
          label: const Text('Back to request')),
    );
    if (_data == null) {
      return AdminPage(children: [
        backButton,
        if (_loadError != null)
          SectionCard(
            child: Column(children: [
              KbAlert(
                  message: _loadError is ApiException
                      ? (_loadError as ApiException).message
                      : 'Could not load the document.'),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ]),
          )
        else
          const SkeletonList(),
      ]);
    }
    final req = _request;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 1250;
    final previewHeight = (MediaQuery.sizeOf(context).height - 140).clamp(520.0, 1100.0);

    final toolbar = Wrap(spacing: KbSpace.sm, runSpacing: KbSpace.sm, children: [
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: _editable && _dirty && !_busy ? _save : null,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.save_outlined),
        label: const Text('Save Changes'),
      ),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: _busy ? null : _cancel,
        icon: const Icon(Icons.close),
        label: const Text('Cancel'),
      ),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: _editable && !_busy ? _reset : null,
        icon: const Icon(Icons.restart_alt),
        label: const Text('Reset to Default Template'),
      ),
      FilledButton.tonalIcon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: _busy ? null : _preview,
        icon: const Icon(Icons.visibility_outlined),
        label: const Text('Preview Document'),
      ),
    ]);

    final form = _form();
    final live = SectionCard(
      title: 'Live Page View',
      subtitle: 'Updates as you type. Use Preview Document to see the saved page and print.',
      padding: const EdgeInsets.all(KbSpace.md),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KbSpace.radiusXs),
        child: SizedBox(
          height: previewHeight,
          child: DocumentFrame(html: _previewHtml),
        ),
      ),
    );

    return AdminPage(children: [
      backButton,
      AdminPageHeader(
        title: 'Prepare Document',
        subtitle: '${req['documentType']['name']} for ${req['resident']['fullName']} · '
            '${req['referenceNo']}',
      ),
      Wrap(
        spacing: KbSpace.sm,
        runSpacing: KbSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusBadge.document(DocumentRequestStatus.fromCode(req['status'] as String)),
          PaymentNote(req['documentType']['requiresPayment'] == true),
          StatusBadge(
            label: 'Template: ${_data!['templateName']}',
            color: KbColors.navy700,
          ),
          Text(
            _data!['customized'] == true
                ? 'Last saved ${formatDateTime(_data!['updatedAt'])}'
                    '${_data!['updatedBy'] != null ? ' by ${_data!['updatedBy']}' : ''}'
                : 'Not yet saved: showing the default template filled in from the request.',
            style: const TextStyle(color: KbColors.textMuted, fontSize: 13),
          ),
          if (_dirty)
            const StatusBadge(label: 'Unsaved changes', color: KbColors.info),
        ],
      ),
      const SizedBox(height: KbSpace.md),
      if (!_editable)
        const KbAlert(
          message: 'This request was rejected or cancelled, so its document can no '
              'longer be edited or printed.',
          color: KbColors.info,
          icon: Icons.info_outline,
        ),
      if (_error != null) KbAlert(message: _error!),
      toolbar,
      const SizedBox(height: KbSpace.lg),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 5, child: form),
          const SizedBox(width: KbSpace.lg),
          Expanded(flex: 6, child: live),
        ])
      else ...[
        form,
        const SizedBox(height: KbSpace.lg),
        if (canShowDocumentPages) live,
      ],
    ]);
  }

  Widget _text(String key, {int lines = 1, String? help}) => Padding(
        padding: const EdgeInsets.only(bottom: KbSpace.md),
        child: TextField(
          controller: _ctrl[key],
          enabled: _editable,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 8,
          decoration: InputDecoration(
            labelText: _textFields[key],
            helperText: help,
            helperMaxLines: 3,
            errorText: _fieldErrors[key],
            alignLabelWithHint: lines > 1,
          ),
        ),
      );

  Widget _date(String key, {bool clearable = false}) {
    final iso = _dates[key] ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: KbSpace.md),
      child: InkWell(
        onTap: !_editable
            ? null
            : () async {
                final initial = DateTime.tryParse(iso) ?? DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: initial,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                );
                if (picked == null) return;
                setState(() {
                  _dates[key] = '${picked.year.toString().padLeft(4, '0')}-'
                      '${picked.month.toString().padLeft(2, '0')}-'
                      '${picked.day.toString().padLeft(2, '0')}';
                  if (key == 'residentBirthDate') _ctrl['residentAge']!.text = _ageFrom(picked);
                });
                _changed();
              },
        child: InputDecorator(
          isEmpty: iso.isEmpty,
          decoration: InputDecoration(
            labelText: _dateFields[key],
            errorText: _fieldErrors[key],
            enabled: _editable,
            suffixIcon: clearable && iso.isNotEmpty && _editable
                ? IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      setState(() => _dates[key] = '');
                      _changed();
                    })
                : const Icon(Icons.calendar_today_outlined, size: 20),
          ),
          child: Text(iso.isEmpty ? '' : longDate(iso)),
        ),
      ),
    );
  }

  String _ageFrom(DateTime b) {
    final now = DateTime.now();
    var a = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) a--;
    return a < 0 ? '' : '$a';
  }

  Widget _group(String title, List<Widget> children, {String? subtitle}) => Padding(
        padding: const EdgeInsets.only(bottom: KbSpace.lg),
        child: SectionCard(title: title, subtitle: subtitle, child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        )),
      );

  Widget _form() {
    final isId = _templateKey == 'barangay_id';
    final placeholders = documentPlaceholders.keys.join('  ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _group('Document', [
        Padding(
          padding: const EdgeInsets.only(bottom: KbSpace.md),
          child: DropdownButtonFormField<String>(
            key: ValueKey(_paper),
            initialValue: _paper,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Paper size'),
            items: [
              for (final e in paperOptions.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value.$2)),
            ],
            onChanged: !_editable
                ? null
                : (v) {
                    setState(() => _paper = v ?? 'letter');
                    _changed();
                  },
          ),
        ),
        _text('title'),
        if (!isId) _text('salutation'),
        _text('controlNo'),
      ]),
      _group('Resident Information', [
        _text('residentName'),
        _text('residentAddress', lines: 2),
        _text('residentPurok'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _date('residentBirthDate', clearable: true)),
          const SizedBox(width: KbSpace.md),
          SizedBox(width: 110, child: _text('residentAge')),
        ]),
        if (isId) ...[_text('residentContact'), _text('emergencyContact')],
      ], subtitle: 'Taken from the resident’s profile. Changes here affect only this document.'),
      _group('Content', [
        _text('body',
            lines: isId ? 3 : 8,
            help: 'Leave a blank line between paragraphs. These are filled in for you: '
                '$placeholders'),
        _text('purpose'),
        _text('purposeText', lines: 3),
      ]),
      _group('Issuance and Signatory', [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _date('issueDate')),
          const SizedBox(width: KbSpace.md),
          Expanded(child: _date('validUntil', clearable: true)),
        ]),
        _text('issuedText', lines: 2),
        _text('signatoryName'),
        _text('signatoryTitle'),
        _text('footerNote', lines: 2),
      ]),
      _group('Official Header', [
        _text('headerCountry'),
        _text('headerProvince'),
        _text('headerMunicipality'),
        _text('headerBarangay'),
        _text('headerOffice'),
      ]),
    ]);
  }
}

/// The saved document shown as a real page, with Print.
class _PreviewDialog extends ConsumerStatefulWidget {
  const _PreviewDialog({
    required this.reference,
    required this.html,
    required this.title,
    required this.residentName,
    required this.requiresPayment,
    required this.canPrint,
  });

  final String reference;
  final String html;
  final String title;
  final String residentName;
  final bool requiresPayment;
  final bool canPrint;

  @override
  ConsumerState<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends ConsumerState<_PreviewDialog> {
  final _frame = DocumentFrameController();

  Future<void> _print() async {
    await _frame.print();
    // Record who printed it (activity log). Printing itself already happened.
    try {
      await ref
          .read(apiClientProvider)
          .post('/api/admin/document-requests/${widget.reference}/document/printed');
    } on ApiException catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return Dialog.fullscreen(
      backgroundColor: KbColors.background,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          color: KbColors.card,
          elevation: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: KbSpace.md, vertical: 10),
            child: Row(children: [
              TextButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.edit_outlined),
                label: Text(narrow ? 'Edit' : 'Back to Editing'),
              ),
              const SizedBox(width: KbSpace.sm),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Preview: ${widget.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  if (!narrow)
                    Text(widget.residentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                ]),
              ),
              if (!narrow) ...[
                PaymentNote(widget.requiresPayment),
                const SizedBox(width: KbSpace.md),
              ],
              if (widget.canPrint && canShowDocumentPages)
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _print,
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Print Document'),
                ),
            ]),
          ),
        ),
        Expanded(child: DocumentFrame(html: widget.html, controller: _frame)),
      ]),
    );
  }
}
