// Small pieces shared by the appraisal, memo and directory screens.
import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/appraisals.dart';
import '../data/manila_date.dart';
import '../theme/app_colors.dart';
import 'ui.dart';

const mutedText = TextStyle(color: AppColors.inkSoft, fontSize: 12.5);
const cardTitle = TextStyle(
    fontSize: 15.5, fontWeight: FontWeight.w800, color: AppColors.ink);

/// What to tell the user about a failed call.
String errorText(Object e, String fallback) =>
    e is ApiException && e.message.isNotEmpty ? e.message : fallback;

class LookPill extends StatelessWidget {
  const LookPill(this.look, {super.key});
  final StatusLook look;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: look.color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(look.label,
            style: TextStyle(
                color: look.color, fontWeight: FontWeight.w700, fontSize: 11.5)),
      );
}

/// A tinted note inside a card or above a form.
class NoteBox extends StatelessWidget {
  const NoteBox(this.text, {super.key, this.color = AppColors.info});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13, height: 1.4, color: AppColors.ink)),
      );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: AppColors.inkSoft, fontSize: 13.5, height: 1.45)),
      );
}

/// A form field with its label above it.
class LabeledField extends StatelessWidget {
  const LabeledField(this.label, this.child, {super.key, this.help, this.warn});
  final String label;
  final Widget child;
  final String? help, warn;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink)),
            const SizedBox(height: 7),
            child,
            if (help?.isNotEmpty ?? false) ...[
              const SizedBox(height: 6),
              Text(help!, style: mutedText),
            ],
            if (warn?.isNotEmpty ?? false) ...[
              const SizedBox(height: 6),
              Text(warn!,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFA35A0B))),
            ],
          ],
        ),
      );
}

/// Looks like a text field; opens a list or a calendar when tapped.
class PickField extends StatelessWidget {
  const PickField({
    super.key,
    required this.value,
    required this.hint,
    required this.onTap,
    this.icon = Icons.expand_more_rounded,
    this.onClear,
  });
  final String value, hint;
  final VoidCallback onTap;
  final IconData icon;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.fieldFill,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.only(left: 18, right: 6),
              child: Row(children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(value.isEmpty ? hint : value,
                        style: TextStyle(
                            fontSize: 15,
                            color: value.isEmpty
                                ? AppColors.inkFaint
                                : AppColors.ink)),
                  ),
                ),
                if (value.isNotEmpty && onClear != null)
                  IconButton(
                      tooltip: 'Clear',
                      onPressed: onClear,
                      icon: const Icon(Icons.close_rounded,
                          size: 19, color: AppColors.inkSoft))
                else
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(icon, size: 20, color: AppColors.inkSoft),
                  ),
              ]),
            ),
          ),
        ),
      );
}

/// A calendar date field. Dates are "2026-12-16".
class DayField extends StatelessWidget {
  const DayField({
    super.key,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
  });
  final String value;
  final ValueChanged<String> onChanged;
  final String? first, last;

  @override
  Widget build(BuildContext context) => PickField(
        value: dayLabel(value),
        hint: 'Choose a date',
        icon: Icons.calendar_today_rounded,
        onClear: () => onChanged(''),
        onTap: () async {
          DateTime local(DateTime d) => DateTime(d.year, d.month, d.day);
          final from = local(parseDay(first) ?? DateTime.utc(2000));
          var to = local(parseDay(last) ?? DateTime.utc(2100, 12, 31));
          if (to.isBefore(from)) to = from;
          var start = local(parseDay(value) ?? parseDay(manilaToday())!);
          if (start.isBefore(from)) start = from;
          if (start.isAfter(to)) start = to;
          final picked = await showDatePicker(
              context: context,
              initialDate: start,
              firstDate: from,
              lastDate: to);
          if (picked != null) onChanged(toYmd(picked));
        },
      );
}

class PickOption<T> {
  const PickOption(this.value, this.label, [this.detail = '']);
  final T value;
  final String label, detail;
}

/// A searchable list in a sheet. Returns the chosen option, or null.
Future<PickOption<T>?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<PickOption<T>> options,
  T? selected,
  String empty = 'Nothing to choose from',
}) =>
    showPremiumBottomSheet<PickOption<T>>(
      context,
      isScrollControlled: true,
      builder: (_) => _PickSheet<T>(title, options, selected, empty),
    );

class _PickSheet<T> extends StatefulWidget {
  const _PickSheet(this.title, this.options, this.selected, this.empty);
  final String title, empty;
  final List<PickOption<T>> options;
  final T? selected;

  @override
  State<_PickSheet<T>> createState() => _PickSheetState<T>();
}

