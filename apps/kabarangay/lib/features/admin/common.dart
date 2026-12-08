import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';

/// Search box that reports its text after the user stops typing.
class SearchBox extends StatefulWidget {
  const SearchBox({super.key, required this.hint, required this.onChanged, this.width = 320});
  final String hint;
  final ValueChanged<String> onChanged;
  final double width;

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.width,
        child: TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: widget.hint,
            isDense: true,
          ),
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 400), () => widget.onChanged(v));
          },
        ),
      );
}

/// Compact dropdown used in filter bars. A null value means "All".
class FilterDropdown extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width = 220,
  });

  final String label;
  final String? value;
  final Map<String, String> options;
  final ValueChanged<String?> onChanged;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: DropdownButtonFormField<String?>(
          initialValue: value,
          isExpanded: true,
          isDense: true,
          decoration: InputDecoration(labelText: label, isDense: true),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('All')),
            for (final e in options.entries)
              DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
          ],
          onChanged: onChanged,
        ),
      );
}

/// Small coloured pill (e.g. priority).
class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => StatusBadge(label: text, color: color);
}

/// Vertical status timeline built from `history` entries.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.history, required this.labelOf});
  final List<dynamic> history;
  final String Function(String code) labelOf;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < history.length; i++)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                width: 28,
                child: Column(children: [
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: i == history.length - 1 ? KbColors.teal600 : Colors.white,
                      border: Border.all(color: KbColors.teal600, width: 2),
                      shape: BoxShape.circle,
                    ),
                  ),
                  if (i < history.length - 1)
                    Expanded(child: Container(width: 2, color: KbColors.border)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: KbSpace.md),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(labelOf(history[i]['toStatus'] as String),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                        '${formatDateTime(history[i]['createdAt'])}'
                        '${history[i]['actor'] != null ? ' · by ${history[i]['actor']}' : ''}',
                        style: const TextStyle(color: KbColors.textMuted, fontSize: 13)),
                    if (history[i]['remarks'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('“${history[i]['remarks']}”'),
                      ),
                  ]),
                ),
              ),
            ]),
          ),
      ]);
}

/// Shows a photo that requires the session token to download.
class ProtectedImage extends StatelessWidget {
  const ProtectedImage({super.key, required this.api, required this.path});
  final ApiClient api;
  final String path;

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: api.getBytes(path),
        builder: (context, snap) {
          Widget child;
          if (snap.hasData) {
            child = GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(snap.data!))),
              ),
              child: Image.memory(snap.data!, fit: BoxFit.cover),
            );
          } else if (snap.hasError) {
            child = const Center(child: Icon(Icons.broken_image_outlined));
          } else {
            child = const Center(child: CircularProgressIndicator(strokeWidth: 2));
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(KbSpace.radiusSm),
            child: Container(
                width: 160, height: 120, color: KbColors.background, child: child),
          );
        },
      );
}

/// Table-like list row used by the management pages.
class ListRow extends StatelessWidget {
  const ListRow({super.key, required this.onTap, required this.children});
  final VoidCallback? onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: KbColors.teal50.withValues(alpha: 0.6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: KbSpace.md, vertical: 14),
            decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: KbColors.border))),
            child: Row(children: [
              ...children,
              if (onTap != null) ...[
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded, color: KbColors.textFaint, size: 20),
              ],
            ]),
          ),
        ),
      );
}

class HeaderRow extends StatelessWidget {
  const HeaderRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: KbSpace.md, vertical: 11),
        decoration: BoxDecoration(
          color: KbColors.surfaceAlt,
          border: Border.all(color: KbColors.border),
          borderRadius: BorderRadius.circular(KbSpace.radiusXs),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
              color: KbColors.textMuted,
              fontWeight: FontWeight.w700,
              fontSize: 12,
              letterSpacing: 0.6),
          child: Row(children: [...children, const SizedBox(width: 28)]),
        ),
      );
}

/// Informational note on whether a document must be paid for. Payment is
/// made in person at the barangay office; this is not a button.
class PaymentNote extends StatelessWidget {
  const PaymentNote(this.requiresPayment, {super.key, this.amount});
  final bool requiresPayment;

  /// The fee (a number from the API), shown with the badge when set.
  final Object? amount;

  @override
  Widget build(BuildContext context) {
    final fee = requiresPayment ? feeAmountOf(amount) : null;
    return Tooltip(
      message: requiresPayment ? 'Paid in person at the barangay office' : 'No payment needed',
      child: StatusBadge(
        label: !requiresPayment
            ? 'Free of Charge'
            : fee == null
                ? 'Payment Required'
                : 'Payment Required · ${formatPeso(fee)}',
        color: requiresPayment ? KbColors.warning : KbColors.success,
      ),
    );
  }
}
