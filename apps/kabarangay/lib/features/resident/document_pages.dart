import 'dart:async';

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

/// How often an open request list or request page checks for updates.
const _refreshEvery = Duration(seconds: 30);

/// My Document Requests tab: each request with its date and current status.
/// Refreshes on its own so a status change from the barangay shows up.
class MyDocumentsPage extends ConsumerStatefulWidget {
  const MyDocumentsPage({super.key});

  @override
  ConsumerState<MyDocumentsPage> createState() => _MyDocumentsPageState();
}

class _MyDocumentsPageState extends ConsumerState<MyDocumentsPage> {
  List<Map<String, dynamic>>? _items;
  Object? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_refreshEvery, (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await ref.read(apiClientProvider).get('/api/document-requests?pageSize=50');
      if (!mounted) return;
      setState(() {
        _items = (data['items'] as List).cast<Map<String, dynamic>>();
        _error = null;
      });
    } catch (e) {
      if (mounted && _items == null) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KbColors.info,
        foregroundColor: Colors.white,
        onPressed: () async {
          await context.push('/documents/new');
          _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('Request a Document'),
      ),
      body: ResidentBody(
        onRefresh: _load,
        children: [
          Text('My Document Requests', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          const Text(
            'See the status of each request here. You will be notified when your document '
            'is ready for pickup at the Barangay Office.',
            style: TextStyle(color: KbColors.textMuted),
          ),
          const SizedBox(height: KbSpace.md),
          if (items == null && _error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(KbSpace.md),
                child: Column(children: [
                  const KbAlert(message: 'Could not load your requests.'),
                  OutlinedButton(onPressed: _load, child: const Text('Try again')),
                ]),
              ),
            )
          else if (items == null)
            const SkeletonList()
          else if (items.isEmpty)
            const Card(
              child: EmptyState(
                icon: Icons.description_outlined,
                message: 'You have not requested any documents yet.',
              ),
            )
          else ...[
            for (final d in items) _RequestCard(d, onReturn: _load),
            const SizedBox(height: 72),
          ],
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(this.d, {required this.onReturn});
  final Map<String, dynamic> d;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final status = DocumentRequestStatus.fromCode(d['status'] as String);
    final ready = status == DocumentRequestStatus.readyForPickup;
    const muted = TextStyle(color: KbColors.textMuted, fontSize: 13);
    return TapCard(
      onTap: () async {
        await context.push('/documents/${d['referenceNo']}');
        onReturn();
      },
      color: ready ? const Color(0xFFECFDF5) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${d['documentType']['name']}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          StatusBadge.document(status),
        ]),
        const SizedBox(height: 6),
        Text('Date Requested: ${formatDate(d['createdAt'])}', style: muted),
        Text('Status: ${status.label}', style: muted),
        Text('Reference: ${d['referenceNo']}', style: muted),
        const SizedBox(height: 6),
        FeeNote(d['documentType'] as Map<String, dynamic>),
        if (ready)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              readyForPickupMessage,
              style: TextStyle(color: KbColors.success, fontWeight: FontWeight.w700),
            ),
          ),
      ]),
    );
  }
}

/// The fee of a document, as a note: paid in person at the Barangay Office
/// (there is no online payment). Not a button.
class FeeNote extends StatelessWidget {
  const FeeNote(this.documentType, {super.key});

  /// `{requiresPayment, feeAmount}` from the API.
  final Map<String, dynamic> documentType;

  @override
  Widget build(BuildContext context) {
    final paid = documentType['requiresPayment'] == true;
    final color = paid ? KbColors.warning : KbColors.success;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(paid ? Icons.payments_outlined : Icons.check_circle_outline, size: 18, color: color),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          feeNoteFor(requiresPayment: paid, amount: documentType['feeAmount']),
          style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
    ]);
  }
}

/// Shown to residents when their document is ready.
const readyForPickupMessage =
    'Your requested document is ready for pickup. Please visit the Barangay Office to claim your document.';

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
          '${_type!['name']}\nPurpose: ${_purpose.text.trim()}\n'
          '${feeNoteFor(requiresPayment: _type!['requiresPayment'] == true, amount: _type!['feeAmount'])}\n\n'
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
                                feeNoteFor(
                                  requiresPayment: t['requiresPayment'] == true,
                                  amount: t['feeAmount'],
                                ),
                                t['feeNote'],
                              ].whereType<String>().where((x) => x.trim().isNotEmpty).join('\n'),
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

/// Document request details and status (view only; the barangay updates it).
class DocumentTrackingPage extends ConsumerStatefulWidget {
  const DocumentTrackingPage({super.key, required this.reference});
  final String reference;

  @override
  ConsumerState<DocumentTrackingPage> createState() => _DocumentTrackingPageState();
}

class _DocumentTrackingPageState extends ConsumerState<DocumentTrackingPage> {
  Map<String, dynamic>? _d;
  Object? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_refreshEvery, (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await ref.read(apiClientProvider).get('/api/document-requests/${widget.reference}');
      if (!mounted) return;
      setState(() {
        _d = r['request'] as Map<String, dynamic>;
        _error = null;
      });
    } catch (e) {
      if (mounted && _d == null) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return Scaffold(
        appBar: residentAppBar(widget.reference),
        body: _error == null
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(KbSpace.lg),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    KbAlert(
                        message: _error is ApiException
                            ? (_error as ApiException).message
                            : 'Could not load this request.'),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ]),
                ),
              ),
      );
    }
    final status = DocumentRequestStatus.fromCode(d['status'] as String);
    final pickup = d['pickup'] as Map<String, dynamic>?;
    final extra = (d['details'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Scaffold(
      appBar: residentAppBar(widget.reference),
      body: ResidentBody(
        onRefresh: _load,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(KbSpace.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text('${d['documentType']['name']}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  StatusBadge.document(status),
                ]),
                const SizedBox(height: 4),
                Text('Date Requested: ${formatDate(d['createdAt'])}',
                    style: const TextStyle(color: KbColors.textMuted)),
                const SizedBox(height: KbSpace.md),
                documentTracker(status),
                const SizedBox(height: KbSpace.md),
                Text('Status: ${status.label}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(status.explanation, style: const TextStyle(fontSize: 15)),
                const SizedBox(height: KbSpace.sm),
                FeeNote(d['documentType'] as Map<String, dynamic>),
              ]),
            ),
          ),
          if (pickup != null) ...[
            const SizedBox(height: KbSpace.md),
            KbAlert(
              message: '${pickup['message'] ?? readyForPickupMessage}\n${pickup['instructions'] ?? ''}'.trim(),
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
            child: Column(children: [
              InfoRow('Document', '${d['documentType']['name']}'),
              InfoRow('Reference', '${d['referenceNo']}'),
              InfoRow('Purpose', d['purpose'] as String?),
              InfoRow(
                  'Fee',
                  d['documentType']['requiresPayment'] == true
                      ? switch (feeAmountOf(d['documentType']['feeAmount'])) {
                          final a? => '${formatPeso(a)} (paid at the Barangay Office)',
                          null => 'Paid at the Barangay Office',
                        }
                      : 'Free of charge'),
              for (final e in extra.entries) InfoRow(e.key, '${e.value}'),
              InfoRow('Date Requested', formatDateTime(d['createdAt'])),
            ]),
          ),
        ],
      ),
    );
  }
}
