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

/// Manage Concerns: search, filter and open resident concerns.
class ConcernsPage extends ConsumerStatefulWidget {
  const ConcernsPage({super.key});

  @override
  ConsumerState<ConcernsPage> createState() => _ConcernsPageState();
}

class _ConcernsPageState extends ConsumerState<ConcernsPage> {
  String _q = '';
  String? _status;
  String? _category;
  String? _priority;
  int _page = 1;
  static const _size = 20;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final query = qs({
      'q': _q,
      'status': _status,
      'category': _category,
      'priority': _priority,
      'page': _page,
      'pageSize': _size,
    });
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'Manage Concerns',
          subtitle: 'Review, prioritize and respond to concerns from residents.'),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: KbSpace.md, runSpacing: KbSpace.md, children: [
            SearchBox(
                hint: 'Search reference, title or resident',
                onChanged: (v) => setState(() {
                      _q = v;
                      _page = 1;
                    })),
            FilterDropdown(
              label: 'Status',
              value: _status,
              options: {for (final s in ConcernStatus.values) s.code: s.label},
              onChanged: (v) => setState(() {
                _status = v;
                _page = 1;
              }),
            ),
            FilterDropdown(
              label: 'Category',
              value: _category,
              options: {for (final c in ConcernCategory.values) c.code: c.label},
              onChanged: (v) => setState(() {
                _category = v;
                _page = 1;
              }),
            ),
            FilterDropdown(
              label: 'Priority',
              width: 160,
              value: _priority,
              options: {for (final p in ConcernPriority.values) p.name: priorityLabel(p.name)},
              onChanged: (v) => setState(() {
                _priority = v;
                _page = 1;
              }),
            ),
          ]),
          const SizedBox(height: KbSpace.lg),
          Loader<Map<String, dynamic>>(
            key: ValueKey(query),
            load: () => api.get('/api/admin/concerns$query'),
            builder: (context, data, reload) {
              final items = (data['items'] as List).cast<Map<String, dynamic>>();
              final total = data['total'] as int;
              if (items.isEmpty) {
                return const EmptyState(
                    icon: Icons.inbox_outlined, message: 'No concerns match these filters.');
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('$total concern${total == 1 ? '' : 's'}',
                    style: const TextStyle(color: KbColors.textMuted)),
                const SizedBox(height: KbSpace.sm),
                HeaderRow(children: [
                  const Expanded(flex: 4, child: Text('Concern')),
                  if (wide) const Expanded(flex: 2, child: Text('Resident')),
                  if (wide) const Expanded(flex: 2, child: Text('Category')),
                  const SizedBox(width: 90, child: Text('Priority')),
                  const SizedBox(width: 120, child: Text('Status')),
                ]),
                for (final c in items)
                  ListRow(
                    onTap: () => context.go('/admin/concerns/${c['referenceNo']}'),
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${c['title']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              '${c['referenceNo']} · ${formatDate(c['createdAt'])}'
                              '${c['channel'] == 'sms' ? ' · via SMS' : ''}'
                              '${wide ? '' : ' · ${c['resident']['fullName']}'}',
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                        ]),
                      ),
                      if (wide)
                        Expanded(
                          flex: 2,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${c['resident']['fullName']}'),
                            Text('${c['resident']['purok'] ?? ''}',
                                style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                          ]),
                        ),
                      if (wide) Expanded(flex: 2, child: Text(categoryLabel(c['category'] as String?))),
                      SizedBox(
                        width: 90,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Pill(priorityLabel(c['priority'] as String?),
                              priorityColor(c['priority'] as String?)),
                        ),
                      ),
                      SizedBox(
                        width: 120,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: StatusBadge.concern(ConcernStatus.fromCode(c['status'] as String)),
                        ),
                      ),
                    ],
                  ),
                Pager(
                  page: _page,
                  hasMore: _page * _size < total,
                  onChanged: (p) => setState(() => _page = p),
                ),
              ]);
            },
          ),
        ]),
      ),
    ]);
  }
}

/// Concern details: resident info, photos, status update and history.
class ConcernDetailPage extends ConsumerStatefulWidget {
  const ConcernDetailPage({super.key, required this.reference});
  final String reference;

  @override
  ConsumerState<ConcernDetailPage> createState() => _ConcernDetailPageState();
}

