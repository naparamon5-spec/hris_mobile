import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/appraisals.dart';
import '../theme/app_colors.dart';
import 'module_ui.dart';
import 'ui.dart';

/// HR's actions on one appraisal. Moving someone to another form is only on the
/// website.
class AppraisalHrActions extends StatefulWidget {
  const AppraisalHrActions({
    super.key,
    required this.api,
    required this.form,
    required this.onChanged,
    required this.onRemoved,
  });

  final AppraisalApi api;
  final AppraisalForm form;
  final Future<void> Function() onChanged;
  final VoidCallback onRemoved;

  @override
  State<AppraisalHrActions> createState() => _AppraisalHrActionsState();
}

class _AppraisalHrActionsState extends State<AppraisalHrActions> {
  bool _busy = false;

  Appraisal get a => widget.form.appraisal;
  AppraisalCycle get cycle => widget.form.cycle;
  bool get _released => a.releasedAt != null;

  String get _status {
    if (_released) {
      return 'Results are released. Reopen a rating to change anything.';
    }
    final missing = [
      if (a.rater('supervisor') == null) 'an immediate head',
      if (cycle.hrReviewRequired && a.rater('hr') == null) 'an HR rater',
    ];
    return missing.isEmpty
        ? '${appraisalStatus(a.status).label}.'
        : 'Still needs ${missing.join(' and ')}.';
  }

  /// Same rule as the server's releaseProblem.
  bool get _ready =>
      const ['calibration', 'hr_review', 'supervisor_submitted']
          .contains(a.status) &&
      (!cycle.hrReviewRequired || a.rater('hr')?.status == 'submitted') &&
      a.displayScore != null;

  List<PickOption<String>> get _actions {
    bool can(String role) => !_released && a.rater(role)?.status != 'submitted';
    return [
      if (_ready) const PickOption('release', 'Release result'),
      if (can('supervisor'))
        PickOption(
            'supervisor',
            a.rater('supervisor') == null
                ? 'Assign immediate head'
                : 'Change immediate head'),
      if (can('hr'))
        PickOption('hr',
            a.rater('hr') == null ? 'Assign HR rater' : 'Change HR rater'),
      if (cycle.status == 'active' && a.raters.any((r) => r.status != 'reopened'))
        const PickOption('reopen', 'Reopen a rating'),
      if (!_released && a.computedScore != null)
        const PickOption('override', 'Adjust score'),
      if (!_released && a.isOverridden)
        const PickOption('clear', 'Undo adjustment'),
      const PickOption('history', 'History'),
      if (!_released) const PickOption('remove', 'Remove from cycle'),
    ];
  }

  Future<void> _done(String message) async {
    await widget.onChanged();
    if (mounted) await showToast(context, message);
  }

