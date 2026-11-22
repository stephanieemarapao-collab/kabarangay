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
import 'labels.dart';

StatusBadge _statusBadge(String s) => switch (s) {
      'published' => const StatusBadge(label: 'Published', color: KbColors.success),
      'archived' => const StatusBadge(label: 'Archived', color: KbColors.textMuted),
      _ => const StatusBadge(label: 'Draft', color: KbColors.warning),
    };

/// Announcements list with read counts.
class AnnouncementsPage extends ConsumerStatefulWidget {
  const AnnouncementsPage({super.key});

  @override
  ConsumerState<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends ConsumerState<AnnouncementsPage> {
  String? _status;
  int _page = 1;
  static const _size = 20;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final query = qs({'status': _status, 'page': _page, 'pageSize': _size});
    return AdminPage(children: [
      AdminPageHeader(
        title: 'Announcements',
        subtitle: 'Create, publish and see who has read barangay announcements.',
        actions: [
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => context.go('/admin/announcements/new'),
            icon: const Icon(Icons.add),
            label: const Text('New Announcement'),
          ),
        ],
      ),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, children: [
            for (final (code, label) in const [
              (null, 'All'),
              ('draft', 'Drafts'),
              ('published', 'Published'),
              ('archived', 'Archived'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _status == code,
                onSelected: (_) => setState(() {
                  _status = code;
                  _page = 1;
                }),
              ),
          ]),
          const SizedBox(height: KbSpace.md),
          Loader<Map<String, dynamic>>(
            key: ValueKey(query),
            load: () => api.get('/api/admin/announcements$query'),
            builder: (context, data, reload) {
              final items = (data['items'] as List).cast<Map<String, dynamic>>();
              if (items.isEmpty) {
                return const EmptyState(
                    icon: Icons.campaign_outlined, message: 'No announcements here yet.');
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final a in items)
                  ListRow(
                    onTap: () => context.go('/admin/announcements/${a['id']}'),
                    children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              '${announcementCategories[a['category']] ?? a['category']} · '
                              '${a['status'] == 'published' ? 'Published ${formatDate(a['publishedAt'])}' : 'Updated ${formatDate(a['updatedAt'])}'}'
                              '${a['sendSms'] == true ? ' · SMS' : ''}',
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                        ]),
                      ),
                      if (a['status'] != 'draft') _ReadMeter(read: a['readCount'], total: a['audienceCount']),
                      const SizedBox(width: KbSpace.md),
                      SizedBox(width: 100, child: _statusBadge(a['status'] as String)),
                    ],
                  ),
                Pager(
                    page: _page,
                    hasMore: items.length == _size,
                    onChanged: (p) => setState(() => _page = p)),
              ]);
            },
          ),
        ]),
      ),
    ]);
  }
}

class _ReadMeter extends StatelessWidget {
  const _ReadMeter({required this.read, required this.total});
  final Object? read;
  final Object? total;

  @override
  Widget build(BuildContext context) {
    final r = (read as int?) ?? 0;
    final t = (total as int?) ?? 0;
    return SizedBox(
      width: 150,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$r of $t read', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: t == 0 ? 0 : r / t,
            minHeight: 6,
            backgroundColor: KbColors.border,
            color: KbColors.teal600,
          ),
        ),
      ]),
    );
  }
}

/// Create / edit an announcement. Published ones also show who read them.
class AnnouncementEditorPage extends ConsumerStatefulWidget {
  const AnnouncementEditorPage({super.key, this.id});
  final int? id;

  @override
  ConsumerState<AnnouncementEditorPage> createState() => _AnnouncementEditorPageState();
}

class _AnnouncementEditorPageState extends ConsumerState<AnnouncementEditorPage> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return AdminPage(children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: () => context.go('/admin/announcements'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back to announcements')),
      ),
      if (widget.id == null)
        const _AnnouncementForm(announcement: null)
      else
        Loader<Map<String, dynamic>>(
          key: ValueKey(_version),
          load: () async => (await api.get('/api/admin/announcements/${widget.id}'))['announcement']
              as Map<String, dynamic>,
          builder: (context, a, reload) =>
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _AnnouncementForm(
                announcement: a, onChanged: () => setState(() => _version++)),
            if (a['status'] != 'draft') ...[
              const SizedBox(height: KbSpace.lg),
              _ReadersCard(announcementId: a['id'] as int),
            ],
          ]),
        ),
    ]);
  }
}

class _AnnouncementForm extends ConsumerStatefulWidget {
  const _AnnouncementForm({required this.announcement, this.onChanged});
  final Map<String, dynamic>? announcement;
  final VoidCallback? onChanged;

