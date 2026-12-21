import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/app_session.dart';
import '../data/appraisals.dart';
import '../data/manila_date.dart';
import '../data/memo_pdf.dart';
import '../data/memos.dart';
import '../theme/app_colors.dart';
import '../widgets/downloadable.dart';
import '../widgets/module_ui.dart';
import '../widgets/secure_screen.dart';
import '../widgets/ui.dart';
import 'memo_form_screen.dart';

/// One memo: as the employee reads it, and what HR can do with it.
class MemoScreen extends StatefulWidget {
  const MemoScreen(
      {super.key, required this.id, this.minReplyDays = 0, this.api});
  final String id;
  final int minReplyDays;
  final MemoApi? api;

  @override
  State<MemoScreen> createState() => _MemoScreenState();
}

class _MemoScreenState extends State<MemoScreen> {
  late final _api = widget.api ?? MemoApi();
  Memo? _memo;
  String _error = '';
  bool _busy = false;
  List<String> _problems = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await _api.get(widget.id);
      if (mounted) {
        setState(() {
          _memo = m;
          _error = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = errorText(e, 'Unable to open this memo.'));
      }
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<Memo>(MaterialPageRoute(
        builder: (_) => MemoFormScreen(
            id: widget.id,
            minReplyDays: widget.minReplyDays,
            api: widget.api)));
    if (saved == null || !mounted) return;
    setState(() => _problems = const []);
    await _load();
  }

  void _openMemo(String id, {bool replace = false}) {
    final route = MaterialPageRoute<void>(
        builder: (_) => MemoScreen(
            id: id, minReplyDays: widget.minReplyDays, api: widget.api));
    replace
        ? Navigator.of(context).pushReplacement(route)
        : Navigator.of(context).push(route);
  }

  Future<void> _followUp() async {
    final saved = await Navigator.of(context).push<Memo>(MaterialPageRoute(
        builder: (_) => MemoFormScreen(
            follows: widget.id,
            minReplyDays: widget.minReplyDays,
            api: widget.api)));
    if (saved != null && mounted) _openMemo(saved.id, replace: true);
  }

