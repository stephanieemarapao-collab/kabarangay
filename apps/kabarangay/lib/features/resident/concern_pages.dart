import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../admin/common.dart' show ProtectedImage, StatusTimeline;
import '../auth/form_bits.dart';
import 'resident_widgets.dart';

/// My Concerns tab.
class MyConcernsPage extends ConsumerStatefulWidget {
  const MyConcernsPage({super.key});

  @override
  ConsumerState<MyConcernsPage> createState() => _MyConcernsPageState();
}

class _MyConcernsPageState extends ConsumerState<MyConcernsPage> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KbColors.teal600,
        foregroundColor: Colors.white,
        onPressed: () async {
          await context.push('/concerns/new');
          if (mounted) setState(() => _version++);
        },
        icon: const Icon(Icons.add),
        label: const Text('Report a Concern'),
      ),
      body: ResidentBody(
        onRefresh: () async => setState(() => _version++),
        children: [
          Text('My Concerns', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          const Text('Tap a concern to see its status and replies from the barangay.',
              style: TextStyle(color: KbColors.textMuted)),
          const SizedBox(height: KbSpace.md),
          Loader<Map<String, dynamic>>(
            key: ValueKey(_version),
            load: () => api.get('/api/concerns?pageSize=50'),
            builder: (context, data, reload) {
              final items = (data['items'] as List).cast<Map<String, dynamic>>();
              if (items.isEmpty) {
                return const Card(
                  child: EmptyState(
                      icon: Icons.report_outlined,
                      message: 'You have not reported any concerns yet.'),
                );
              }
              return Column(children: [
                for (final c in items)
                  TapCard(
                    onTap: () async {
                      await context.push('/concerns/${c['referenceNo']}');
                      if (mounted) setState(() => _version++);
                    },
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(
                          child: Text('${c['title']}',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        StatusBadge.concern(ConcernStatus.fromCode(c['status'] as String)),
                      ]),
                      const SizedBox(height: 4),
                      Text(
                          '${c['referenceNo']} · ${ConcernCategory.tryCode(c['category'] as String?)?.label ?? ''}'
                          ' · ${formatDate(c['createdAt'])}',
                          style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                    ]),
                  ),
                const SizedBox(height: 72),
              ]);
            },
          ),
        ],
      ),
    );
  }
}

/// Report a Concern: fill in, review, submit, get a reference number.
class ReportConcernPage extends ConsumerStatefulWidget {
  const ReportConcernPage({super.key});

  @override
  ConsumerState<ReportConcernPage> createState() => _ReportConcernPageState();
}

class _ReportConcernPageState extends ConsumerState<ReportConcernPage> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  ConcernCategory? _category;
  final List<({Uint8List bytes, String mime})> _photos = [];
  bool _busy = false;
  String? _error;
  Map<String, String> _fields = {};

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final x = await ImagePicker().pickImage(
          source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 75);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        setState(() => _error = 'That photo is too large (max 5 MB).');
        return;
      }
      final name = x.name.toLowerCase();
      final mime = name.endsWith('.png')
          ? 'image/png'
          : name.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      setState(() => _photos.add((bytes: bytes, mime: mime)));
    } catch (_) {
      setState(() => _error = 'Could not open the photo. Please try another one.');
    }
  }

  /// The server needs a short title; build it from the description.
  String _autoTitle() {
    final d = _description.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final t = d.length <= 80 ? d : '${d.substring(0, 77)}...';
    return t.length >= 10 ? t : '${_category!.label}: $t';
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _fields = {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    try {
      final r = await api.post('/api/concerns', {
        'title': _autoTitle(),
        'category': _category!.code,
        'description': _description.text.trim(),
      });
      final ref0 = r['concern']['referenceNo'] as String;
      var failedPhotos = 0;
      for (final p in _photos) {
        try {
          await api.postBytes('/api/concerns/$ref0/attachments', p.bytes, p.mime);
        } on ApiException {
          failedPhotos++;
        }
      }
      ref.invalidate(unreadNotificationsProvider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => _SubmittedDialog(
          title: 'Concern submitted',
          reference: ref0,
          message: 'Keep this reference number. You will get a notification when the '
              'barangay updates your concern.'
              '${failedPhotos > 0 ? '\n\n$failedPhotos photo(s) could not be uploaded.' : ''}',
        ),
      );
      if (mounted) context.pushReplacement('/concerns/$ref0');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _fields = e.fields;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: residentAppBar('Report a Concern'),
        body: Form(
          key: _form,
          child: ResidentBody(children: [
            if (_error != null) KbAlert(message: _error!),
            const FieldLabel('What kind of problem?'),
            DropdownButtonFormField<ConcernCategory>(
              initialValue: _category,
              isExpanded: true,
              validator: (v) => v == null ? 'Choose one.' : _fields['category'],
              decoration: const InputDecoration(hintText: 'Choose one'),
              items: [
                for (final c in ConcernCategory.values)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (v) => setState(() => _category = v),
            ),
            const FieldLabel('What is the problem and where?'),
            TextFormField(
              controller: _description,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => Validators.concernDescription(v) ??
                  _fields['description'] ??
                  _fields['title'],
              decoration: const InputDecoration(
                  hintText: 'e.g. Clogged drainage beside the chapel in Purok 3'),
            ),
            const FieldLabel('Photo (optional)'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < _photos.length; i++)
                Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                    child: Image.memory(_photos[i].bytes, width: 96, height: 96, fit: BoxFit.cover),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton.filled(
                      iconSize: 16,
                      style: IconButton.styleFrom(backgroundColor: Colors.black54),
                      tooltip: 'Remove photo',
                      onPressed: () => setState(() => _photos.removeAt(i)),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ]),
              if (_photos.length < 3)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => _addPhoto(ImageSource.gallery),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Add photo'),
                ),
            ]),
            const SizedBox(height: KbSpace.lg),
            BusyButton(busy: _busy, onPressed: _submit, icon: Icons.send, label: 'Send Report'),
          ]),
        ),
      );
}

