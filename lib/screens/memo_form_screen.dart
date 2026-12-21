import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/appraisals.dart';
import '../data/manila_date.dart';
import '../data/memos.dart';
import '../theme/app_colors.dart';
import '../widgets/module_ui.dart';
import '../widgets/ui.dart';

/// Write a memo, or change a draft. It only saves a draft and closes with it:
/// issuing happens on the memo's own page.
class MemoFormScreen extends StatefulWidget {
  const MemoFormScreen({
    super.key,
    this.id,
    this.follows,
    this.minReplyDays = 0,
    this.api,
  });

  /// The draft to change; null for a new memo.
  final String? id;

  /// A new memo that follows this one.
  final String? follows;
  final int minReplyDays;
  final MemoApi? api;

  @override
  State<MemoFormScreen> createState() => _MemoFormScreenState();
}

class _MemoFormScreenState extends State<MemoFormScreen> {
  late final _api = widget.api ?? MemoApi();
  final _today = manilaToday();

  final _offense = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  final _remarks = TextEditingController();
  Person? _person;
  String _typeId = '', _violationId = '', _follows = '';
  late String _memoDate = _today;
  String _incident = '', _due = '', _from = '', _to = '';

  List<Person> _people = const [];
  List<MemoEntry> _types = const [], _violations = const [];
  String _updatedAt = '';
  bool _loading = true, _busy = false;
  String _loadError = '', _error = '', _clean = '';

