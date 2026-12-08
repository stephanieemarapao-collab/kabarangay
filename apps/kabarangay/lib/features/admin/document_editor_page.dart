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

/// Prepare the document for one request: its type's template filled in with
/// the resident's details, edited as a page, previewed and printed.
class DocumentEditorPage extends ConsumerStatefulWidget {
  const DocumentEditorPage({super.key, required this.reference, this.openPreview = false});
  final String reference;

  /// Open the preview as soon as the document is loaded.
  final bool openPreview;

  @override
  ConsumerState<DocumentEditorPage> createState() => _DocumentEditorPageState();
}

class _DocumentEditorPageState extends ConsumerState<DocumentEditorPage> {
  final _editor = DocEditorController();
  Map<String, dynamic>? _data;
  Object? _loadError;
  bool _dirty = false;
  bool _busy = false;
  String? _error;

  ApiClient get _api => ref.read(apiClientProvider);
  String get _path => '/api/admin/document-requests/${widget.reference}/document';
  bool get _editable => _data?['editable'] == true;
  Map<String, dynamic> get _request => _data!['request'] as Map<String, dynamic>;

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
      });
      await _editor.load(html: d['html'] as String, readOnly: d['editable'] != true);
      if (widget.openPreview && mounted) await _preview();
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  Future<bool> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final html = await _editor.getHtml();
      final d = await _api.put(_path, {'html': html});
      if (!mounted) return false;
      setState(() {
        _data = d;
        _dirty = false;
      });
      showMessage(context, 'Document saved.');
      return true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (!_dirty) {
      context.go('/admin/documents/${widget.reference}');
      return;
    }
    await _editor.load(html: _data!['html'] as String);
    if (!mounted) return;
    setState(() => _dirty = false);
    showMessage(context, 'Unsaved changes were discarded.');
  }

  Future<void> _reset() async {
    final ok = await confirm(context,
        title: 'Reset to the template?',
        message: 'The document will be generated again from the ${_request['documentType']['name']} '
            'template with this resident\'s details. Your saved copy is kept until you press Save Changes.',
        action: 'Reset');
    if (!ok) return;
    await _editor.load(html: _data!['generatedHtml'] as String);
    if (!mounted) return;
    setState(() => _dirty = true);
    showMessage(context, 'Template loaded. Press Save Changes to keep it.');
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
    final html = await _editor.getHtml();
    if (!mounted) return;
    await showDocumentPreview(
      context,
      html: html,
      title: '${_request['documentType']['name']}',
      subtitle: '${_request['resident']['fullName']} · ${_request['referenceNo']}',
      requiresPayment: _request['documentType']['requiresPayment'] == true,
      feeAmount: _request['documentType']['feeAmount'],
      canPrint: _editable,
      unsaved: _dirty,
      onPrinted: () async {
        try {
          await _api.post('$_path/printed');
        } on ApiException catch (_) {}
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final back = Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
          onPressed: _back, icon: const Icon(Icons.arrow_back), label: const Text('Back to request')),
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
                      : 'Could not load the document.'),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ]),
          )
        else
          const SkeletonList(),
      ]);
    }
    final req = _request;
    final source = switch (_data!['templateSource']) {
      'upload' => 'uploaded Word template',
      'custom' => 'customized template',
      _ => 'built-in template',
    };
    final height = (MediaQuery.sizeOf(context).height - 150).clamp(560.0, 1400.0);
    return AdminPage(children: [
      back,
      AdminPageHeader(
        title: 'Prepare Document',
        subtitle: '${req['documentType']['name']} for ${req['resident']['fullName']} · ${req['referenceNo']}',
      ),
      Wrap(
        spacing: KbSpace.sm,
        runSpacing: KbSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusBadge.document(DocumentRequestStatus.fromCode(req['status'] as String)),
          PaymentNote(req['documentType']['requiresPayment'] == true, amount: req['documentType']['feeAmount']),
          Text(
            _data!['customized'] == true
                ? 'Last saved ${formatDateTime(_data!['updatedAt'])}'
                    '${_data!['updatedBy'] != null ? ' by ${_data!['updatedBy']}' : ''}'
                : 'Not yet saved: generated from the $source with the resident\'s details.',
            style: const TextStyle(color: KbColors.textMuted, fontSize: 13),
          ),
          if (_dirty) const StatusBadge(label: 'Unsaved changes', color: KbColors.info),
        ],
      ),
      const SizedBox(height: KbSpace.md),
      if (!_editable)
        const KbAlert(
          message: 'This request was rejected or cancelled, so its document can no longer be edited or printed.',
          color: KbColors.info,
          icon: Icons.info_outline,
        ),
      if (_error != null) KbAlert(message: _error!),
      Wrap(spacing: KbSpace.sm, runSpacing: KbSpace.sm, children: [
        busyFilledButton(
            busy: _busy,
            onPressed: _editable && _dirty ? _save : null,
            icon: Icons.save_outlined,
            label: 'Save Changes'),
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
          label: const Text('Reset to Template'),
        ),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _busy || !canEditDocuments ? null : _preview,
          icon: const Icon(Icons.visibility_outlined),
          label: const Text('Preview & Print'),
        ),
      ]),
      const SizedBox(height: KbSpace.sm),
      const Text(
        'Click anywhere on the page to edit it. Use the toolbar for headings, fonts, spacing and signatures. '
        'Change the request status from the request page.',
        style: TextStyle(color: KbColors.textMuted, fontSize: 13),
      ),
      const SizedBox(height: KbSpace.md),
      editorBox(height, DocEditor(controller: _editor)),
    ]);
  }
}