  @override
  ConsumerState<_AnnouncementForm> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends ConsumerState<_AnnouncementForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.announcement?['title'] as String?);
  late final _body = TextEditingController(text: widget.announcement?['body'] as String?);
  late final _sms = TextEditingController(text: widget.announcement?['smsText'] as String?);
  late String _category = widget.announcement?['category'] as String? ?? 'general';
  late bool _sendSms = widget.announcement?['sendSms'] == true;
  bool _busy = false;
  String? _error;
  Map<String, String> _fields = {};

  String get _status => widget.announcement?['status'] as String? ?? 'draft';
  bool get _isNew => widget.announcement == null;
  bool get _archived => _status == 'archived';

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _sms.dispose();
    super.dispose();
  }

  Map<String, Object?> get _payload => {
        'title': _title.text,
        'body': _body.text,
        'category': _category,
        'sendSms': _sendSms,
        if (_sendSms) 'smsText': _sms.text,
      };

  Future<int?> _save() async {
    setState(() {
      _error = null;
      _fields = {};
    });
    if (!_form.currentState!.validate()) return null;
    final api = ref.read(apiClientProvider);
    try {
      if (_isNew) {
        final r = await api.post('/api/admin/announcements', _payload);
        return r['announcement']['id'] as int;
      }
      await api.patch('/api/admin/announcements/${widget.announcement!['id']}', _payload);
      return widget.announcement!['id'] as int;
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _fields = e.fields;
      });
      _form.currentState!.validate();
      return null;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _saveDraft() => _run(() async {
        final id = await _save();
        if (id == null || !mounted) return;
        showMessage(context, _isNew ? 'Draft saved.' : 'Changes saved.');
        if (_isNew) {
          context.go('/admin/announcements/$id');
        } else {
          widget.onChanged?.call();
        }
      });

  void _publish() => _run(() async {
        final ok = await confirm(context,
            title: 'Publish this announcement?',
            message: 'All residents will see it in the app and get a notification. '
                '${_sendSms ? 'It will also be texted to residents with a verified number who did not text STOP. ' : ''}'
                'Published announcements can still be edited or archived.',
            action: 'Publish');
        if (!ok) return;
        final id = await _save();
        if (id == null || !mounted) return;
        final res = await ref.read(apiClientProvider).post('/api/admin/announcements/$id/publish');
        if (!mounted) return;
        final texted = res['smsQueued'] as int? ?? 0;
        showMessage(
            context,
            _sendSms
                ? 'Announcement published. Text sent to $texted resident(s)'
                    '${res['smsSimulated'] == true ? ' (SIMULATION: see the SMS page).' : '.'}'
                : 'Announcement published.');
        if (_isNew) {
          context.go('/admin/announcements/$id');
        } else {
          widget.onChanged?.call();
        }
      });

  void _archive() => _run(() async {
        final ok = await confirm(context,
            title: 'Archive this announcement?',
            message: 'Residents will no longer see it. This cannot be undone.',
            action: 'Archive',
            danger: true);
        if (!ok) return;
        await ref
            .read(apiClientProvider)
            .post('/api/admin/announcements/${widget.announcement!['id']}/archive');
        if (!mounted) return;
        showMessage(context, 'Announcement archived.');
        widget.onChanged?.call();
      });

  @override
  Widget build(BuildContext context) => SectionCard(
        title: _isNew ? 'New Announcement' : 'Announcement',
        action: _isNew ? null : _statusBadge(_status),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null) KbAlert(message: _error!),
            if (_archived)
              const KbAlert(
                  message: 'This announcement is archived and hidden from residents.',
                  color: KbColors.info,
                  icon: Icons.info_outline),
            const FieldLabel('Title'),
            TextFormField(
              controller: _title,
              enabled: !_archived,
              maxLength: 150,
              validator: (v) =>
                  Validators.lengthBetween(v, 3, 150, 'Title') ?? _fields['title'],
              decoration: const InputDecoration(hintText: 'e.g. Purok 3 meeting this Saturday'),
            ),
            const FieldLabel('Category'),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              items: [
                for (final e in announcementCategories.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: _archived ? null : (v) => setState(() => _category = v ?? 'general'),
            ),
            const FieldLabel('Details'),
            TextFormField(
              controller: _body,
              enabled: !_archived,
              minLines: 5,
              maxLines: 12,
              maxLength: 5000,
              validator: (v) =>
                  Validators.lengthBetween(v, 10, 5000, 'Details') ?? _fields['body'],
              decoration: const InputDecoration(
                  hintText: 'What, when, where, and what residents should bring or do.'),
            ),
            const SizedBox(height: KbSpace.sm),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _sendSms,
              onChanged: (_status == 'draft')
                  ? (v) => setState(() => _sendSms = v ?? false)
                  : null,
              title: const Text('Important: also send by text message (SMS Mode)'),
              subtitle: const Text(
                  'For residents without internet. Goes to residents with a verified number. '
                  'SMS-only readers cannot be counted as "read".'),
            ),
            if (_sendSms) ...[
              const FieldLabel('Text message (max 160 characters)'),
              TextFormField(
                controller: _sms,
                enabled: _status == 'draft',
                maxLength: 160,
                validator: (v) =>
                    Validators.required(v, 'Text message') ?? _fields['smsText'],
                decoration: const InputDecoration(
                    hintText: 'KaBarangay: Purok 3 meeting Sat 3PM at the covered court.'),
              ),
            ],
            const SizedBox(height: KbSpace.md),
            if (!_archived)
              Wrap(spacing: KbSpace.md, runSpacing: KbSpace.sm, children: [
                if (_status == 'draft')
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: _busy ? null : _publish,
                    icon: const Icon(Icons.send),
                    label: const Text('Publish'),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _busy ? null : _saveDraft,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(_status == 'draft' ? 'Save draft' : 'Save changes'),
                ),
                if (!_isNew)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: KbColors.error),
                    onPressed: _busy ? null : _archive,
                    icon: const Icon(Icons.archive_outlined),
                    label: const Text('Archive'),
                  ),
              ]),
          ]),
        ),
      );
}

