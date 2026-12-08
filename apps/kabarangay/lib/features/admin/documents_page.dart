import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../auth/form_bits.dart';
import 'admin_shell.dart';
import 'common.dart';
import 'document_frame.dart';

/// Width of the Payment column: fits "Payment Required · ₱20.00".
const double _paymentColumn = 200;

/// Document Requests: incoming requests, plus the list of available documents.
class DocumentsPage extends ConsumerStatefulWidget {
  const DocumentsPage({super.key});

  @override
  ConsumerState<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends ConsumerState<DocumentsPage> {
  String _q = '';
  String? _status;
  int _page = 1;
  int _typesVersion = 0;
  static const _size = 20;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final query = qs({'q': _q, 'status': _status, 'page': _page, 'pageSize': _size});
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'Document Requests',
          subtitle: 'Prepare requested documents for in-person pickup at the barangay hall.'),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: KbSpace.md, runSpacing: KbSpace.md, children: [
            SearchBox(
                hint: 'Search reference or resident',
                onChanged: (v) => setState(() {
                      _q = v;
                      _page = 1;
                    })),
            FilterDropdown(
              label: 'Status',
              value: _status,
              options: {for (final s in DocumentRequestStatus.workflow) s.code: s.label},
              onChanged: (v) => setState(() {
                _status = v;
                _page = 1;
              }),
            ),
          ]),
          const SizedBox(height: KbSpace.lg),
          Loader<Map<String, dynamic>>(
            key: ValueKey(query),
            load: () => api.get('/api/admin/document-requests$query'),
            builder: (context, data, reload) {
              final items = (data['items'] as List).cast<Map<String, dynamic>>();
              final total = data['total'] as int;
              if (items.isEmpty) {
                return const EmptyState(
                    icon: Icons.description_outlined,
                    message: 'No document requests match these filters.');
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('$total request${total == 1 ? '' : 's'}',
                    style: const TextStyle(color: KbColors.textMuted)),
                const SizedBox(height: KbSpace.sm),
                HeaderRow(children: [
                  const Expanded(flex: 3, child: Text('DOCUMENT')),
                  if (wide) const Expanded(flex: 2, child: Text('RESIDENT')),
                  if (wide) const Expanded(flex: 2, child: Text('PURPOSE')),
                  if (wide) const SizedBox(width: 120, child: Text('REQUESTED')),
                  const SizedBox(width: _paymentColumn, child: Text('PAYMENT')),
                  const SizedBox(width: 140, child: Text('STATUS')),
                  const SizedBox(width: 48),
                ]),
                for (final d in items)
                  ListRow(
                    onTap: () => context.go('/admin/documents/${d['referenceNo']}'),
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${d['documentType']['name']}',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              '${d['referenceNo']} · ${formatDate(d['createdAt'])}'
                              '${wide ? '' : ' · ${d['resident']['fullName']}'}',
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                        ]),
                      ),
                      if (wide)
                        Expanded(
                          flex: 2,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${d['resident']['fullName']}'),
                            Text('${d['resident']['purok'] ?? ''}',
                                style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                          ]),
                        ),
                      if (wide)
                        Expanded(
                            flex: 2,
                            child: Text('${d['purpose']}',
                                maxLines: 2, overflow: TextOverflow.ellipsis)),
                      if (wide)
                        SizedBox(width: 120, child: Text(formatDate(d['createdAt']))),
                      SizedBox(
                        width: _paymentColumn,
                        // A long fee shrinks the badge instead of covering Status.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: PaymentNote(d['documentType']['requiresPayment'] == true, amount: d['documentType']['feeAmount']),
                        ),
                      ),
                      SizedBox(
                        width: 140,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: StatusBadge.document(
                              DocumentRequestStatus.fromCode(d['status'] as String)),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        child: _canPrepare(d['status'])
                            ? IconButton(
                                tooltip: 'Edit Document',
                                icon: const Icon(Icons.edit_document, color: KbColors.teal700),
                                onPressed: () => context
                                    .go('/admin/documents/${d['referenceNo']}/document'),
                              )
                            : null,
                      ),
                    ],
                  ),
                Pager(
                    page: _page,
                    hasMore: _page * _size < total,
                    onChanged: (p) => setState(() => _page = p)),
              ]);
            },
          ),
        ]),
      ),
      const SizedBox(height: KbSpace.lg),
      SectionCard(
        title: 'Available Documents',
        action: FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () async {
            if (await _editType(context, api, null)) setState(() => _typesVersion++);
          },
          icon: const Icon(Icons.add),
          label: const Text('Add document'),
        ),
        child: Loader<Map<String, dynamic>>(
          key: ValueKey(_typesVersion),
          load: () => api.get('/api/admin/document-types'),
          builder: (context, data, reload) {
            final items = (data['items'] as List).cast<Map<String, dynamic>>();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text(
                'These are the documents residents can request. '
                'The current list is demonstration data; confirm it with the barangay.',
                style: TextStyle(color: KbColors.textMuted),
              ),
              const SizedBox(height: KbSpace.sm),
              for (final t in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${t['name']}',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: t['isActive'] == true ? null : KbColors.textMuted)),
                  subtitle: Text([
                    t['description'],
                    t['feeNote'],
                    switch (t['templateSource']) {
                      'upload' => 'Template: ${t['templateFile'] ?? 'Word file'}',
                      'custom' => 'Template: customized',
                      _ => 'Template: built-in format',
                    },
                  ].whereType<String>().where((x) => x.trim().isNotEmpty).join(' · ')),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    PaymentNote(t['requiresPayment'] == true, amount: t['feeAmount']),
                    const SizedBox(width: KbSpace.sm),
                    if (t['isActive'] != true)
                      const StatusBadge(label: 'Hidden', color: KbColors.textMuted),
                    IconButton(
                      tooltip: 'Template: upload, edit, preview and print',
                      icon: const Icon(Icons.article_outlined),
                      onPressed: () => context.go('/admin/templates/${t['id']}'),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        if (await _editType(context, api, t)) setState(() => _typesVersion++);
                      },
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ),
    ]);
  }

  /// Add/edit dialog for a document type. Returns true when saved. A Word
  /// file chosen here opens in the template editor after saving, to edit,
  /// preview and print it.
  Future<bool> _editType(BuildContext context, ApiClient api, Map<String, dynamic>? t) async {
    final name = TextEditingController(text: t?['name'] as String?);
    final desc = TextEditingController(text: t?['description'] as String?);
    final req = TextEditingController(text: t?['requirements'] as String?);
    final note = TextEditingController(text: t?['feeNote'] as String?);
    final fee = TextEditingController(text: feeAmountOf(t?['feeAmount'])?.toStringAsFixed(2));
    var active = t?['isActive'] as bool? ?? true;
    var paid = t?['requiresPayment'] as bool? ?? false;
    (String, Uint8List)? file;
    String? error;
    String? feeError;
    String? fileError;
    final saved = await showDialog<int>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text(t == null ? 'Add document' : 'Edit document'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) KbAlert(message: error!),
                    TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
                    const SizedBox(height: 12),
                    TextField(
                        controller: desc,
                        maxLines: 2,
                        decoration: const InputDecoration(labelText: 'Description')),
                    const SizedBox(height: 12),
                    TextField(
                        controller: req,
                        decoration: const InputDecoration(labelText: 'What to bring on pickup')),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: paid,
                      onChanged: (v) => setD(() => paid = v),
                      title: const Text('Payment required'),
                      subtitle: const Text(
                          'Shown as a note only. Residents pay in person at the barangay office.'),
                    ),
                    if (paid) ...[
                      TextField(
                        controller: fee,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setD(() => feeError = null),
                        decoration: InputDecoration(
                          labelText: 'Fee amount',
                          prefixText: '₱ ',
                          hintText: 'e.g. 50.00',
                          helperText: 'Residents see: '
                              '${feeNoteFor(requiresPayment: true, amount: parseFeeAmount(fee.text))}',
                          helperMaxLines: 2,
                          errorText: feeError,
                          errorMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                        controller: note,
                        decoration: const InputDecoration(
                            labelText: 'Other fee note (optional)',
                            hintText: 'e.g. Free for senior citizens')),
                    const SizedBox(height: KbSpace.md),
                    _TemplateFilePicker(
                      current: t,
                      file: file,
                      error: fileError,
                      onPicked: (f, problem) => setD(() {
                        file = f;
                        fileError = problem;
                      }),
                    ),
                    if (t != null)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: active,
                        onChanged: (v) => setD(() => active = v),
                        title: const Text('Residents can request this'),
                      ),
                  ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () async {
                final problem = paid ? validateFeeAmount(fee.text) : null;
                if (problem != null) {
                  setD(() => feeError = problem);
                  return;
                }
                final body = {
                  'name': name.text,
                  'description': desc.text,
                  'requirements': req.text,
                  'feeNote': note.text,
                  'isActive': active,
                  'requiresPayment': paid,
                  'feeAmount': paid ? parseFeeAmount(fee.text) : null,
                };
                try {
                  final r = t == null
                      ? await api.post('/api/admin/document-types', body)
                      : await api.patch('/api/admin/document-types/${t['id']}', body);
                  if (c.mounted) Navigator.pop(c, (r['item'] as Map)['id'] as int);
                } on ApiException catch (e) {
                  setD(() {
                    feeError = e.fields['feeAmount'];
                    error = e.fields['name'] ?? (feeError == null ? e.message : null);
                  });
                }
              },
              child: Text(file == null ? 'Save' : 'Save and Open Template'),
            ),
          ],
        ),
      ),
    );
    for (final ctrl in [name, desc, req, note, fee]) {
      ctrl.dispose();
    }
    if (saved == null) return false;
    if (file != null && context.mounted) {
      // The template editor turns the file into an editable page.
      context.go('/admin/templates/$saved', extra: file);
    }
    return true;
  }
}