/// Bordered box that holds the editor frame.
Widget editorBox(double height, Widget child) => Container(
      height: height,
      decoration: BoxDecoration(
        border: Border.all(color: KbColors.border),
        borderRadius: BorderRadius.circular(KbSpace.radiusSm),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );

/// Filled button with a spinner while [busy] (sized to its label).
Widget busyFilledButton({
  required bool busy,
  required VoidCallback? onPressed,
  required IconData icon,
  required String label,
}) =>
    FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      onPressed: busy ? null : onPressed,
      icon: busy
          ? const SizedBox(
              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : Icon(icon),
      label: Text(label),
    );

/// Full-screen preview of a document page, with Print.
Future<void> showDocumentPreview(
  BuildContext context, {
  required String html,
  required String title,
  String? subtitle,
  String mode = 'document',
  bool? requiresPayment,
  Object? feeAmount,
  bool canPrint = true,
  bool unsaved = false,
  Future<void> Function()? onPrinted,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _PreviewDialog(
        html: html,
        title: title,
        subtitle: subtitle,
        mode: mode,
        requiresPayment: requiresPayment,
        feeAmount: feeAmount,
        canPrint: canPrint,
        unsaved: unsaved,
        onPrinted: onPrinted,
      ),
    );

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({
    required this.html,
    required this.title,
    required this.subtitle,
    required this.mode,
    required this.requiresPayment,
    required this.feeAmount,
    required this.canPrint,
    required this.unsaved,
    required this.onPrinted,
  });

  final String html;
  final String title;
  final String? subtitle;
  final String mode;
  final bool? requiresPayment;
  final Object? feeAmount;
  final bool canPrint;
  final bool unsaved;
  final Future<void> Function()? onPrinted;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  final _frame = DocEditorController();

  @override
  void initState() {
    super.initState();
    _frame.load(html: widget.html, mode: widget.mode, readOnly: true);
  }

  Future<void> _print() async {
    _frame.print();
    await widget.onPrinted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 760;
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
                  if (!narrow && (widget.subtitle != null || widget.unsaved))
                    Text(
                        [
                          ?widget.subtitle,
                          if (widget.unsaved) 'Includes unsaved changes',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                ]),
              ),
              if (!narrow && widget.requiresPayment != null) ...[
                PaymentNote(widget.requiresPayment!, amount: widget.feeAmount),
                const SizedBox(width: KbSpace.md),
              ],
              if (widget.canPrint && canEditDocuments)
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _print,
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Print Document'),
                ),
            ]),
          ),
        ),
        Expanded(child: DocEditor(controller: _frame)),
      ]),
    );
  }
}
