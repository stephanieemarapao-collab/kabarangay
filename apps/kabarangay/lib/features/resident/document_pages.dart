import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../admin/common.dart' show StatusTimeline;
import '../auth/form_bits.dart';
import 'concern_pages.dart' show showSubmitted;
import 'resident_widgets.dart';

/// My Document Requests tab.
class MyDocumentsPage extends ConsumerStatefulWidget {
  const MyDocumentsPage({super.key});

  @override
  ConsumerState<MyDocumentsPage> createState() => _MyDocumentsPageState();
}

class _MyDocumentsPageState extends ConsumerState<MyDocumentsPage> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KbColors.info,
        foregroundColor: Colors.white,
        onPressed: () async {
          await context.push('/documents/new');
          if (mounted) setState(() => _version++);
        },
        icon: const Icon(Icons.add),
        label: const Text('Request a Document'),
      ),
      body: ResidentBody(
        onRefresh: () async => setState(() => _version++),
        children: [
          Text(
            'My Document Requests',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          const Text(
            'Documents are printed and signed at the barangay hall. You will be told when '
            'yours is ready to claim. Any fee is paid upon pickup.',
            style: TextStyle(color: KbColors.textMuted),
          ),
          const SizedBox(height: KbSpace.md),
          Loader<Map<String, dynamic>>(
            key: ValueKey(_version),
            load: () => api.get('/api/document-requests?pageSize=50'),
            builder: (context, data, reload) {
              final items = (data['items'] as List)
                  .cast<Map<String, dynamic>>();
              if (items.isEmpty) {
                return const Card(
                  child: EmptyState(
                    icon: Icons.description_outlined,
                    message: 'You have not requested any documents yet.',
                  ),
                );
              }
              return Column(
                children: [
                  for (final d in items)
                    TapCard(
                      onTap: () async {
                        await context.push('/documents/${d['referenceNo']}');
                        if (mounted) setState(() => _version++);
                      },
                      color: d['status'] == 'ready_for_pickup'
                          ? const Color(0xFFECFDF5)
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${d['documentType']['name']}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              StatusBadge.document(
                                DocumentRequestStatus.fromCode(
                                  d['status'] as String,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${d['referenceNo']} · ${formatDate(d['createdAt'])}',
                            style: const TextStyle(
                              color: KbColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                          if (d['status'] == 'ready_for_pickup')
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'Ready! Claim it at the barangay hall.',
                                style: TextStyle(
                                  color: KbColors.success,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 72),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Request a Document: pick a document, give the purpose, submit.
class RequestDocumentPage extends ConsumerStatefulWidget {
  const RequestDocumentPage({super.key});

  @override
  ConsumerState<RequestDocumentPage> createState() =>
      _RequestDocumentPageState();
}

class _RequestDocumentPageState extends ConsumerState<RequestDocumentPage> {
  final _form = GlobalKey<FormState>();
  final _purpose = TextEditingController();
  final _notes = TextEditingController();
  Map<String, dynamic>? _type;
  bool _busy = false;
  String? _error;
  Map<String, String> _fields = {};

  @override
  void dispose() {
    _purpose.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _fields = {};
    });
    if (_type == null) {
      setState(() => _error = 'Please choose a document.');
      return;
    }
    if (!_form.currentState!.validate()) return;
    final ok = await confirm(
      context,
      title: 'Send this request?',
      message:
          '${_type!['name']}\nPurpose: ${_purpose.text.trim()}\n\n'
          'You will claim it in person at the barangay hall.',
      action: 'Send request',
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(apiClientProvider).post(
        '/api/document-requests',
        {
          'documentTypeId': _type!['id'],
          'purpose': _purpose.text.trim(),
          if (_notes.text.trim().isNotEmpty)
            'details': {'Notes': _notes.text.trim()},
        },
      );
      final ref0 = r['request']['referenceNo'] as String;
      ref.invalidate(unreadNotificationsProvider);
      if (!mounted) return;
      await showSubmitted(
        context,
        title: 'Request sent',
        reference: ref0,
        message: 'You will get a notification when your document is ready for pickup.',
      );
      if (mounted) context.pushReplacement('/documents/$ref0');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.fields['documentTypeId'] ?? e.message;
        _fields = e.fields;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      appBar: residentAppBar('Request a Document'),
      body: Form(
        key: _form,
        child: ResidentBody(
          children: [
            if (_error != null) KbAlert(message: _error!),
            const Text(
              '1. Choose the document you need',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Loader<Map<String, dynamic>>(
              load: () => api.get('/api/document-types'),
              builder: (context, data, reload) {
                final types = (data['items'] as List)
                    .cast<Map<String, dynamic>>();
                if (types.isEmpty) {
                  return const Card(
                    child: EmptyState(
                      icon: Icons.description_outlined,
                      message: 'No documents are available for online request right now.',
                    ),
                  );
                }
                return RadioGroup<int>(
                  groupValue: _type?['id'] as int?,
                  onChanged: (id) => setState(
                    () => _type = types.firstWhere((t) => t['id'] == id),
                  ),
                  child: Column(
                    children: [
                      for (final t in types)
                        Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(KbSpace.radius),
                            side: BorderSide(
                              color: _type?['id'] == t['id']
                                  ? KbColors.teal600
                                  : KbColors.border,
                              width: _type?['id'] == t['id'] ? 2 : 1,
                            ),
                          ),
                          child: RadioListTile<int>(
                            value: t['id'] as int,
                            title: Text(
                              '${t['name']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              [
                                t['description'],
                                t['requirements'],
                                t['feeNote'],
                              ].whereType<String>().join('\n'),
                            ),
                            isThreeLine: true,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: KbSpace.md),
            const Text(
              '2. Tell us why you need it',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const FieldLabel('Purpose'),
            TextFormField(
              controller: _purpose,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) =>
                  Validators.lengthBetween(v, 3, 300, 'Purpose') ??
                  _fields['purpose'],
              decoration: const InputDecoration(
                hintText: 'e.g. Job application, scholarship',
              ),
            ),
            const FieldLabel('Notes for the secretary (optional)'),
            TextFormField(
              controller: _notes,
              maxLength: 300,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'e.g. Needed by Friday',
              ),
            ),
            const SizedBox(height: KbSpace.sm),
            const KbAlert(
              message:
                  'Online requests only track your request. The document is printed, '
                  'signed and claimed in person. Bring a valid ID. Fees, if any, are paid at the hall.',
              color: KbColors.info,
              icon: Icons.info_outline,
            ),
            const SizedBox(height: KbSpace.md),
            BusyButton(
              busy: _busy,
              onPressed: _submit,
              icon: Icons.send,
              label: 'Send Request',
            ),
          ],
        ),
      ),
    );
  }
}

/// Document request details and tracking.
class DocumentTrackingPage extends ConsumerWidget {
  const DocumentTrackingPage({super.key, required this.reference});
  final String reference;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      appBar: residentAppBar(reference),
      body: Loader<Map<String, dynamic>>(
        load: () async =>
            (await api.get('/api/document-requests/$reference'))['request']
                as Map<String, dynamic>,
        builder: (context, d, reload) {
          final status = DocumentRequestStatus.fromCode(d['status'] as String);
          final pickup = d['pickup'] as Map<String, dynamic>?;
          final extra =
              (d['details'] as Map?)?.cast<String, dynamic>() ?? const {};
          return ResidentBody(
            onRefresh: () async => reload(),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(KbSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${d['documentType']['name']}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          StatusBadge.document(status),
                        ],
                      ),
                      const SizedBox(height: KbSpace.md),
                      documentTracker(status),
                      const SizedBox(height: KbSpace.md),
                      Text(
                        status.explanation,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ],
                  ),
                ),
              ),
              if (pickup != null) ...[
                const SizedBox(height: KbSpace.md),
                KbAlert(
                  message: pickup['instructions'] as String,
                  color: KbColors.success,
                  icon: Icons.inventory_2_outlined,
                ),
              ],
              const SizedBox(height: KbSpace.md),
              SectionCard(
                title: 'Updates from the barangay',
                child: StatusTimeline(
                  history: d['history'] as List,
                  labelOf: (code) => DocumentRequestStatus.fromCode(code).label,
                ),
              ),
              const SizedBox(height: KbSpace.md),
              SectionCard(
                title: 'Details',
                child: Column(
                  children: [
                    InfoRow('Reference', '${d['referenceNo']}'),
                    InfoRow('Purpose', d['purpose'] as String?),
                    for (final e in extra.entries) InfoRow(e.key, '${e.value}'),
                    InfoRow('Requested', formatDateTime(d['createdAt'])),
                  ],
                ),
              ),
              if (status == DocumentRequestStatus.submitted) ...[
                const SizedBox(height: KbSpace.md),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: KbColors.error,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () async {
                    final ok = await confirm(
                      context,
                      title: 'Cancel this request?',
                      message: 'The barangay will not process it. You can request again later.',
                      action: 'Cancel request',
                      danger: true,
                    );
                    if (!ok) return;
                    try {
                      await api.post(
                        '/api/document-requests/$reference/cancel',
                      );
                      if (context.mounted) {
                        showMessage(context, 'Request cancelled.');
                      }
                      reload();
                    } on ApiException catch (e) {
                      if (context.mounted) {
                        showMessage(context, e.message, error: true);
                      }
                    }
                  },
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancel request'),
                ),
              ],
              const SizedBox(height: KbSpace.md),
              Text(
                'Check by text: send DOCSTATUS ${d['referenceNo']} to the barangay SMS number.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: KbColors.textMuted),
              ),
            ],
          );
        },
      ),
    );
  }
}