/// The Word file (template) of a document type, chosen in the Add/Edit dialog.
class _TemplateFilePicker extends StatelessWidget {
  const _TemplateFilePicker({
    required this.current,
    required this.file,
    required this.error,
    required this.onPicked,
  });

  final Map<String, dynamic>? current;
  final (String, Uint8List)? file;
  final String? error;
  final void Function((String, Uint8List)? file, String? error) onPicked;

  static const _maxBytes = 10 * 1024 * 1024;

  Future<void> _pick() async {
    final picked = await pickDocxFile();
    if (picked == null) return;
    final (name, bytes) = picked;
    if (!name.toLowerCase().endsWith('.docx')) {
      onPicked(null, 'Choose a Word document (.docx). Older .doc files: open them in Word and Save As .docx.');
    } else if (bytes.length > _maxBytes) {
      onPicked(null, 'The file must be 10 MB or smaller.');
    } else {
      onPicked(picked, null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = switch (current?['templateSource']) {
      null => null,
      'upload' => 'Current file: ${current?['templateFile'] ?? 'Word file'}',
      'custom' => 'Current template: customized format',
      _ => 'Current template: built-in format',
    };
    return Container(
      padding: const EdgeInsets.all(KbSpace.md),
      decoration: BoxDecoration(
        border: Border.all(color: KbColors.border),
        borderRadius: BorderRadius.circular(KbSpace.radiusSm),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Document file (Word .docx)', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          canEditDocuments
              ? 'Optional. The barangay\'s own format for this document. After saving, it opens in the '
                  'template editor, where you can edit, preview and print it.'
              : 'Open KaBarangay on the website to upload the document file.',
          style: const TextStyle(color: KbColors.textMuted, fontSize: 13),
        ),
        if (existing != null) ...[
          const SizedBox(height: 4),
          Text(existing, style: const TextStyle(fontSize: 13)),
        ],
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error!, style: const TextStyle(color: KbColors.error, fontSize: 13)),
        ],
        if (canEditDocuments) ...[
          const SizedBox(height: KbSpace.sm),
          Wrap(
            spacing: KbSpace.sm,
            runSpacing: KbSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(file == null ? 'Choose Word file' : 'Choose another file'),
              ),
              if (file != null) ...[
                Text(file!.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close),
                  onPressed: () => onPicked(null, null),
                ),
              ],
            ],
          ),
        ],
      ]),
    );
  }
}

