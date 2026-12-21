import 'package:flutter/material.dart';

import '../data/appraisals.dart';
import '../theme/app_colors.dart';
import '../widgets/module_ui.dart';
import '../widgets/ui.dart';
import 'appraisal_screen.dart';

typedef _Action = ({String action, String label});

const _statusActions = <String, List<_Action>>{
  'draft': [(action: 'activate', label: 'Activate')],
  'active': [
    (action: 'lock', label: 'Lock'),
    (action: 'close', label: 'Close'),
  ],
  'locked': [
    (action: 'activate', label: 'Unlock'),
    (action: 'close', label: 'Close'),
  ],
  'closed': [(action: 'activate', label: 'Open again')],
};

/// The filters above the list, same as the website's.
final _groups = <({String label, bool Function(CycleMember) test})>[
  (label: 'Everyone', test: (_) => true),
  (
    label: 'Missing a rater',
    test: (a) => !a.released && (a.missingHead || a.missingHr)
  ),
  (
    label: 'Waiting for employee',
    test: (a) => const ['draft', 'self_in_progress'].contains(a.status)
  ),
  (
    label: 'Waiting for head',
    test: (a) =>
        const ['self_submitted', 'supervisor_in_progress'].contains(a.status)
  ),
  (
    label: 'Waiting for HR',
    test: (a) =>
        const ['supervisor_submitted', 'hr_review', 'calibration']
            .contains(a.status) &&
        a.releaseProblem.isNotEmpty
  ),
  (label: 'Ready to release', test: (a) => a.releaseProblem.isEmpty),
  (label: 'Released', test: (a) => a.released),
];

/// HR: one cycle, how far everyone is, and the bulk actions. Tapping a person
/// opens their appraisal, which has the HR actions for that person.
class AppraisalCycleScreen extends StatefulWidget {
  const AppraisalCycleScreen({super.key, required this.id, this.api});
  final String id;
  final AppraisalApi? api;

  @override
  State<AppraisalCycleScreen> createState() => _AppraisalCycleScreenState();
}

