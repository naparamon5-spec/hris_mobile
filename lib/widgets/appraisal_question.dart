import 'package:flutter/material.dart';

import '../data/appraisals.dart';
import '../theme/app_colors.dart';
import 'module_ui.dart';

/// One question on an appraisal form: the mark (or text / number), the comment,
/// and what the other raters answered once this person may see it.
class AppraisalQuestion extends StatefulWidget {
  const AppraisalQuestion({
    super.key,
    required this.question,
    required this.answer,
    required this.readOnly,
    required this.onChanged,
    this.reason = '',
    this.others = const [],
    this.onRemove,
  });

  final Question question;
  final Answer? answer;
  final bool readOnly;

  /// 'top' | 'low' when the chosen mark still needs a written reason.
  final String reason;
  final List<({String role, Answer answer})> others;
  final ValueChanged<Answer> onChanged;
  final VoidCallback? onRemove;

  @override
  State<AppraisalQuestion> createState() => _AppraisalQuestionState();
}

class _AppraisalQuestionState extends State<AppraisalQuestion> {
  Question get q => widget.question;
  Answer get _a => widget.answer ?? const Answer();

  static String _number(double? n) =>
      n == null ? '' : (n == n.roundToDouble() ? '${n.toInt()}' : '$n');

  String _shown(Answer a) => switch (q.type) {
        'rating' => a.isNa ? 'N/A' : q.optionOf(a)?.label ?? '—',
        'number' => _number(a.number),
        _ => a.text,
      };

  @override
  Widget build(BuildContext context) {
    final chosen = _a.isNa ? null : q.optionOf(widget.answer);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (q.helpText.isNotEmpty) Text(q.helpText, style: mutedText),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text.rich(TextSpan(
              text: q.label,
              style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink),
              children: [
                if (q.isRequired && !widget.readOnly)
                  const TextSpan(
                      text: ' *',
                      style: TextStyle(color: AppColors.defaultBrand)),
              ],
            )),
          ),
          if (widget.onRemove != null)
            IconButton(
                tooltip: 'Remove',
                onPressed: widget.onRemove,
                icon: const Icon(Icons.delete_outline_rounded,
                    size: 20, color: AppColors.inkSoft)),
        ]),
        if (_a.needsReview)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: NoteBox(
                'HR moved this to another form. Please check that your answer '
                'still fits.',
                color: AppColors.warning),
          ),
        const SizedBox(height: 10),
        if (widget.readOnly) ..._readOnly() else ..._editor(chosen),
        for (final o in widget.others)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(raterLabels[o.role] ?? o.role, style: mutedText),
                Text(_shown(o.answer),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppColors.ink)),
                if (o.answer.comment.isNotEmpty)
                  Text('“${o.answer.comment}”', style: mutedText),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _readOnly() {
    if (widget.answer == null) return const [];
    final text = _shown(_a);
    return [
      if (text.isNotEmpty)
        Text(text,
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink)),
      if (_a.comment.isNotEmpty) Text('“${_a.comment}”', style: mutedText),
    ];
  }

  List<Widget> _editor(ScaleOption? chosen) {
    switch (q.type) {
      case 'rating':
        return [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in q.marks)
              _Mark(o.label, chosen?.id == o.id,
                  () => widget.onChanged(_a.mark(o.id))),
            if (q.allowNa)
              _Mark('N/A', _a.isNa,
                  () => widget.onChanged(_a.mark(q.naOption?.id, na: true))),
          ]),
          if (chosen?.description.isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            Text(chosen!.description, style: mutedText),
          ],
          if (_a.optionId != null || _a.comment.isNotEmpty) ...[
            const SizedBox(height: 10),
            TextFormField(
              initialValue: _a.comment,
              onChanged: (v) => widget.onChanged(_a.withComment(v)),
              minLines: 1,
              maxLines: 5,
              maxLength: 10000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                counterText: '',
                hintText: switch (widget.reason) {
                  'top' => 'What earned this top mark?',
                  'low' => 'Explain this score',
                  _ => 'Comment (optional)',
                },
                errorText: switch (widget.reason) {
                  'top' => 'A top mark needs a reason.',
                  'low' => 'A low score needs a reason.',
                  _ => null,
                },
              ),
            ),
          ],
        ];
      case 'number':
        return [
          SizedBox(
            width: 160,
            child: TextFormField(
              initialValue: _number(_a.number),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (v) =>
                  widget.onChanged(_a.withNumber(double.tryParse(v.trim()))),
              decoration: const InputDecoration(hintText: '0'),
            ),
          ),
        ];
      case 'acknowledgement':
        return [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _a.text.isNotEmpty,
            onChanged: (v) => widget
                .onChanged(_a.withText(v ?? false ? 'Confirmed' : '')),
            title: const Text('I confirm',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ];
      default:
        return [
          TextFormField(
            initialValue: _a.text,
            onChanged: (v) => widget.onChanged(_a.withText(v)),
            minLines: 3,
            maxLines: 8,
            maxLength: 10000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                hintText: 'Type your answer', counterText: ''),
          ),
        ];
    }
  }
}

class _Mark extends StatelessWidget {
  const _Mark(this.label, this.on, this.onTap);
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? AppColors.ink : AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: on ? AppColors.ink : AppColors.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 50, minHeight: 46),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : AppColors.ink)),
              ),
            ),
          ),
        ),
      );
}