  /// Runs a call that has no dialog of its own to show a problem in.
  Future<void> _direct(Future<String> Function() call) async {
    setState(() => _busy = true);
    try {
      final message = await call();
      if (mounted) await _done(message);
    } catch (e) {
      if (mounted) {
        await showToast(context, errorText(e, 'Unable to save.'),
            isSuccess: false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose() async {
    final action = await pickOption<String>(context,
        title: 'HR actions', options: _actions);
    if (action == null || !mounted) return;
    switch (action.value) {
      case 'release':
        final ok = await showConfirmDialog(context,
            title: 'Release this result?',
            message: '${a.employee.name} is notified and can see the score '
                "and everyone's comments.",
            confirmLabel: 'Release',
            cancelLabel: 'Not yet');
        if (ok) {
          await _direct(() async {
            final r = await widget.api.release(cycle.id, [a.id]);
            if (r.done == 0) {
              throw ApiException(r.skipped.join('\n'));
            }
            return 'Result released.';
          });
        }
      case 'supervisor' || 'hr':
        await _assign(action.value);
      case 'reopen':
        await _reopen();
      case 'override':
        final ok = await showReasonDialog(context,
            title: 'Adjust the score',
            message: 'The calculated score is ${scoreText(a.computedScore)}. '
                'It is kept in the history. The employee sees your reason.',
            confirmLabel: 'Save score',
            score: (min: a.scoreMin, max: a.scoreMax),
            onSubmit: (reason, score) => widget.api
                .manage(a.id, 'override', {'score': score, 'reason': reason}));
        if (ok && mounted) await _done('Score saved.');
      case 'clear':
        final ok = await showConfirmDialog(context,
            title: 'Undo the adjustment?',
            message: 'The score goes back to the calculated '
                '${scoreText(a.computedScore)}.',
            confirmLabel: 'Undo it');
        if (ok) {
          await _direct(() async {
            await widget.api.manage(a.id, 'override/clear');
            return 'Adjustment removed.';
          });
        }
      case 'history':
        await showHistorySheet(context,
            load: () => widget.api.events(a.id), describe: _describe);
      case 'remove':
        final ok = await showReasonDialog(context,
            title: 'Remove from this cycle',
            message: "${a.employee.name}'s appraisal and every answer in it "
                "will be deleted. This can't be undone.",
            confirmLabel: 'Remove',
            maxLength: 300,
            onSubmit: (reason, _) =>
                widget.api.manage(a.id, 'remove', {'reason': reason}));
        if (ok && mounted) widget.onRemoved();
    }
  }

  Future<void> _assign(String role) async {
    final current = a.rater(role);
    if (current != null && current.status != 'pending') {
      final ok = await showConfirmDialog(context,
          title: 'Change this rater?',
          message: '${current.name} has started. Their answers will be '
              'archived and the new rater starts fresh.',
          confirmLabel: 'Continue');
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    List<Person> people;
    try {
      people = await widget.api.people(cycle.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showToast(context, errorText(e, 'Unable to load the list.'),
          isSuccess: false);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final person = await pickPerson(context,
        title: role == 'hr' ? 'Who in HR rates them' : 'Who rates them',
        empty: role == 'hr'
            ? 'Nobody is in an HR department'
            : 'Nobody to choose from',
        people: people
            .where((p) =>
                p.id != a.employee.id &&
                p.id != current?.employeeId &&
                (role != 'hr' || p.isHr))
            .toList());
    if (person == null || !mounted) return;
    await _direct(() async {
      await widget.api.manage(
          a.id, 'assign-rater', {'role': role, 'employeeId': person.id});
      return '${raterLabels[role]} saved.';
    });
  }

  Future<void> _reopen() async {
    final role = await pickOption<String>(context,
        title: 'Rating to reopen',
        options: [
          for (final r in a.raters)
            if (r.status != 'reopened')
              PickOption(r.role, '${raterLabels[r.role]}: ${r.name}',
                  raterStatus(r.status).label),
        ]);
    if (role == null || !mounted) return;
    final ok = await showReasonDialog(context,
        title: 'Reopen a rating',
        message: _released
            ? 'This result is already released. Reopening hides it again, and '
                '${a.employee.name} will have to acknowledge it again.'
            : '${role.label} can change their answers again.',
        label: 'Reason (the rater sees this)',
        confirmLabel: 'Reopen',
        required: false,
        maxLength: 300,
        onSubmit: (reason, _) => widget.api
            .manage(a.id, 'reopen', {'role': role.value, 'reason': reason}));
    if (ok && mounted) await _done('Rating reopened.');
  }

  static String _describe(HistoryEvent e) {
    final who = raterLabels['${e.payload['role']}'] ?? 'Rating';
    double? score(String key) =>
        double.tryParse('${e.payload[key]}');
    return switch (e.type) {
      'generated' => 'Added to the cycle',
      'submitted' => '$who submitted',
      'reopened' => '$who rating reopened',
      'overridden' => 'Score adjusted to ${scoreText(score('score'))}',
      'override_cleared' => 'Score adjustment undone',
      'rater_assigned' =>
        '$who ${e.payload['from'] == null ? 'assigned' : 'changed'}',
      'released' => 'Result released',
      'acknowledged' => 'Result acknowledged',
      'version_changed' => 'Form changed',
      _ => e.type.replaceAll('_', ' '),
    };
  }

  @override
  Widget build(BuildContext context) => SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('For HR', style: cardTitle),
            const SizedBox(height: 3),
            Text(_status,
                style: const TextStyle(
                    color: AppColors.inkSoft, fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _choose,
              icon: const Icon(Icons.tune_rounded, size: 20),
              label: Text(_busy ? 'Please wait…' : 'HR actions'),
            ),
          ],
        ),
      );
}
