import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import 'api_client.dart';

/// Loads data once and shows loading / error (with retry) / content states.
/// Give it a new `key` to reload when filters change.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.skeleton});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;

  /// Placeholder shown while loading; defaults to a few skeleton rows.
  final Widget? skeleton;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snap) => AnimatedSwitcher(
          duration: KbMotion.normal,
          switchInCurve: KbMotion.curve,
          child: KeyedSubtree(
            key: ValueKey(snap.connectionState == ConnectionState.done
                ? (snap.hasError ? 'error' : 'data')
                : 'loading'),
            child: _content(context, snap),
          ),
        ),
      );

  Widget _content(BuildContext context, AsyncSnapshot<T> snap) {
          if (snap.connectionState != ConnectionState.done) {
            return widget.skeleton ?? const SkeletonList();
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
  }
}

/// Generic loading placeholder: a few rows shaped like list items.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.rows = 4});
  final int rows;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KbSpace.md),
        child: Column(children: [
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: KbSpace.md),
              child: Row(children: [
                const KbSkeleton(width: 44, height: 44, radius: 12),
                const SizedBox(width: KbSpace.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FractionallySizedBox(
                        widthFactor: i.isEven ? 0.7 : 0.5, child: const KbSkeleton(height: 14)),
                    const SizedBox(height: 8),
                    const FractionallySizedBox(widthFactor: 0.35, child: KbSkeleton(height: 11)),
                  ]),
                ),
              ]),
            ),
        ]),
      );
}

/// White rounded card with a soft shadow and an optional title row.
class SectionCard extends StatelessWidget {
  const SectionCard(
      {super.key, this.title, this.subtitle, this.icon, this.action, required this.child, this.padding});

  final String? title;
  final String? subtitle;
  final IconData? icon;
  final Widget? action;
  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: KbColors.card,
          borderRadius: BorderRadius.circular(KbSpace.radius),
          border: Border.all(color: KbColors.border),
          boxShadow: KbShadows.card,
        ),
        child: Padding(
          padding: padding ?? const EdgeInsets.all(KbSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Row(children: [
                  if (icon != null) ...[
                    KbIconTile(icon!, color: KbColors.teal600, size: 36),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title!, style: Theme.of(context).textTheme.titleLarge),
                      if (subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(subtitle!,
                              style: const TextStyle(color: KbColors.textMuted, fontSize: 13.5)),
                        ),
                    ]),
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
        padding: const EdgeInsets.symmetric(vertical: KbSpace.xl, horizontal: KbSpace.md),
        child: Column(children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(color: KbColors.teal50, shape: BoxShape.circle),
            child: Icon(icon, size: 30, color: KbColors.teal600),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: KbColors.textMuted, height: 1.5)),
          ),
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
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 400 ? 112 : 150,
            child: Text(label, style: const TextStyle(color: KbColors.textMuted, fontSize: 14)),
          ),
          Expanded(
            child: SelectableText(
                (value == null || value!.isEmpty) ? '—' : value!,
                style: const TextStyle(fontWeight: FontWeight.w600)),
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
          if (page > 1 || hasMore) ...[
            IconButton.outlined(
                tooltip: 'Previous page',
                onPressed: page > 1 ? () => onChanged(page - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Page $page',
                  style: const TextStyle(color: KbColors.textMuted, fontWeight: FontWeight.w600)),
            ),
            IconButton.outlined(
                tooltip: 'Next page',
                onPressed: hasMore ? () => onChanged(page + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded)),
          ],
        ],
      );
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: error ? Colors.white : KbColors.teal500, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ]),
      backgroundColor: error ? KbColors.error : KbColors.navy900,
    ));
}

Future<bool> confirm(BuildContext context,
    {required String title, required String message, String action = 'Confirm', bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: KbIconTile(danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
          color: danger ? KbColors.error : KbColors.teal600, size: 52),
      title: Text(title, textAlign: TextAlign.center),
      content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(message, textAlign: TextAlign.center)),
      actionsAlignment: MainAxisAlignment.center,
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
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
