import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import 'api_client.dart';

/// Loads data once and shows loading / error (with retry) / content states.
/// Give it a new `key` to reload when filters change.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snap.hasError) {
            final e = snap.error;
            return Padding(
              padding: const EdgeInsets.all(KbSpace.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KbAlert(
                      message: e is ApiException
                          ? e.message
                          : 'Something went wrong while loading.'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again')),
                  ),
                ],
              ),
            );
          }
          return widget.builder(context, snap.data as T, _reload);
        },
      );
}

/// White rounded card with an optional title row.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.action, required this.child, this.padding});

  final String? title;
  final Widget? action;
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: padding ?? const EdgeInsets.all(KbSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Row(children: [
                  Expanded(
                    child: Text(title!,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  ?action,
                ]),
                const SizedBox(height: KbSpace.md),
              ],
              child,
            ],
          ),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KbSpace.xl),
        child: Column(children: [
          Icon(icon, size: 40, color: KbColors.textMuted.withValues(alpha: 0.6)),
          const SizedBox(height: KbSpace.sm),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: KbColors.textMuted)),
        ]),
      );
}

/// "Label: value" row used on detail pages.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 140,
            child: Text(label, style: const TextStyle(color: KbColors.textMuted)),
          ),
          Expanded(
            child: SelectableText(
                (value == null || value!.isEmpty) ? '—' : value!,
                style: const TextStyle(fontWeight: FontWeight.w500)),
          ),
        ]),
      );
}

/// Previous / next page buttons.
class Pager extends StatelessWidget {
  const Pager({super.key, required this.page, required this.hasMore, required this.onChanged});
  final int page;
  final bool hasMore;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text('Page $page', style: const TextStyle(color: KbColors.textMuted)),
          const SizedBox(width: KbSpace.sm),
          IconButton(
              tooltip: 'Previous page',
              onPressed: page > 1 ? () => onChanged(page - 1) : null,
              icon: const Icon(Icons.chevron_left)),
          IconButton(
              tooltip: 'Next page',
              onPressed: hasMore ? () => onChanged(page + 1) : null,
              icon: const Icon(Icons.chevron_right)),
        ],
      );
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? KbColors.error : KbColors.navy900,
      behavior: SnackBarBehavior.floating,
    ));
}

Future<bool> confirm(BuildContext context,
    {required String title, required String message, String action = 'Confirm', bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              backgroundColor: danger ? KbColors.error : KbColors.teal600),
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Asks to confirm, resets the account's password through [path], and shows
/// the one-time temporary password to hand over in person.
Future<void> resetPasswordFlow(BuildContext context, Future<Map<String, dynamic>> Function() call,
    {required String name, required String who}) async {
  final ok = await confirm(context,
      title: 'Reset password for $name?',
      message: 'Only do this after confirming the $who\'s identity in person. '
          'A temporary password will be shown once; give it to them. '
          'They must change it when they next sign in.',
      action: 'Reset password');
  if (!ok || !context.mounted) return;
  final String temp;
  try {
    temp = (await call())['temporaryPassword'] as String;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.message, error: true);
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Temporary password'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Give this to $name in person:'),
        const SizedBox(height: 12),
        SelectableText(temp,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
        const SizedBox(height: 12),
        const Text('It is shown only once. They will be asked to set a new password.'),
      ]),
      actions: [
        TextButton.icon(
          onPressed: () => Clipboard.setData(ClipboardData(text: temp)),
          icon: const Icon(Icons.copy),
          label: const Text('Copy'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(c),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