/// One document request: details, status update and history.
class DocumentDetailPage extends ConsumerStatefulWidget {
  const DocumentDetailPage({super.key, required this.reference});
  final String reference;

  @override
  ConsumerState<DocumentDetailPage> createState() => _DocumentDetailPageState();
}

class _DocumentDetailPageState extends ConsumerState<DocumentDetailPage> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return AdminPage(children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: () => context.go('/admin/documents'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back to document requests')),
      ),
      Loader<Map<String, dynamic>>(
        key: ValueKey(_version),
        load: () async =>
            (await api.get('/api/admin/document-requests/${widget.reference}'))['request']
                as Map<String, dynamic>,
        builder: (context, d, reload) {
          final status = DocumentRequestStatus.fromCode(d['status'] as String);
          final resident = d['resident'] as Map<String, dynamic>;
          final extra = (d['details'] as Map?)?.cast<String, dynamic>() ?? const {};
          final details = SectionCard(
            title: 'Request Details',
            child: Column(children: [
              InfoRow('Document', d['documentType']['name'] as String?),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  SizedBox(
                    width: MediaQuery.sizeOf(context).width < 400 ? 112 : 150,
                    child: const Text('Payment',
                        style: TextStyle(color: KbColors.textMuted, fontSize: 14)),
                  ),
                  PaymentNote(d['documentType']['requiresPayment'] == true, amount: d['documentType']['feeAmount']),
                ]),
              ),
              InfoRow('Purpose', d['purpose'] as String?),
              for (final e in extra.entries) InfoRow(e.key, '${e.value}'),
              InfoRow('Requested', formatDateTime(d['createdAt'])),
              if (d['readyAt'] != null) InfoRow('Ready since', formatDateTime(d['readyAt'])),
              if (d['claimedAt'] != null) InfoRow('Claimed', formatDateTime(d['claimedAt'])),
            ]),
          );
          final residentCard = SectionCard(
            title: 'Resident',
            child: Column(children: [
              InfoRow('Name', resident['fullName'] as String?),
              InfoRow('Purok', resident['purok'] as String?),
              InfoRow('Contact number', formatMobile(resident['mobileNumber'])),
            ]),
          );
          final update = Column(children: [
            _PreparedDocumentCard(request: d),
            const SizedBox(height: KbSpace.lg),
            _DocumentUpdateCard(request: d, onUpdated: () => setState(() => _version++)),
          ]);
          final history = SectionCard(
            title: 'Status History',
            child: StatusTimeline(
              history: d['history'] as List,
              labelOf: (code) => DocumentRequestStatus.fromCode(code).label,
            ),
          );
          final wide = MediaQuery.sizeOf(context).width >= 1100;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KbSpace.md,
              children: [
                Text('${d['referenceNo']}', style: Theme.of(context).textTheme.headlineMedium),
                StatusBadge.document(status),
              ],
            ),
            const SizedBox(height: KbSpace.lg),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    flex: 3,
                    child: Column(children: [details, const SizedBox(height: KbSpace.lg), history])),
                const SizedBox(width: KbSpace.lg),
                Expanded(
                    flex: 2,
                    child: Column(children: [update, const SizedBox(height: KbSpace.lg), residentCard])),
              ])
            else ...[
              update,
              const SizedBox(height: KbSpace.lg),
              details,
              const SizedBox(height: KbSpace.lg),
              residentCard,
              const SizedBox(height: KbSpace.lg),
              history,
            ],
          ]);
        },
      ),
    ]);
  }
}