class _ConcernDetailPageState extends ConsumerState<ConcernDetailPage> {
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    return AdminPage(children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: () => context.go('/admin/concerns'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back to concerns')),
      ),
      Loader<Map<String, dynamic>>(
        key: ValueKey(_version),
        load: () async =>
            (await api.get('/api/admin/concerns/${widget.reference}'))['concern']
                as Map<String, dynamic>,
        builder: (context, c, reload) {
          final status = ConcernStatus.fromCode(c['status'] as String);
          final resident = c['resident'] as Map<String, dynamic>;
          final attachments = (c['attachments'] as List).cast<Map<String, dynamic>>();
          final details = SectionCard(
            title: 'Concern Details',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InfoRow('Title', c['title'] as String?),
              InfoRow('Category', categoryLabel(c['category'] as String?)),
              InfoRow('Location', c['location'] as String?),
              InfoRow('Submitted', formatDateTime(c['createdAt'])),
              InfoRow('Submitted via', c['channel'] == 'sms' ? 'Text message (SMS Mode)' : 'App / website'),
              const SizedBox(height: KbSpace.sm),
              const Text('Description', style: TextStyle(color: KbColors.textMuted)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(KbSpace.md),
                decoration: BoxDecoration(
                  color: KbColors.background,
                  borderRadius: BorderRadius.circular(KbSpace.radiusSm),
                ),
                child: SelectableText('${c['description']}'),
              ),
              if (attachments.isNotEmpty) ...[
                const SizedBox(height: KbSpace.md),
                const Text('Photos', style: TextStyle(color: KbColors.textMuted)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final a in attachments) ProtectedImage(api: api, path: a['url'] as String),
                ]),
              ],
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
          final update = _ConcernUpdateCard(
            concern: c,
            onUpdated: () => setState(() => _version++),
          );
          final history = SectionCard(
            title: 'Status History',
            child: StatusTimeline(
              history: c['history'] as List,
              labelOf: (code) => ConcernStatus.fromCode(code).label,
            ),
          );
          final wide = MediaQuery.sizeOf(context).width >= 1100;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KbSpace.md,
              runSpacing: KbSpace.sm,
              children: [
                Text('${c['referenceNo']}', style: Theme.of(context).textTheme.headlineMedium),
                StatusBadge.concern(status),
                Pill('${priorityLabel(c['priority'] as String?)} priority',
                    priorityColor(c['priority'] as String?)),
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

class _ConcernUpdateCard extends ConsumerStatefulWidget {
  const _ConcernUpdateCard({required this.concern, required this.onUpdated});
  final Map<String, dynamic> concern;
  final VoidCallback onUpdated;

  @override
  ConsumerState<_ConcernUpdateCard> createState() => _ConcernUpdateCardState();
}

class _ConcernUpdateCardState extends ConsumerState<_ConcernUpdateCard> {
  ConcernStatus? _next;
  final _remarks = TextEditingController();
  bool _busy = false;
  String? _error;

  String get _ref => widget.concern['referenceNo'] as String;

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
      await ref.read(apiClientProvider).patch('/api/admin/concerns/$_ref/status', {
        'status': _next!.code,
        if (_remarks.text.trim().isNotEmpty) 'remarks': _remarks.text.trim(),
      });
      if (!mounted) return;
      showMessage(context, 'Status updated to ${_next!.label}. The resident was notified.');
      widget.onUpdated();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.fields['remarks'] ?? e.fields['status'] ?? e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setPriority(String? p) async {
    if (p == null) return;
    try {
      await ref.read(apiClientProvider).patch('/api/admin/concerns/$_ref/priority', {'priority': p});
      if (!mounted) return;
      showMessage(context, 'Priority set to ${priorityLabel(p)}.');
      widget.onUpdated();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ConcernStatus.fromCode(widget.concern['status'] as String);
    final options = current.next;
    final needsReason = _next == ConcernStatus.rejected || _next == ConcernStatus.closed;
    return SectionCard(
      title: 'Update Status',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(current.explanation, style: const TextStyle(color: KbColors.textMuted)),
        const SizedBox(height: KbSpace.md),
        if (options.isEmpty)
          const KbAlert(
              message: 'This concern is finished. No further status changes are possible.',
              color: KbColors.info,
              icon: Icons.info_outline)
        else ...[
          if (_error != null) KbAlert(message: _error!),
          DropdownButtonFormField<ConcernStatus>(
            initialValue: _next,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'New status'),
            items: [
              for (final s in options) DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (v) => setState(() => _next = v),
          ),
          const FieldLabel('Remarks to the resident'),
          TextField(
            controller: _remarks,
            minLines: 2,
            maxLines: 4,
            maxLength: 1000,
            decoration: InputDecoration(
              hintText: needsReason
                  ? 'Required: explain why'
                  : 'Optional, e.g. "Team will inspect on Monday."',
            ),
          ),
          if (_next == ConcernStatus.closed)
            const Padding(
              padding: EdgeInsets.only(bottom: KbSpace.sm),
              child: Text(
                'Disputes between residents are settled in person through the '
                'Katarungang Pambarangay. Closing here only records it.',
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
        const Divider(height: KbSpace.xl),
        DropdownButtonFormField<String>(
          initialValue: widget.concern['priority'] as String?,
          decoration: const InputDecoration(labelText: 'Priority'),
          items: [
            for (final p in ConcernPriority.values)
              DropdownMenuItem(value: p.name, child: Text(priorityLabel(p.name))),
          ],
          onChanged: current.isFinal ? null : _setPriority,
        ),
      ]),
    );
  }
}
