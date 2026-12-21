import 'dart:async';

import 'package:flutter/material.dart';

import '../data/manila_date.dart';
import '../data/memos.dart';
import '../theme/app_colors.dart';
import '../widgets/module_ui.dart';
import '../widgets/ui.dart';
import 'memo_form_screen.dart';
import 'memo_screen.dart';

/// HR: write, issue and look up employee memos.
class MemosScreen extends StatefulWidget {
  const MemosScreen({super.key, this.minReplyDays = 0, this.api});
  final int minReplyDays;
  final MemoApi? api;

  @override
  State<MemosScreen> createState() => _MemosScreenState();
}

class _MemosScreenState extends State<MemosScreen> {
  late final _api = widget.api ?? MemoApi();
  final _scroll = ScrollController();
  final _rows = <Memo>[];
  int _total = 0;
  int _page = 0;
  bool _loading = false;
  String _error = '';
  String _q = '';

  /// The chosen filters: server name -> (value, what to show).
  final _filters = <String, PickOption<String>>{};
  Timer? _typing;

  /// Only the latest search may fill the list.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400 &&
          !_loading &&
          _error.isEmpty &&
          _rows.length < _total) {
        _load();
      }
    });
    _load(fresh: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool fresh = false}) async {
    final turn = ++_turn;
    final page = fresh ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final r = await _api.list({
        'q': _q,
        for (final f in _filters.entries) f.key: f.value.value,
      }, page: page);
      if (!mounted || turn != _turn) return;
      setState(() {
        if (fresh) _rows.clear();
        final have = _rows.map((m) => m.id).toSet();
        _rows.addAll(r.memos.where((m) => !have.contains(m.id)));
        // An empty page means there is nothing more to ask for.
        _total = r.memos.isEmpty ? _rows.length : r.total;
        _page = page;
      });
    } catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        if (fresh) _rows.clear();
        _error = errorText(e, 'Unable to load the memos.');
      });
    } finally {
      if (mounted && turn == _turn) setState(() => _loading = false);
    }
  }

  Future<void> _filter() async {
    final key = await pickOption<String>(context, title: 'Filter by', options: [
      for (final (k, label) in const [
        ('status', 'Status'),
        ('typeId', 'Memo type'),
        ('violationId', 'Violation'),
        ('department', 'Department'),
        ('from', 'Memo date from'),
        ('to', 'Memo date to'),
      ])
        PickOption(k, label, _filters[k]?.label ?? ''),
    ]);
    if (key == null || !mounted) return;
    PickOption<String>? chosen;
    if (key.value == 'from' || key.value == 'to') {
      final now = DateTime.now();
      final day = await showDatePicker(
          context: context,
          initialDate: now,
          firstDate: DateTime(2000),
          lastDate: DateTime(now.year + 1, 12, 31));
      if (day != null) {
        chosen = PickOption(toYmd(day),
            '${key.value == 'from' ? 'From' : 'To'} ${dayLabel(toYmd(day))}');
      }
    } else {
      try {
        final options = await _options(key.value);
        if (!mounted) return;
        chosen = await pickOption<String>(context,
            title: key.label,
            options: options,
            selected: _filters[key.value]?.value);
      } catch (e) {
        if (mounted) {
          await showToast(context, errorText(e, 'Unable to load the list.'),
              isSuccess: false);
        }
      }
    }
    if (chosen == null || !mounted) return;
    _filters[key.value] = chosen;
    await _load(fresh: true);
  }

  Future<List<PickOption<String>>> _options(String key) async {
    List<PickOption<String>> named(List<MemoEntry> list) =>
        [for (final x in list) PickOption(x.id, x.name, x.category)];
    switch (key) {
      case 'status':
        return [
          for (final s in const ['draft', 'issued', 'cancelled'])
            PickOption(s, memoStatus(s).label)
        ];
      case 'typeId':
        return named(await _api.types());
      case 'violationId':
        return named(await _api.violations());
      default:
        final all = {for (final p in await _api.employees()) p.department}
          ..remove('');
        return [for (final d in all.toList()..sort()) PickOption(d, d)];
    }
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MemoScreen(
            id: id, minReplyDays: widget.minReplyDays, api: widget.api)));
    if (mounted) await _load(fresh: true);
  }

  Future<void> _new() async {
    final memo = await Navigator.of(context).push<Memo>(MaterialPageRoute(
        builder: (_) => MemoFormScreen(
            minReplyDays: widget.minReplyDays, api: widget.api)));
    if (memo != null && mounted) await _open(memo.id);
  }

  @override
  Widget build(BuildContext context) {
    final searching = _q.isNotEmpty || _filters.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Memos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        backgroundColor: AppColors.brandRed,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New memo'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) {
                      _q = v.trim();
                      _typing?.cancel();
                      _typing = Timer(const Duration(milliseconds: 350),
                          () => _load(fresh: true));
                    },
                    decoration: const InputDecoration(
                        hintText: 'Name, memo no. or subject',
                        prefixIcon: Icon(Icons.search_rounded)),
                  ),
                ),
                IconButton(
                    tooltip: 'Filter',
                    onPressed: _filter,
                    icon: const Icon(Icons.tune_rounded)),
              ]),
            ),
            if (_filters.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final f in _filters.entries)
                    InputChip(
                      label: Text(f.value.label),
                      onDeleted: () {
                        _filters.remove(f.key);
                        _load(fresh: true);
                      },
                    ),
                ]),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.brandRed,
                onRefresh: () => _load(fresh: true),
                child: ListView.builder(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 96),
                  itemCount: _rows.length + 1,
                  itemBuilder: (_, i) =>
                      i < _rows.length ? _row(_rows[i]) : _end(searching),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _end(bool searching) {
    if (_error.isNotEmpty) {
      return Column(children: [
        EmptyNote(_error),
        TextButton(
            onPressed: () => _load(fresh: _rows.isEmpty),
            child: const Text('Try again')),
      ]);
    }
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
            child: CircularProgressIndicator(color: AppColors.brandRed)),
      );
    }
    if (_rows.isEmpty) {
      return Center(
          child: EmptyNote(searching ? 'Nothing matches.' : 'No memos yet.'));
    }
    return const SizedBox.shrink();
  }

  Widget _row(Memo m) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(
          onTap: () => _open(m.id),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(m.employee.name, style: cardTitle)),
                const SizedBox(width: 8),
                LookPill(memoStatus(m.status)),
              ]),
              const SizedBox(height: 3),
              Text(m.subject.isEmpty ? 'No subject' : m.subject,
                  style: const TextStyle(fontSize: 13.5, color: AppColors.ink)),
              const SizedBox(height: 3),
              Text(
                  [
                    m.memoNo,
                    m.type?.name ?? '',
                    offenseLabel(m.offenseNo),
                    dayLabel(m.memoDate),
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: mutedText),
            ],
          ),
        ),
      );
}