class _SubmittedDialog extends StatelessWidget {
  const _SubmittedDialog({required this.title, required this.reference, required this.message});
  final String title;
  final String reference;
  final String message;

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: KbColors.success, size: 56),
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Your reference number:'),
          const SizedBox(height: 8),
          SelectableText(reference,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1)),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: reference)),
            icon: const Icon(Icons.copy),
            label: const Text('Copy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      );
}

/// Shows the reference-number dialog (shared with document requests).
Future<void> showSubmitted(BuildContext context,
        {required String title, required String reference, required String message}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SubmittedDialog(title: title, reference: reference, message: message),
    );

/// Concern details and status tracking.
class ConcernTrackingPage extends ConsumerWidget {
  const ConcernTrackingPage({super.key, required this.reference});
  final String reference;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiClientProvider);
    return Scaffold(
      appBar: residentAppBar(reference),
      body: Loader<Map<String, dynamic>>(
        load: () async =>
            (await api.get('/api/concerns/$reference'))['concern'] as Map<String, dynamic>,
        builder: (context, c, reload) {
          final status = ConcernStatus.fromCode(c['status'] as String);
          final attachments = (c['attachments'] as List).cast<Map<String, dynamic>>();
          return ResidentBody(onRefresh: () async => reload(), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(KbSpace.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                      child: Text('${c['title']}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                    StatusBadge.concern(status),
                  ]),
                  const SizedBox(height: KbSpace.md),
                  concernTracker(status),
                  const SizedBox(height: KbSpace.md),
                  Text(status.explanation, style: const TextStyle(fontSize: 15)),
                ]),
              ),
            ),
            const SizedBox(height: KbSpace.md),
            SectionCard(
              title: 'Updates from the barangay',
              child: StatusTimeline(
                  history: c['history'] as List,
                  labelOf: (code) => ConcernStatus.fromCode(code).label),
            ),
            const SizedBox(height: KbSpace.md),
            SectionCard(
              title: 'Details',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                InfoRow('Reference', '${c['referenceNo']}'),
                InfoRow('Category', ConcernCategory.tryCode(c['category'] as String?)?.label),
                InfoRow('Location', c['location'] as String?),
                InfoRow('Submitted', formatDateTime(c['createdAt'])),
                InfoRow('Description', c['description'] as String?),
                if (attachments.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final a in attachments) ProtectedImage(api: api, path: a['url'] as String),
                  ]),
                ],
              ]),
            ),
            const SizedBox(height: KbSpace.md),
            Text(
              'Check by text: send STATUS ${c['referenceNo']} to the barangay SMS number.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: KbColors.textMuted),
            ),
          ]);
        },
      ),
    );
  }
}
