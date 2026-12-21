import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/appraisal_form.dart';
import '../data/appraisals.dart';
import '../data/manila_date.dart';
import '../theme/app_colors.dart';
import '../widgets/appraisal_hr_actions.dart';
import '../widgets/appraisal_question.dart';
import '../widgets/module_ui.dart';
import '../widgets/secure_screen.dart';
import '../widgets/ui.dart';

/// One appraisal, as this person may see it: rate, read the result, sign off.
/// The server already left out everything else.
class AppraisalScreen extends StatefulWidget {
  const AppraisalScreen({super.key, required this.id, this.api});
  final String id;
  final AppraisalApi? api;

  @override
  State<AppraisalScreen> createState() => _AppraisalScreenState();
}

class _AppraisalScreenState extends State<AppraisalScreen>
    with WidgetsBindingObserver {
  late final _api = widget.api ?? AppraisalApi();
  late final _c = AppraisalFormController(widget.id, api: _api);
  final _anchors = <String, GlobalKey>{};
  final _scroll = ScrollController();
  final _ack = TextEditingController();
  bool _busy = false;
  bool _showAll = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.dispose();
    _scroll.dispose();
    _ack.dispose();
    super.dispose();
  }

  /// Leaving the app may end it, so don't wait for the autosave.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _c.hasUnsaved) {
      unawaited(_c.save());
    }
  }

  GlobalKey _anchor(String id) => _anchors.putIfAbsent(id, GlobalKey.new);

  void _goTo(String? id) {
    final target = id == null ? null : _anchors[id]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target,
          duration: const Duration(milliseconds: 250), alignment: 0.05);
    }
  }

  Future<bool> _act(Future<String> Function() run, String done) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final problem = await run();
    if (!mounted) return false;
    setState(() => _busy = false);
    await showToast(context, problem.isEmpty ? done : problem,
        isSuccess: problem.isEmpty);
    return problem.isEmpty;
  }

  Future<void> _leave() async {
    final nav = Navigator.of(context);
    if (await _c.save()) {
      if (mounted) nav.pop();
      return;
    }
    if (!mounted) return;
    final leave = await showConfirmDialog(context,
        title: 'Leave without saving?',
        message: 'Your latest answers are not saved. ${_c.saveError}',
        confirmLabel: 'Leave',
        cancelLabel: 'Stay',
        destructive: true);
    if (leave && mounted) nav.pop();
  }

  Future<void> _submit() async {
    final name = _c.form!.appraisal.employee.name;
    final ok = await showConfirmDialog(context,
        title: 'Submit your rating?',
        message: _c.role == 'self'
            ? "You can't change it afterwards unless HR reopens it."
            : "Your rating of $name can't be changed afterwards unless HR "
                'reopens it.',
        confirmLabel: 'Submit',
        cancelLabel: 'Not yet');
    if (ok && await _act(_c.submit, 'Your rating was sent.') && mounted) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  Future<void> _addIndicator(FormSection s) async {
    await showReasonDialog(context,
        title: 'Add an indicator',
        message: '${s.title}: what is this employee rated on?',
        label: 'Close month-end within 3 working days',
        confirmLabel: 'Add',
        maxLength: 500, onSubmit: (label, _) async {
      final problem = await _c.addIndicator(s.id, label);
      if (problem.isNotEmpty) throw ApiException(problem);
    });
  }

  Future<void> _removeIndicator(Question q) async {
    final ok = await showConfirmDialog(context,
        title: 'Remove this indicator?',
        message: '“${q.label}” and any answers to it will be removed.',
        confirmLabel: 'Remove',
        destructive: true);
    if (ok) await _act(() => _c.removeIndicator(q.id), 'Indicator removed.');
  }

  @override
  Widget build(BuildContext context) {
    return SecureScreen(
      child: ListenableBuilder(
        listenable: _c,
        builder: (context, _) => PopScope(
          canPop: !_c.hasUnsaved && !_c.saving,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _leave();
          },
          child: Scaffold(
            appBar: AppBar(title: const Text('Appraisal')),
            body: SafeArea(top: false, child: _body()),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final f = _c.form;
    if (f == null) {
      if (_c.loading) {
        return Center(
            child: CircularProgressIndicator(color: AppColors.brandRed));
      }
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          EmptyNote(_c.error),
          TextButton(onPressed: _c.load, child: const Text('Try again')),
        ]),
      );
    }
    final a = f.appraisal;
    final comments = a.raters
        .where((r) =>
            r.overallComment.isNotEmpty && !(_c.editable && r.id == f.raterId))
        .toList();
    return SingleChildScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(f),
          if (a.canManage) ...[
            const SizedBox(height: 12),
            AppraisalHrActions(
              api: _api,
              form: f,
              onChanged: _c.load,
              onRemoved: () => Navigator.of(context).pop(),
            ),
          ],
          if (a.released && a.displayScore != null) ...[
            const SizedBox(height: 12),
            _result(a),
          ],
          for (final s in f.sections) ...[
            const SizedBox(height: 12),
            _section(f, s),
          ],
          if (_c.editable || comments.isNotEmpty) ...[
            const SizedBox(height: 12),
            _overall(comments),
          ],
          if (_c.editable) ...[const SizedBox(height: 12), _finish()],
        ],
      ),
    );
  }

  Widget _head(AppraisalForm f) {
    final a = f.appraisal;
    final notice = a.released
        ? ''
        : f.myStatus == 'submitted'
            ? 'You submitted your rating. ${appraisalStatus(a.status).label}.'
            : f.blockedReason.isNotEmpty
                ? f.blockedReason
                : a.selfHidden
                    ? "${a.employee.name}'s own rating stays hidden until they submit it."
                    : '';
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a.isSubject ? f.cycle.name : a.employee.name,
              style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink)),
          const SizedBox(height: 3),
          Text(
              a.isSubject
                  ? f.cycle.period
                  : [a.employee.detail, f.cycle.name]
                      .where((s) => s.isNotEmpty)
                      .join(' · '),
              style: mutedText),
          for (final r in a.raters) ...[
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(raterLabels[r.role] ?? r.role, style: mutedText),
                    Text(r.name,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              LookPill(raterStatus(r.status)),
            ]),
          ],
          if (notice.isNotEmpty) ...[
            const SizedBox(height: 14),
            NoteBox(notice),
          ],
        ],
      ),
    );
  }

  Widget _result(Appraisal a) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a.isSubject ? 'Your result' : 'Result', style: mutedText),
          Text(scoreText(a.displayScore),
              style: TextStyle(
                  fontSize: 40,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.brandRed)),
          Text(
              [a.grade, 'out of ${scoreText(a.scoreMax)}']
                  .where((s) => s.isNotEmpty)
                  .join(', '),
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: AppColors.ink)),
          if (a.isOverridden) ...[
            const SizedBox(height: 10),
            Text('Adjusted by HR: ${a.overrideReason}', style: mutedText),
          ],
          const SizedBox(height: 14),
          if (a.isSubject && a.acknowledgedAt == null) ...[
            const Text(
                'Please confirm that you have seen this result. This does not '
                "mean you agree: add a comment if you don't.",
                style: TextStyle(
                    fontSize: 13.5, height: 1.4, color: AppColors.ink)),
            const SizedBox(height: 10),
            TextField(
              controller: _ack,
              minLines: 2,
              maxLines: 5,
              maxLength: 10000,
              decoration: const InputDecoration(
                  hintText: 'Comment (optional)', counterText: ''),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _busy
                  ? null
                  : () => _act(() => _c.acknowledge(_ack.text.trim()),
                      'Result acknowledged.'),
              child: const Text('Acknowledge'),
            ),
          ] else if (a.acknowledgedAt != null)
            Text(
                'Acknowledged by ${a.employee.name} on '
                '${manilaDate(a.acknowledgedAt)}.'
                '${a.acknowledgementComment.isEmpty ? '' : '\n“${a.acknowledgementComment}”'}',
                style: mutedText)
          else
            Text('Waiting for ${a.employee.name} to acknowledge.',
                style: mutedText),
        ],
      ),
    );
  }

  Widget _section(AppraisalForm f, FormSection s) {
    final roles = {for (final r in f.appraisal.raters) r.id: r.role};
    final canAdd = s.allowsCustomItems && _c.canEditIndicators;
    return SoftCard(
      key: _anchor(s.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.title, style: cardTitle),
          const SizedBox(height: 2),
          Text(
              s.isScored
                  ? '${(s.weight ?? 0).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}% of the score'
                  : 'Not scored',
              style: mutedText),
          if (s.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(s.description, style: mutedText),
          ],
          if (s.guide.isNotEmpty) _Guide(s.guide),
          for (final q in s.questions) ...[
            const Divider(height: 28),
            KeyedSubtree(
              key: _anchor(q.id),
              child: AppraisalQuestion(
                key: ValueKey('${q.id}-${_c.loads}'),
                question: q,
                answer: _c.isMine(q) ? _c.answers[q.id] : null,
                readOnly: !_c.editable || !_c.isMine(q),
                reason: _c.editable && _c.isMine(q) ? _c.needsReason(q) : '',
                others: [
                  for (final x in f.appraisal.answers)
                    if (x.questionId == q.id && x.raterId != f.raterId)
                      (role: roles[x.raterId] ?? '', answer: x),
                ],
                onChanged: (x) => _c.setAnswer(q.id, x),
                onRemove: q.isCustom && _c.canEditIndicators && !_busy
                    ? () => _removeIndicator(q)
                    : null,
              ),
            ),
          ],
          if (s.questions.isEmpty) ...[
            const SizedBox(height: 12),
            Text(
                canAdd
                    ? 'No indicators yet. Add what this employee is rated on.'
                    : 'No indicators yet. The immediate head adds them for '
                        'each employee.',
                style: mutedText),
          ],
          if (canAdd) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _addIndicator(s),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Add indicator'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _overall(List<Rater> comments) => SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Overall comment', style: cardTitle),
            if (_c.editable) ...[
              const SizedBox(height: 10),
              TextFormField(
                key: ValueKey('overall-${_c.loads}'),
                initialValue: _c.overallComment,
                onChanged: _c.setOverall,
                minLines: 3,
                maxLines: 8,
                maxLength: 10000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    hintText: 'Anything to add for the record (optional)',
                    counterText: ''),
              ),
            ],
            for (final r in comments) ...[
              const SizedBox(height: 12),
              Text(raterLabels[r.role] ?? r.role, style: mutedText),
              Text(r.overallComment,
                  style: const TextStyle(
                      fontSize: 14, height: 1.4, color: AppColors.ink)),
            ],
          ],
        ),
      );

  Widget _finish() {
    final p = _c.progress;
    final left = _c.blockers;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: p.total == 0 ? 1 : p.done / p.total,
              minHeight: 8,
              color: AppColors.success,
              backgroundColor: AppColors.line,
            ),
          ),
          const SizedBox(height: 8),
          Text('${p.done} of ${p.total} required answered',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink)),
          Row(children: [
            Expanded(
              child: Text(_c.saveLabel,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: _c.saveError.isEmpty
                          ? AppColors.inkSoft
                          : AppColors.defaultBrand)),
            ),
            if (_c.saveError.isNotEmpty)
              TextButton(onPressed: _c.save, child: const Text('Try again')),
          ]),
          if (left.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Left to do before you can submit',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink)),
            for (final b in _showAll ? left : left.take(4))
              InkWell(
                onTap: b.anchor == null ? null : () => _goTo(b.anchor),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text('• ${b.text}',
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: b.anchor == null
                              ? AppColors.ink
                              : AppColors.brandRed)),
                ),
              ),
            if (left.length > 4 && !_showAll)
              TextButton(
                  onPressed: () => setState(() => _showAll = true),
                  child: Text('Show ${left.length - 4} more')),
          ],
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _busy || left.isNotEmpty ? null : _submit,
            child: Text(_busy ? 'Please wait…' : 'Submit'),
          ),
        ],
      ),
    );
  }
}

/// What each mark means, folded away until asked for.
class _Guide extends StatefulWidget {
  const _Guide(this.marks);
  final List<ScaleOption> marks;

  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text('What each mark means',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brandRed)),
                ),
                Icon(
                    _open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: AppColors.brandRed),
              ]),
            ),
          ),
          if (_open)
            for (final o in widget.marks)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 34),
                      child: Text('${o.label} ',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink)),
                    ),
                    Expanded(child: Text(o.description, style: mutedText)),
                  ],
                ),
              ),
        ],
      );
}