class _PickSheetState<T> extends State<_PickSheet<T>> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final words = _q.toLowerCase().split(RegExp(r'\s+'));
    final shown = widget.options
        .where((o) => words
            .every((w) => '${o.label} ${o.detail}'.toLowerCase().contains(w)))
        .toList();
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: (media.size.height - media.viewInsets.bottom) * 0.8),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Text(widget.title,
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink)),
              ),
              if (widget.options.length > 8)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v.trim()),
                    decoration: const InputDecoration(
                        hintText: 'Search',
                        prefixIcon: Icon(Icons.search_rounded)),
                  ),
                ),
              if (shown.isEmpty)
                EmptyNote(widget.options.isEmpty ? widget.empty : 'No matches')
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final o = shown[i];
                      return ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 20),
                        title: Text(o.label,
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w600)),
                        subtitle: o.detail.isEmpty
                            ? null
                            : Text(o.detail, style: mutedText),
                        trailing: o.value == widget.selected
                            ? Icon(Icons.check_rounded,
                                color: AppColors.brandRed)
                            : null,
                        onTap: () => Navigator.pop(context, o),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<Person?> pickPerson(
  BuildContext context, {
  required String title,
  required List<Person> people,
  String empty = 'Nobody to choose from',
}) async =>
    (await pickOption<Person>(
      context,
      title: title,
      empty: empty,
      options: [for (final p in people) PickOption(p, p.name, p.detail)],
    ))
        ?.value;

/// Asks for a reason (and, with [score], a number) and runs [onSubmit]. Stays
/// open with the message when that fails. Returns true when it worked.
Future<bool> showReasonDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required Future<void> Function(String reason, double? score) onSubmit,
  String label = 'Reason',
  bool required = true,
  int maxLength = 1000,
  ({double min, double max})? score,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReasonDialog(title, message, confirmLabel, label,
          required, maxLength, score, onSubmit),
    ) ??
    false;

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog(this.title, this.message, this.confirmLabel, this.label,
      this.required, this.maxLength, this.score, this.onSubmit);
  final String title, message, confirmLabel, label;
  final bool required;
  final int maxLength;
  final ({double min, double max})? score;
  final Future<void> Function(String, double?) onSubmit;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();
  final _score = TextEditingController();
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _reason.dispose();
    _score.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason.text.trim();
    final range = widget.score;
    final score = range == null ? null : double.tryParse(_score.text.trim());
    if (range != null &&
        (score == null || score < range.min || score > range.max)) {
      setState(() => _error =
          'Enter a score from ${scoreText(range.min)} to ${scoreText(range.max)}.');
      return;
    }
    if (widget.required && reason.isEmpty) {
      setState(() => _error = 'Please give a reason.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await widget.onSubmit(reason, score);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e, 'Unable to save. Please try again.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          scrollable: true,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(widget.title,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.message,
                  style: const TextStyle(
                      fontSize: 14, height: 1.4, color: AppColors.inkSoft)),
              const SizedBox(height: 14),
              if (widget.score != null) ...[
                TextField(
                  controller: _score,
                  enabled: !_busy,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(hintText: 'New score'),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _reason,
                enabled: !_busy,
                minLines: 2,
                maxLines: 4,
                maxLength: widget.maxLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    hintText: widget.label, counterText: ''),
              ),
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(_error,
                    style: const TextStyle(
                        color: AppColors.defaultBrand,
                        fontWeight: FontWeight.w600,
                        fontSize: 13)),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context, false),
                child: const Text('Back')),
            TextButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Please wait…' : widget.confirmLabel)),
          ],
        ),
      );
}

/// Who did what and when, newest first, in a sheet.
Future<void> showHistorySheet(
  BuildContext context, {
  required Future<List<HistoryEvent>> Function() load,
  required String Function(HistoryEvent) describe,
}) =>
    showPremiumBottomSheet<void>(
      context,
      isScrollControlled: true,
      builder: (_) => _HistorySheet(load, describe),
    );

class _HistorySheet extends StatefulWidget {
  const _HistorySheet(this.load, this.describe);
  final Future<List<HistoryEvent>> Function() load;
  final String Function(HistoryEvent) describe;

  @override
  State<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<_HistorySheet> {
  late final _events = widget.load();

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75),
          child: FutureBuilder<List<HistoryEvent>>(
            future: _events,
            builder: (context, snap) {
              if (snap.hasError) {
                return EmptyNote(
                    errorText(snap.error!, 'Unable to load the history.'));
              }
              if (!snap.hasData) return const EmptyNote('Loading…');
              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  const Text('History', style: cardTitle),
                  const SizedBox(height: 14),
                  if (snap.data!.isEmpty) const EmptyNote('Nothing yet.'),
                  for (final e in snap.data!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.describe(e),
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink)),
                          Text('${e.actor}, ${manilaDate(e.at, time: true)}',
                              style: mutedText),
                          if (e.payload['warnings'] is List)
                            for (final w in e.payload['warnings'] as List)
                              Text('$w', style: mutedText),
                          if ('${e.payload['reason'] ?? ''}'.isNotEmpty)
                            Text('Reason: ${e.payload['reason']}',
                                style: mutedText),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
}