class _DocumentUpdateCard extends ConsumerStatefulWidget {
  const _DocumentUpdateCard({required this.request, required this.onUpdated});
  final Map<String, dynamic> request;
  final VoidCallback onUpdated;

  @override
  ConsumerState<_DocumentUpdateCard> createState() => _DocumentUpdateCardState();
}

class _DocumentUpdateCardState extends ConsumerState<_DocumentUpdateCard> {
  DocumentRequestStatus? _next;
  final _remarks = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_next == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).patch(
          '/api/admin/document-requests/${widget.request['referenceNo']}/status', {
        'status': _next!.code,
        if (_remarks.text.trim().isNotEmpty) 'remarks': _remarks.text.trim(),
      });
      if (!mounted) return;
      showMessage(context, 'Status updated to ${_next!.label}. The resident was notified.');
      widget.onUpdated();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.fields['remarks'] ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = DocumentRequestStatus.fromCode(widget.request['status'] as String);
    final options = current.next;
    return SectionCard(
      title: 'Update Status',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(current.explanation, style: const TextStyle(color: KbColors.textMuted)),
        const SizedBox(height: KbSpace.md),
        if (options.isEmpty)
          const KbAlert(
              message: 'This request is finished. No further status changes are possible.',
              color: KbColors.info,
              icon: Icons.info_outline)
        else ...[
          if (_error != null) KbAlert(message: _error!),
          DropdownButtonFormField<DocumentRequestStatus>(
            initialValue: _next,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'New status'),
            items: [for (final s in options) DropdownMenuItem(value: s, child: Text(s.label))],
            onChanged: (v) => setState(() => _next = v),
          ),
          const FieldLabel('Remarks to the resident'),
          TextField(
            controller: _remarks,
            minLines: 2,
            maxLines: 4,
            maxLength: 1000,
            decoration: InputDecoration(
              hintText: _next == DocumentRequestStatus.rejected
                  ? 'Required: explain why'
                  : 'Optional, e.g. "Please bring a valid ID."',
            ),
          ),
          if (_next == DocumentRequestStatus.readyForPickup)
            const Padding(
              padding: EdgeInsets.only(bottom: KbSpace.sm),
              child: Text(
                'The resident will see: “Your requested document is ready for pickup. '
                'Please visit the Barangay Office to claim your document.”',
                style: TextStyle(color: KbColors.textMuted, fontSize: 13),
              ),
            ),
          BusyButton(
            busy: _busy,
            onPressed: _next == null ? null : _save,
            icon: Icons.check,
            label: _next == null ? 'Choose a status' : 'Update to ${_next!.label}',
          ),
        ],
      ]),
    );
  }
}

