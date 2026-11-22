import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../auth/form_bits.dart';
import 'admin_shell.dart';
import 'common.dart';

/// Every text message received and sent, plus (in simulated mode) a simulator
/// to try SMS Mode without a real phone or SIM.
class SmsPage extends ConsumerStatefulWidget {
  const SmsPage({super.key});

  @override
  ConsumerState<SmsPage> createState() => _SmsPageState();
}

class _SmsPageState extends ConsumerState<SmsPage> {
  String? _direction;
  String _q = '';
  int _page = 1;
  int _version = 0;
  static const _size = 30;

  final _phone = TextEditingController();
  final _message = TextEditingController();
  bool _busy = false;
  String? _reply;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _simulate() async {
    setState(() {
      _busy = true;
      _error = null;
      _reply = null;
    });
    try {
      final r = await ref.read(apiClientProvider).post('/api/admin/sms/simulate',
          {'phoneNumber': _phone.text.trim(), 'message': _message.text});
      setState(() {
        _reply = r['reply'] as String? ?? '(duplicate message ignored)';
        _version++;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.fields.values.firstOrNull ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _simulator() => SectionCard(
        title: 'SMS Simulator',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const KbAlert(
            message: 'SIMULATION: no real SMS is sent or received. Type a text as if a resident '
                'sent it to the barangay number; the reply appears below and in the log.',
            color: KbColors.warning,
            icon: Icons.science_outlined,
          ),
          if (_error != null) KbAlert(message: _error!),
          const FieldLabel('From (resident\'s mobile number)'),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(hintText: '0917 123 4567'),
          ),
          const FieldLabel('Message'),
          TextField(
            controller: _message,
            decoration: const InputDecoration(hintText: 'e.g. STATUS CN-2026-000001  or  HELP'),
            onSubmitted: (_) => _simulate(),
          ),
          const SizedBox(height: KbSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: BusyButton(busy: _busy, onPressed: _simulate, icon: Icons.send, label: 'Send test text'),
          ),
          if (_reply != null) ...[
            const SizedBox(height: KbSpace.md),
            const Text('Reply', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(KbSpace.md),
              decoration: BoxDecoration(
                color: KbColors.background,
                borderRadius: BorderRadius.circular(KbSpace.radiusSm),
              ),
              child: SelectableText(_reply!),
            ),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiClientProvider);
    final query = qs({'direction': _direction, 'q': _q.isEmpty ? null : _q, 'page': _page, 'pageSize': _size});
    return AdminPage(children: [
      const AdminPageHeader(
          title: 'SMS',
          subtitle: 'Texts from residents (REPORT, STATUS, DOCSTATUS, HELP, STOP/START) and replies.'),
      Loader<Map<String, dynamic>>(
        key: ValueKey('$query#$_version'),
        load: () => api.get('/api/admin/sms$query'),
        builder: (context, data, reload) {
          final items = (data['items'] as List).cast<Map<String, dynamic>>();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (data['simulated'] == true) ...[_simulator(), const SizedBox(height: KbSpace.lg)],
            SectionCard(
              title: 'Message log',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: KbSpace.md, runSpacing: KbSpace.sm, children: [
                  SearchBox(
                      hint: 'Search number, name or text',
                      onChanged: (v) => setState(() {
                            _q = v.trim();
                            _page = 1;
                          })),
                  FilterDropdown(
                    label: 'Direction',
                    value: _direction,
                    options: const {'inbound': 'Received', 'outbound': 'Sent'},
                    onChanged: (v) => setState(() {
                      _direction = v;
                      _page = 1;
                    }),
                  ),
                ]),
                const SizedBox(height: KbSpace.md),
                if (items.isEmpty)
                  const EmptyState(icon: Icons.sms_outlined, message: 'No text messages yet.')
                else
                  for (final m in items) _row(m),
                Pager(page: _page, hasMore: items.length == _size, onChanged: (p) => setState(() => _page = p)),
              ]),
            ),
          ]);
        },
      ),
    ]);
  }

  Widget _row(Map<String, dynamic> m) {
    final inbound = m['direction'] == 'inbound';
    final status = m['status'] as String;
    final color = switch (status) {
      'failed' || 'rejected' => KbColors.error,
      'queued' || 'received' => KbColors.warning,
      _ => KbColors.success,
    };
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final meta = [
      StatusBadge(label: status[0].toUpperCase() + status.substring(1), color: color),
      const SizedBox(height: 4, width: 8),
      Text(formatDateTime(m['createdAt']), style: const TextStyle(color: KbColors.textMuted, fontSize: 12)),
    ];
    return ListRow(onTap: null, children: [
      Icon(inbound ? Icons.call_received : Icons.call_made,
          color: inbound ? KbColors.info : KbColors.teal600),
      const SizedBox(width: KbSpace.md),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              '${inbound ? 'From' : 'To'} ${formatMobile(m['phoneNumber'])}'
              '${m['residentName'] != null ? ' · ${m['residentName']}' : ' · not registered'}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('${m['body']}'),
          if (m['error'] != null)
            Text('Error: ${m['error']} (tries: ${m['attempts']})',
                style: const TextStyle(color: KbColors.error, fontSize: 13)),
          if (narrow) ...[
            const SizedBox(height: 6),
            Row(children: meta),
          ],
        ]),
      ),
      if (!narrow) ...[
        const SizedBox(width: KbSpace.sm),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: meta),
      ],
    ]);
  }
}