  MemoHistory? _history;
  String _historyError = '';
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_offense, _subject, _body, _remarks]) {
      c.dispose();
    }
    super.dispose();
  }

  MemoEntry? get _type => _types.where((t) => t.id == _typeId).firstOrNull;
  MemoEntry? get _violation =>
      _violations.where((v) => v.id == _violationId).firstOrNull;

  Json get _values => {
        'employeeId': _person?.id ?? '',
        'typeId': _typeId,
        'violationId': _violationId,
        'offenseNo': _offense.text.trim(),
        'memoDate': _memoDate,
        'incidentDate': _incident,
        'subject': _subject.text,
        'body': _body.text,
        'remarks': _remarks.text,
        'replyDue': _due,
        'suspensionFrom': _from,
        'suspensionTo': _to,
        'relatedMemoId': _follows,
      };
  bool get _dirty =>
      !_loading && _loadError.isEmpty && '$_values' != _clean;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = '';
    });
    try {
      final source = widget.id ?? widget.follows;
      final (people, types, violations, memo) = await (
        _api.employees(),
        _api.types(),
        _api.violations(),
        source == null ? Future<Memo?>.value() : _api.get(source),
      ).wait;
      if (!mounted) return;
      _people = people;
      _types = types;
      _violations = violations;
      if (memo != null) {
        // A draft may be about someone who has left since.
        _person = people.where((p) => p.id == memo.employee.id).firstOrNull ??
            (widget.id == null ? null : memo.employee);
        _violationId = memo.violation?.id ?? '';
        _incident = memo.incidentDate;
        if (widget.id == null) {
          _follows = _person == null ? '' : memo.id;
        } else {
          _follows = memo.relatedMemoId;
          _typeId = memo.type?.id ?? '';
          _offense.text = memo.offenseNo == null ? '' : '${memo.offenseNo}';
          _memoDate = memo.memoDate;
          _subject.text = memo.subject;
          _body.text = memo.body;
          _remarks.text = memo.remarks;
          _due = memo.replyDue;
          _from = memo.suspensionFrom;
          _to = memo.suspensionTo;
          _updatedAt = memo.updatedAt;
        }
      }
      _clean = '$_values';
      _loadHistory();
    } on ParallelWaitError catch (e) {
      final (a, b, c, d) = e.errors as (
        AsyncError?,
        AsyncError?,
        AsyncError?,
        AsyncError?
      );
      _loadError = errorText(
          (a ?? b ?? c ?? d)?.error ?? e, 'Unable to open this memo.');
    } catch (e) {
      _loadError = errorText(e, 'Unable to open this memo.');
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Their earlier memos and the suggested offense level.
  Future<void> _loadHistory() async {
    final person = _person;
    if (person == null) return;
    final turn = ++_turn;
    try {
      final r = await _api.history(person.id,
          violationId: _violationId,
          asOf: _memoDate,
          relatedMemoId: _follows,
          excludeId: widget.id ?? '');
      if (!mounted || turn != _turn) return;
      setState(() {
        _history = r;
        _historyError = '';
      });
    } catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        // An offense count from before the change would be wrong now.
        _history = null;
        _historyError = errorText(e, 'Unable to load their earlier memos.');
      });
    }
  }

  void _set(void Function() change, {bool history = false}) {
    setState(change);
    if (history) _loadHistory();
  }

  Future<void> _pickEmployee() async {
    final p = await pickPerson(context, title: 'Employee', people: _people);
    if (p == null || p.id == _person?.id || !mounted) return;
    _set(() {
      _person = p;
      _follows = '';
      _offense.clear();
      _history = null;
    }, history: true);
  }

  Future<void> _pickType() async {
    final t = await pickOption<String>(context,
        title: 'Memo type',
        selected: _typeId,
        options: [
          for (final t in _types)
            if (t.isActive || t.id == _typeId)
              PickOption(t.id, t.name, t.description)
        ]);
    if (t == null || !mounted) return;
    _set(() {
      _typeId = t.value;
      // A Notice to Explain starts with the shortest allowed deadline.
      if (_type!.hasReplyDeadline && _due.isEmpty && _memoDate.isNotEmpty) {
        _due = addDays(
            _memoDate, widget.minReplyDays > 0 ? widget.minReplyDays : 1);
      }
    });
  }

  Future<void> _pickViolation() async {
    final v = await pickOption<String>(context,
        title: 'Violation',
        selected: _violationId,
        options: [
          for (final v in _violations)
            if (v.isActive || v.id == _violationId)
              PickOption(v.id, v.name, v.category)
        ]);
    if (v == null || !mounted) return;
    _set(() => _violationId = v.value, history: true);
  }

  String _memoLabel(Memo m) => [m.number, m.type?.name ?? '', dayLabel(m.memoDate)]
      .where((s) => s.isNotEmpty)
      .join(', ');

  List<Memo> get _followable => (_history?.memos ?? [])
      .where((m) => m.id != widget.id && (m.isIssued || m.id == _follows))
      .toList();

  Future<void> _pickFollows() async {
    final m = await pickOption<String>(context,
        title: 'Follows an earlier memo',
        selected: _follows,
        options: [
          const PickOption('', 'No'),
          for (final m in _followable) PickOption(m.id, _memoLabel(m), m.subject),
        ]);
    if (m == null || !mounted) return;
    _set(() => _follows = m.value, history: true);
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final memo = await _api.save(widget.id, {
        ..._values,
        if (widget.id != null) 'updatedAt': _updatedAt,
      });
      if (mounted) Navigator.of(context).pop(memo);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e, 'Unable to save the memo.');
        });
      }
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    final nav = Navigator.of(context);
    final ok = !_dirty ||
        await showConfirmDialog(context,
            title: 'Leave without saving?',
            message: 'What you changed in this memo will be lost.',
            confirmLabel: 'Leave',
            cancelLabel: 'Stay',
            destructive: true);
    if (ok && mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) => PopScope<Memo>(
        // Typing doesn't rebuild this page, so always check on the way out.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: Scaffold(
          appBar:
              AppBar(title: Text(widget.id == null ? 'New memo' : 'Edit draft')),
          body: SafeArea(top: false, child: _content()),
        ),
      );

  Widget _content() {
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(color: AppColors.brandRed));
    }
    if (_loadError.isNotEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          EmptyNote(_loadError),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    }
    final type = _type;
    final offenses = _violationId.isEmpty ? null : _history?.offenses;
    final followable = _followable;
    final person = _person;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
              'Employee',
              PickField(
                  value: person?.name ?? '',
                  hint: 'Choose an employee',
                  onTap: _pickEmployee),
              help: person?.detail),
          if (person != null) ...[
            LabeledField(
                'Memo type',
                PickField(
                    value: type?.name ?? '',
                    hint: 'Choose a type',
                    onTap: _pickType),
                help: type?.description),
            if (followable.isNotEmpty)
              LabeledField(
                  'Follows an earlier memo',
                  PickField(
                      value: followable
                              .where((m) => m.id == _follows)
                              .map(_memoLabel)
                              .firstOrNull ??
                          '',
                      hint: 'No',
                      onTap: _pickFollows),
                  warn: (type?.needsPriorNotice ?? false) && _follows.isEmpty
                      ? 'A ${type!.name} should follow a Notice to Explain.'
                      : null),
            if (type?.needsViolation ?? false)
              LabeledField(
                  'Violation',
                  PickField(
                      value: _violation?.name ?? '',
                      hint: 'Choose a violation',
                      onTap: _pickViolation)),
            if (type?.countsAsOffense ?? false) ...[
              LabeledField(
                  'Offense level',
                  TextField(
                      controller: _offense,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      decoration: const InputDecoration(hintText: '1')),
                  help: offenses == null
                      ? null
                      : (offenses.total == 0
                              ? 'None earlier for this violation in HRIS.'
                              : '${offenses.total} earlier for this violation, '
                                  '${offenses.last12Months} in the last 12 months.') +
                          (_history!.oldMemos.isEmpty
                              ? ''
                              : " Memos from the old website aren't counted. "
                                  'Check the list below.')),
              if (offenses != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Wrap(spacing: 8, children: [
                    for (final n in offenses.suggested)
                      ActionChip(
                          label: Text('Use ${offenseLabel(n)}'),
                          onPressed: () => _offense.text = '$n'),
                  ]),
                ),
            ],
            LabeledField(
                'Memo date',
                DayField(
                    value: _memoDate,
                    last: _today,
                    onChanged: (v) =>
                        _set(() => _memoDate = v, history: true))),
            if (type?.kind != 'recognition')
              LabeledField(
                  'Incident date',
                  DayField(
                      value: _incident,
                      last: _memoDate.isEmpty ? _today : _memoDate,
                      onChanged: (v) => _set(() => _incident = v))),
            if (type?.hasReplyDeadline ?? false)
              LabeledField(
                  'Explanation due',
                  DayField(
                      value: _due,
                      first: _memoDate,
                      onChanged: (v) => _set(() => _due = v)),
                  warn: _due.isNotEmpty &&
                          _memoDate.isNotEmpty &&
                          _due.compareTo(
                                  addDays(_memoDate, widget.minReplyDays)) <
                              0
                      ? 'That is fewer than ${widget.minReplyDays} calendar days.'
                      : null),
            if (type?.hasSuspensionDates ?? false) ...[
              LabeledField(
                  'First day of suspension',
                  DayField(
                      value: _from, onChanged: (v) => _set(() => _from = v))),
              LabeledField(
                  'Last day of suspension',
                  DayField(
                      value: _to,
                      first: _from,
                      onChanged: (v) => _set(() => _to = v))),
            ],
            LabeledField('Subject', _text(_subject, 255, 1, 3)),
            LabeledField('Memo', _text(_body, 20000, 8, 20)),
            LabeledField('HR remarks (internal, never printed)',
                _text(_remarks, 20000, 2, 6)),
            if (_error.isNotEmpty) ...[
              NoteBox(_error, color: AppColors.defaultBrand),
              const SizedBox(height: 14),
            ],
            ElevatedButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Saving…' : 'Save draft')),
            const SizedBox(height: 8),
            const Text('You can review it before issuing.',
                textAlign: TextAlign.center, style: mutedText),
            const SizedBox(height: 26),
            _earlier(),
          ],
        ],
      ),
    );
  }

  Widget _text(TextEditingController c, int max, int min, int lines) =>
      TextField(
        controller: c,
        minLines: min,
        maxLines: lines,
        maxLength: max,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(counterText: ''),
      );

  Widget _earlier() {
    final h = _history;
    final memos = (h?.memos ?? []).where((m) => m.id != widget.id).toList();
    Widget entry(String title, List<String> lines) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700)),
                for (final l in lines)
                  if (l.isNotEmpty) Text(l, style: mutedText),
              ]),
        );
    String join(List<String> parts, String by) =>
        parts.where((s) => s.isNotEmpty).join(by);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Earlier memos', style: cardTitle),
          if (h == null)
            Text(_historyError.isEmpty ? 'Loading…' : _historyError,
                style: mutedText)
          else if (memos.isEmpty && h.oldMemos.isEmpty)
            const Text('No earlier memos.', style: mutedText),
          for (final m in memos)
            entry(m.number, [
              join([
                m.type?.name ?? '',
                m.violation?.name ?? '',
                offenseLabel(m.offenseNo)
              ], ', '),
              join([
                dayLabel(m.memoDate),
                if (m.status == 'cancelled') 'Cancelled'
              ], ' · '),
            ]),
          if (h != null && h.oldMemos.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('From the old website',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            for (final m in h.oldMemos)
              entry(m.memoNo, [
                m.violation.isEmpty ? 'No violation written' : m.violation,
                m.remarks,
                join([
                  dayLabel(m.memoDate),
                  if (m.nte.isNotEmpty) 'NTE: ${m.nte}',
                  if (m.da.isNotEmpty) 'DA: ${m.da}',
                ], ' · '),
              ]),
          ],
        ],
      ),
    );
  }
}
