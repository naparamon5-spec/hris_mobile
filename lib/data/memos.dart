// Memos (hris-server docs/MEMO_API.md). HR only: the server checks every call.
import '../theme/app_colors.dart';
import 'api_client.dart';
import 'app_session.dart';
import 'appraisals.dart';

String _s(dynamic v) => v == null ? '' : '$v';

StatusLook memoStatus(String s) => switch (s) {
      'draft' => const StatusLook('Draft', AppColors.warning),
      'issued' => const StatusLook('Issued', AppColors.success),
      'cancelled' => const StatusLook('Cancelled', AppColors.inkSoft),
      _ => StatusLook(s, AppColors.inkSoft),
    };

/// 1 -> "1st offense"
String offenseLabel(int? n) {
  if (n == null || n == 0) return '';
  final t = n % 100;
  final end = t > 10 && t < 14
      ? 'th'
      : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th';
  return '$n$end offense';
}

/// An entry of the memo type or violation list.
class MemoEntry {
  MemoEntry.fromJson(Json j)
      : id = _s(j['id']),
        name = _s(j['name']),
        category = _s(j['category']),
        description = _s(j['description']),
        kind = _s(j['kind']),
        needsViolation = j['needsViolation'] == true,
        countsAsOffense = j['countsAsOffense'] == true,
        hasReplyDeadline = j['hasReplyDeadline'] == true,
        hasSuspensionDates = j['hasSuspensionDates'] == true,
        needsPriorNotice = j['needsPriorNotice'] == true,
        isActive = j['isActive'] != false;

  final String id, name, category, description, kind;
  final bool needsViolation, countsAsOffense, hasReplyDeadline;
  final bool hasSuspensionDates, needsPriorNotice, isActive;
}

class Memo {
  Memo.fromJson(Json j)
      : id = _s(j['id']),
        memoNo = _s(j['memoNo']),
        status = _s(j['status']),
        type = j['type'] == null ? null : MemoEntry.fromJson(asJson(j['type'])),
        violation = j['violation'] == null
            ? null
            : MemoEntry.fromJson(asJson(j['violation'])),
        offenseNo = (j['offenseNo'] as num?)?.toInt(),
        employee = Person.fromJson(asJson(j['employee'])),
        memoDate = _s(j['memoDate']),
        incidentDate = _s(j['incidentDate']),
        subject = _s(j['subject']),
        relatedMemoId = _s(j['relatedMemoId']),
        updatedAt = _s(j['updatedAt']),
        body = _s(j['body']),
        remarks = _s(j['remarks']),
        replyDue = _s(j['replyDue']),
        suspensionFrom = _s(j['suspensionFrom']),
        suspensionTo = _s(j['suspensionTo']),
        issuedBy = _s(asJson(j['issuedBy'])['name']),
        cancelledBy = _s(asJson(j['cancelledBy'])['name']),
        cancelledAt = _s(j['cancelledAt']),
        cancelReason = _s(j['cancelReason']),
        follows = asJsonList(j['follows']).map(Memo.fromJson).toList(),
        followUps = asJsonList(j['followUps']).map(Memo.fromJson).toList();

  final String id, memoNo, status, memoDate, incidentDate, subject;
  final String relatedMemoId, updatedAt, body, remarks, replyDue;
  final String suspensionFrom, suspensionTo, issuedBy;
  final String cancelledBy, cancelledAt, cancelReason;
  final MemoEntry? type, violation;
  final int? offenseNo;
  final Person employee;

  /// The memos it follows, nearest first, and the ones that follow it.
  final List<Memo> follows, followUps;

  String get number => memoNo.isEmpty ? 'Draft' : memoNo;
  bool get isDraft => status == 'draft';
  bool get isIssued => status == 'issued';

  /// The issued memo this one refers to.
  Memo? get reference => follows.where((m) => m.isIssued).firstOrNull;
}