bool _canPrepare(Object? status) =>
    status != DocumentRequestStatus.rejected.code &&
    status != DocumentRequestStatus.cancelled.code;

/// Edit / preview the document prepared for this request.
class _PreparedDocumentCard extends StatelessWidget {
  const _PreparedDocumentCard({required this.request});
  final Map<String, dynamic> request;

  @override
  Widget build(BuildContext context) {
    final ref = request['referenceNo'];
    final ok = _canPrepare(request['status']);
    return SectionCard(
      title: 'Prepared Document',
      icon: Icons.description_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          ok
              ? 'The ${request['documentType']['name']} is generated from its template '
                  '(Document Templates) with this resident\'s details. Edit it if needed, '
                  'then preview and print.'
              : 'This request was ${DocumentRequestStatus.fromCode(request['status'] as String).label.toLowerCase()}, '
                  'so no document is prepared.',
          style: const TextStyle(color: KbColors.textMuted),
        ),
        const SizedBox(height: KbSpace.md),
        Wrap(spacing: KbSpace.sm, runSpacing: KbSpace.sm, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: ok ? () => context.go('/admin/documents/$ref/document') : null,
            icon: const Icon(Icons.edit_document),
            label: const Text('Edit Document'),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: ok ? () => context.go('/admin/documents/$ref/document?preview=1') : null,
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Preview & Print'),
          ),
        ]),
      ]),
    );
  }
}