/// Who has read the announcement, and who has not.
class _ReadersCard extends ConsumerStatefulWidget {
  const _ReadersCard({required this.announcementId});
  final int announcementId;

  @override
  ConsumerState<_ReadersCard> createState() => _ReadersCardState();
}

class _ReadersCardState extends ConsumerState<_ReadersCard> {
  String _status = 'read';
  String? _purok;
  String _q = '';
  int _page = 1;
  static const _size = 50;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final query = qs({
      'status': _status,
      'purok': _purok,
      'q': _q,
      'page': _page,
      'pageSize': _size,
    });
    return SectionCard(
      title: 'Who Read This',
      child: Loader<Map<String, dynamic>>(
        key: ValueKey(query),
        load: () => api.get('/api/admin/announcements/${widget.announcementId}/readers$query'),
        builder: (context, data, reload) {
          final items = (data['items'] as List).cast<Map<String, dynamic>>();
          final readN = data['readCount'] as int;
          final unreadN = data['unreadCount'] as int;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              '$readN of ${readN + unreadN} active residents opened this announcement in '
              'the app or website. Residents who only got it by text message cannot be tracked.',
              style: const TextStyle(color: KbColors.textMuted),
            ),
            const SizedBox(height: KbSpace.md),
            Wrap(
              spacing: KbSpace.md,
              runSpacing: KbSpace.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                        value: 'read',
                        icon: const Icon(Icons.done_all),
                        label: Text('Read ($readN)')),
                    ButtonSegment(
                        value: 'unread',
                        icon: const Icon(Icons.mark_email_unread_outlined),
                        label: Text('Not yet read ($unreadN)')),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) => setState(() {
                    _status = s.first;
                    _page = 1;
                  }),
                ),
                FilterDropdown(
                  label: 'Purok',
                  width: 160,
                  value: _purok,
                  options: {for (final p in puroks) p: p},
                  onChanged: (v) => setState(() {
                    _purok = v;
                    _page = 1;
                  }),
                ),
                SearchBox(
                    hint: 'Search name',
                    width: 240,
                    onChanged: (v) => setState(() {
                          _q = v;
                          _page = 1;
                        })),
              ],
            ),
            const SizedBox(height: KbSpace.md),
            if (items.isEmpty)
              EmptyState(
                  icon: _status == 'read' ? Icons.visibility_off_outlined : Icons.done_all,
                  message: _status == 'read'
                      ? 'Nobody in this list has opened it yet.'
                      : 'Everyone in this list has read it.')
            else ...[
              HeaderRow(children: [
                const Expanded(flex: 3, child: Text('Resident')),
                const Expanded(flex: 2, child: Text('Purok')),
                Expanded(flex: 2, child: Text(_status == 'read' ? 'Read on' : 'Contact number')),
              ]),
              for (final x in items)
                ListRow(onTap: null, children: [
                  Expanded(
                      flex: 3,
                      child: Text('${x['fullName']}',
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                  Expanded(flex: 2, child: Text('${x['purok'] ?? '—'}')),
                  Expanded(
                    flex: 2,
                    child: Text(_status == 'read'
                        ? formatDateTime(x['readAt'])
                        : formatMobile(x['mobileNumber'])),
                  ),
                ]),
              Pager(
                  page: _page,
                  hasMore: items.length == _size,
                  onChanged: (p) => setState(() => _page = p)),
            ],
          ]);
        },
      ),
    );
  }
}