/// A memo from the old website, read only.
class OldMemo {
  OldMemo.fromJson(Json j)
      : memoNo = _s(j['memoNo']),
        memoDate = _s(j['memoDate']),
        nte = _s(j['nte']),
        da = _s(j['da']),
        violation = _s(j['violation']),
        remarks = _s(j['remarks']);
  final String memoNo, memoDate, nte, da, violation, remarks;
}

/// How often this employee did the same before.
class Offenses {
  Offenses.fromJson(Json j)
      : total = (j['total'] as num?)?.toInt() ?? 0,
        last12Months = (j['last12Months'] as num?)?.toInt() ?? 0,
        suggested = {
          for (final v in asJson(j['suggested']).values)
            if (v is num) v.toInt()
        }.toList();
  final int total, last12Months;
  final List<int> suggested;
}

class MemoHistory {
  MemoHistory.fromJson(Json j)
      : memos = asJsonList(j['memos']).map(Memo.fromJson).toList(),
        oldMemos = asJsonList(j['oldMemos']).map(OldMemo.fromJson).toList(),
        offenses =
            j['offenses'] == null ? null : Offenses.fromJson(asJson(j['offenses']));
  final List<Memo> memos;
  final List<OldMemo> oldMemos;
  final Offenses? offenses;
}

class MemoApi {
  MemoApi([ApiClient? client]) : _client = client;
  final ApiClient? _client;
  ApiClient get _api => _client ?? AppSession.instance.api;

  static String _query(Map<String, String> q) {
    final set = {
      for (final e in q.entries)
        if (e.value.isNotEmpty) e.key: e.value
    };
    return set.isEmpty ? '' : '?${Uri(queryParameters: set).query}';
  }

  Memo _memo(dynamic r) => Memo.fromJson(asJson(r));

  Future<({int total, List<Memo> memos})> list(Map<String, String> filters,
      {int page = 1, int size = 20}) async {
    final r = asJson(await _api
        .get('/memos${_query({...filters, 'page': '$page', 'size': '$size'})}'));
    return (
      total: (r['total'] as num?)?.toInt() ?? 0,
      memos: asJsonList(r['memos']).map(Memo.fromJson).toList(),
    );
  }

  Future<List<MemoEntry>> types() async =>
      asJsonList(await _api.get('/memos/types')).map(MemoEntry.fromJson).toList();
  Future<List<MemoEntry>> violations() async =>
      asJsonList(await _api.get('/memos/violations'))
          .map(MemoEntry.fromJson)
          .toList();
  Future<List<Person>> employees() async =>
      asJsonList(await _api.get('/memos/employees')).map(Person.fromJson).toList();

  Future<Memo> get(String id) async => _memo(await _api.get('/memos/$id'));
  Future<Memo> save(String? id, Json body) async => _memo(id == null
      ? await _api.post('/memos', body: body)
      : await _api.put('/memos/$id', body: body));
  Future<Memo> issue(String id, {String reason = ''}) async =>
      _memo(await _api.post('/memos/$id/issue',
          body: {if (reason.isNotEmpty) 'reason': reason}));
  Future<Memo> cancel(String id, String reason) async =>
      _memo(await _api.post('/memos/$id/cancel', body: {'reason': reason}));
  Future<void> remove(String id) => _api.post('/memos/$id/remove');
  Future<void> printed(String id) => _api.post('/memos/$id/printed');
  Future<List<HistoryEvent>> events(String id) async =>
      asJsonList(await _api.get('/memos/$id/events'))
          .map(HistoryEvent.fromJson)
          .toList();

  Future<MemoHistory> history(String employeeId,
          {String violationId = '',
          String asOf = '',
          String relatedMemoId = '',
          String excludeId = ''}) async =>
      MemoHistory.fromJson(asJson(await _api.get(
          '/memos/employees/${Uri.encodeComponent(employeeId)}/history${_query({
            'violationId': violationId,
            'asOf': asOf,
            'relatedMemoId': relatedMemoId,
            'excludeId': excludeId,
          })}')));
}