  Future<void> _issue() async {
    final ok = await showConfirmDialog(context,
        title: 'Issue this memo?',
        message: "It gets its number and can't be changed after this. The "
            'employee is not notified: print it and hand it over.',
        confirmLabel: 'Issue',
        cancelLabel: 'Not yet');
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _problems = const [];
    });
    var warnings = const <String>[];
    try {
      _memo = await _api.issue(widget.id);
    } on ApiException catch (e) {
      warnings = e.list('warnings');
      _problems = e.list('errors');
      if (warnings.isEmpty && _problems.isEmpty && mounted) {
        await showToast(context, e.message, isSuccess: false);
      }
    } catch (_) {
      if (mounted) {
        await showToast(context, 'Unable to issue the memo.', isSuccess: false);
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (warnings.isNotEmpty) {
      await showReasonDialog(context,
          title: 'Check this first',
          message: warnings.join('\n\n'),
          label: 'Reason for continuing',
          confirmLabel: 'Issue anyway', onSubmit: (reason, _) async {
        _memo = await _api.issue(widget.id, reason: reason);
      });
      if (!mounted) return;
      setState(() {});
    }
    if (_memo!.isIssued) {
      await showToast(
          context, '${_memo!.memoNo} is issued. Print it and hand it over.');
    }
  }

  Future<void> _cancel() async {
    final ok = await showReasonDialog(context,
        title: 'Cancel this memo',
        message: '${_memo!.memoNo} stays on record, marked as cancelled, and '
            "no longer counts as an offense. This can't be undone.",
        confirmLabel: 'Cancel memo', onSubmit: (reason, _) async {
      _memo = await _api.cancel(widget.id, reason);
    });
    if (!ok || !mounted) return;
    setState(() {});
    await showToast(context, 'Memo cancelled.');
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(context,
        title: 'Delete this draft?',
        message: "This can't be undone.",
        confirmLabel: 'Delete',
        cancelLabel: 'Keep',
        destructive: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.remove(widget.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showToast(context, errorText(e, 'Unable to delete the draft.'),
          isSuccess: false);
    }
  }

  Future<void> _pdf() async {
    final memo = _memo!;
    setState(() => _busy = true);
    try {
      final bytes = await buildMemoPdf(memo, _company);
      if (!mounted) return;
      if (await savePdfBytes(context, bytes, memo.memoNo)) {
        // Only for the history; the PDF is already there.
        await _api.printed(widget.id).catchError((_) {});
      }
    } catch (e) {
      if (mounted) {
        await showToast(
            context,
            e is MemoPdfException
                ? e.message
                : 'Unable to make the PDF. Print it from the website instead.',
            isSuccess: false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _company {
    final s = AppSession.instance;
    return (s.company?.isNotEmpty ?? false) ? s.company! : s.tenant?.name ?? '';
  }

  static String _describe(HistoryEvent e) =>
      const {
        'created': 'Draft created',
        'updated': 'Draft changed',
        'issued': 'Issued',
        'cancelled': 'Cancelled',
        'opened': 'Opened',
        'printed': 'Printed',
      }[e.type] ??
      e.type;

  @override
  Widget build(BuildContext context) => SecureScreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(_memo == null
                ? 'Memo'
                : _memo!.memoNo.isEmpty
                    ? 'Draft memo'
                    : _memo!.memoNo),
            actions: [
              if (_memo != null)
                IconButton(
                    tooltip: 'History',
                    onPressed: () => showHistorySheet(context,
                        load: () => _api.events(widget.id),
                        describe: _describe),
                    icon: const Icon(Icons.history_rounded)),
            ],
          ),
          body: SafeArea(top: false, child: _body()),
        ),
      );

  Widget _body() {
    final m = _memo;
    if (m == null) {
      return Center(
        child: _error.isEmpty
            ? CircularProgressIndicator(color: AppColors.brandRed)
            : Column(mainAxisSize: MainAxisSize.min, children: [
                EmptyNote(_error),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ]),
      );
    }
    final linked = [...m.follows.reversed, ...m.followUps];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
              alignment: Alignment.centerLeft,
              child: LookPill(memoStatus(m.status))),
          const SizedBox(height: 12),
          if (_problems.isNotEmpty) ...[
            NoteBox(
                'Finish these before issuing:\n${_problems.map((p) => '• $p').join('\n')}',
                color: AppColors.defaultBrand),
            const SizedBox(height: 12),
          ],
          if (m.status == 'cancelled') ...[
            NoteBox(
                'Cancelled by ${m.cancelledBy} on ${manilaDate(m.cancelledAt)}. '
                '${m.cancelReason}',
                color: AppColors.defaultBrand),
            const SizedBox(height: 12),
          ],
          _sheet(m),
          if (m.remarks.isNotEmpty) ...[
            const SizedBox(height: 12),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('HR remarks', style: cardTitle),
                  const Text('Internal, never printed', style: mutedText),
                  const SizedBox(height: 8),
                  Text(m.remarks,
                      style: const TextStyle(fontSize: 14, height: 1.45)),
                ],
              ),
            ),
          ],
          if (linked.isNotEmpty) ...[
            const SizedBox(height: 12),
            SoftCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Same incident', style: cardTitle),
                  for (final x in linked)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(x.number,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          [
                            x.type?.name ?? '',
                            dayLabel(x.memoDate),
                            memoStatus(x.status).label
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: mutedText),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _openMemo(x.id),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          ..._actions(m),
        ],
      ),
    );
  }

  List<Widget> _actions(Memo m) {
    const gap = SizedBox(height: 10);
    if (m.isDraft) {
      return [
        ElevatedButton(
            onPressed: _busy ? null : _issue,
            child: Text(_busy ? 'Please wait…' : 'Issue')),
        gap,
        OutlinedButton(
            onPressed: _busy ? null : _edit, child: const Text('Edit')),
        TextButton(
            onPressed: _busy ? null : _delete,
            child: const Text('Delete draft')),
      ];
    }
    return [
      ElevatedButton.icon(
          onPressed: _busy ? null : _pdf,
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
          label: Text(_busy ? 'Please wait…' : 'Get PDF to print')),
      if (m.isIssued) ...[
        gap,
        OutlinedButton(
            onPressed: _busy ? null : _followUp,
            child: const Text('Follow up')),
        TextButton(
            onPressed: _busy ? null : _cancel,
            child: const Text('Cancel memo')),
      ],
    ];
  }

  Widget _sheet(Memo m) => SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (label, value) in memoFields(m))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 100, child: Text(label, style: mutedText)),
                    Expanded(
                      child: Text(value,
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink)),
                    ),
                  ],
                ),
              ),
            const Divider(height: 20),
            Text(m.body.isEmpty ? 'Nothing written yet.' : m.body,
                style: const TextStyle(
                    fontSize: 14, height: 1.5, color: AppColors.ink)),
            if (m.replyDue.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(replyLine(m),
                  style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink)),
            ],
          ],
        ),
      );
}