class _AppraisalCycleScreenState extends State<AppraisalCycleScreen> {
  late final _api = widget.api ?? AppraisalApi();
  AppraisalCycle? _cycle;
  List<CycleMember> _members = const [];
  String _error = '';
  bool _busy = false;
  int _group = 0;
  String _q = '';
  final _picked = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _api.progress(widget.id);
      if (!mounted) return;
      setState(() {
        _cycle = r.cycle;
        _members = r.members;
        _error = '';
        _picked.retainAll(r.members.map((m) => m.id));
      });
    } catch (e) {
      if (!mounted) return;
      final message = errorText(e, 'Unable to load this cycle.');
      setState(() => _error = message);
      if (_cycle != null) await showToast(context, message, isSuccess: false);
    }
  }

  List<CycleMember> get _shown {
    final q = _q.toLowerCase();
    return _members
        .where((a) =>
            _groups[_group].test(a) &&
            '${a.employee.name} ${a.employee.department} '
                    '${a.rater('supervisor')?.name ?? ''}'
                .toLowerCase()
                .contains(q))
        .toList();
  }

  /// Runs one change, reloads, and reports anyone left out.
  Future<void> _run(Future<void> Function() call) async {
    setState(() => _busy = true);
    try {
      await call();
    } catch (e) {
      if (mounted) {
        await showToast(context, errorText(e, 'Unable to save.'),
            isSuccess: false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report(BulkResult r, String done) async {
    setState(_picked.clear);
    await _load();
    if (!mounted) return;
    if (r.skipped.isEmpty) {
      await showToast(context, done);
    } else {
      await _explain('$done ${r.skipped.length} left out.', r.skipped);
    }
  }

  Future<void> _explain(String title, List<String> lines) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          content: Text(lines.join('\n\n'),
              style: const TextStyle(fontSize: 14, height: 1.4)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK')),
          ],
        ),
      );

  Future<void> _setStatus(_Action a) async {
    final n = _members.length;
    final (title, message) = switch (a.action) {
      'lock' => (
          'Lock this cycle?',
          'Nobody can save or submit ratings until you unlock it. You can '
              'still release results.'
        ),
      'close' => (
          'Close this cycle?',
          'Nobody can save or submit ratings any more. You can open it again '
              'later.'
        ),
      _ when _cycle!.status == 'draft' => (
          'Activate this cycle?',
          n == 0
              ? 'Nobody is in it yet. People you add later are notified right '
                  'away.'
              : '$n ${n == 1 ? 'person and their head are' : 'people and their heads are'} '
                  'notified and can start rating.'
        ),
      _ => (
          '${a.label} this cycle?',
          'People can rate again, within the rating dates.'
        ),
    };
    final ok = await showConfirmDialog(context,
        title: title,
        message: message,
        confirmLabel: a.label,
        cancelLabel: 'Back');
    if (!ok || !mounted) return;
    await _run(() async {
      await _api.setCycleStatus(widget.id, a.action);
      await _load();
      if (mounted) await showToast(context, 'Cycle updated.');
    });
  }

  Future<void> _release() async {
    final chosen = _members.where((m) => _picked.contains(m.id)).toList();
    final ready = chosen.where((m) => m.releaseProblem.isEmpty).toList();
    final blocked = [
      for (final m in chosen)
        if (m.releaseProblem.isNotEmpty) '${m.employee.name}: ${m.releaseProblem}'
    ];
    if (ready.isEmpty) return _explain('Nobody here is ready yet', blocked);
    final one = ready.length == 1;
    final ok = await showConfirmDialog(context,
        title: 'Release ${ready.length} ${one ? 'result' : 'results'}?',
        message: '${one ? '${ready.first.employee.name} is' : 'They are'} '
            "notified and can see the score and everyone's comments."
            '${blocked.isEmpty ? '' : ' ${blocked.length} of the people you selected are not ready and will be left out.'}',
        confirmLabel: 'Release',
        cancelLabel: 'Not yet');
    if (!ok || !mounted) return;
    await _run(() async {
      final r =
          await _api.release(widget.id, ready.map((m) => m.id).toList());
      if (mounted) await _report(r, '${r.done} released.');
    });
  }

  Future<void> _assignHr() => _run(() async {
        final people = await _api.people(widget.id);
        if (!mounted) return;
        final person = await pickPerson(context,
            title: 'Who in HR rates them',
            empty: 'Nobody is in an HR department',
            people: people.where((p) => p.isHr).toList());
        if (person == null || !mounted) return;
        final r =
            await _api.assignHr(widget.id, person.id, _picked.toList());
        if (mounted) await _report(r, '${r.done} assigned to ${person.name}.');
      });

  Future<void> _open(CycleMember m) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AppraisalScreen(id: m.id, api: widget.api)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = _cycle;
    return Scaffold(
      appBar: AppBar(
        title: Text(c?.name ?? 'Cycle'),
        actions: [
          if (c != null && (_statusActions[c.status] ?? const []).isNotEmpty)
            PopupMenuButton<_Action>(
              tooltip: 'Change status',
              enabled: !_busy,
              onSelected: _setStatus,
              itemBuilder: (_) => [
                for (final a in _statusActions[c.status]!)
                  PopupMenuItem(value: a, child: Text('${a.label} cycle')),
              ],
            ),
        ],
      ),
      body: SafeArea(top: false, child: _body()),
    );
  }

  Widget _body() {
    final c = _cycle;
    if (c == null) {
      return Center(
        child: _error.isEmpty
            ? CircularProgressIndicator(color: AppColors.brandRed)
            : Column(mainAxisSize: MainAxisSize.min, children: [
                EmptyNote(_error),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ]),
      );
    }
    final rows = _shown;
    return Column(children: [
      Expanded(
        child: RefreshIndicator(
          color: AppColors.brandRed,
          onRefresh: _load,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: rows.length + 1,
            itemBuilder: (_, i) =>
                i == 0 ? _top(c, rows) : _row(rows[i - 1]),
          ),
        ),
      ),
      if (_picked.isNotEmpty) _bar(),
    ]);
  }

  Widget _top(AppraisalCycle c, List<CycleMember> rows) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              LookPill(cycleStatus(c.status)),
              Text(c.period, style: mutedText),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (i, g) in _groups.indexed)
                  if (i == 0 || i == _group || _members.any(g.test))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        showCheckmark: false,
                        selectedColor: AppColors.ink,
                        labelStyle: TextStyle(
                            fontWeight: FontWeight.w600,
                            color:
                                _group == i ? Colors.white : AppColors.ink),
                        label: Text(
                            '${g.label} (${_members.where(g.test).length})'),
                        selected: _group == i,
                        // Never act on someone who is no longer on screen.
                        onSelected: (_) => setState(() {
                          _group = i;
                          _picked.clear();
                        }),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() {
              _q = v.trim();
              _picked.clear();
            }),
            decoration: const InputDecoration(
                hintText: 'Search name, department or head',
                prefixIcon: Icon(Icons.search_rounded)),
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Center(
              child: EmptyNote(_members.isEmpty
                  ? 'Nobody in this cycle yet. Add people on the website.'
                  : 'Nobody matches.'),
            ),
        ],
      );

  Widget _row(CycleMember m) {
    final hr = m.rater('hr')?.name ?? (m.missingHr ? 'Not assigned' : '');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        onTap: () => _open(m),
        padding: const EdgeInsets.fromLTRB(4, 10, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              semanticLabel: 'Select ${m.employee.name}',
              value: _picked.contains(m.id),
              onChanged: !m.canManage
                  ? null
                  : (on) => setState(() =>
                      on ?? false ? _picked.add(m.id) : _picked.remove(m.id)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text(m.employee.name, style: cardTitle),
                  if (m.employee.detail.isNotEmpty)
                    Text(m.employee.detail, style: mutedText),
                  const SizedBox(height: 4),
                  Text('Head: ${m.rater('supervisor')?.name ?? 'Not assigned'}',
                      style: mutedText),
                  if (hr.isNotEmpty) Text('HR: $hr', style: mutedText),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LookPill(appraisalStatus(m.status)),
                      if (m.displayScore != null)
                        Text(
                            '${scoreText(m.displayScore)} ${m.grade}'
                            '${m.isOverridden ? ' (adjusted)' : ''}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar() {
    const compact = Size(0, 48);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: Text('${_picked.length} selected',
                    style: const TextStyle(fontWeight: FontWeight.w700))),
            TextButton(
                onPressed: () => setState(() =>
                    _picked.addAll(_shown.where((m) => m.canManage).map((m) => m.id))),
                child: const Text('Select all')),
            TextButton(
                onPressed: () => setState(_picked.clear),
                child: const Text('Clear')),
          ]),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: compact),
                  onPressed: _busy ? null : _assignHr,
                  child: const Text('Assign HR', maxLines: 1)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                  style: ElevatedButton.styleFrom(minimumSize: compact),
                  onPressed: _busy ? null : _release,
                  child: Text(_busy ? 'Please wait…' : 'Release', maxLines: 1)),
            ),
          ]),
        ],
      ),
    );
  }
}
