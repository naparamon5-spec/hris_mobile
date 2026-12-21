// Appraisals (hris-server docs/APPRAISAL_API.md): the models, the labels the
// screens share, and the calls. The server decides what each person may see.
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'api_client.dart';
import 'app_session.dart';
import 'manila_date.dart';

typedef Json = Map<String, dynamic>;

Json asJson(dynamic v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};
List<Json> asJsonList(dynamic v) =>
    v is List ? [for (final e in v) asJson(e)] : const [];
String _s(dynamic v) => v == null ? '' : '$v';
String? _sOrNull(dynamic v) => v == null || '$v'.isEmpty ? null : '$v';
double? _d(dynamic v) => v is num ? v.toDouble() : double.tryParse(_s(v));

/// What a status looks like on a pill.
class StatusLook {
  const StatusLook(this.label, this.color);
  final String label;
  final Color color;
}

const raterLabels = {
  'self': 'Employee',
  'supervisor': 'Immediate head',
  'hr': 'HR',
};

const _raterStatus = {
  'pending': StatusLook('Not started', AppColors.inkSoft),
  'in_progress': StatusLook('In progress', AppColors.warning),
  'reopened': StatusLook('Reopened', AppColors.warning),
  'submitted': StatusLook('Submitted', AppColors.success),
  'skipped': StatusLook('Skipped', AppColors.inkSoft),
};
const _appraisalStatus = {
  'draft': StatusLook('Not started', AppColors.inkSoft),
  'self_in_progress':
      StatusLook('Employee rating in progress', AppColors.warning),
  'self_submitted':
      StatusLook('Waiting for the immediate head', AppColors.info),
  'supervisor_in_progress':
      StatusLook('Immediate head rating in progress', AppColors.info),
  'supervisor_submitted': StatusLook('Immediate head done', AppColors.info),
  'hr_review': StatusLook('With HR', AppColors.info),
  'calibration': StatusLook('Being finalized by HR', AppColors.info),
  'released': StatusLook('Results ready', AppColors.success),
  'acknowledged': StatusLook('Acknowledged', AppColors.success),
  'closed': StatusLook('Closed', AppColors.inkSoft),
};
const _cycleStatus = {
  'draft': StatusLook('Draft', AppColors.inkSoft),
  'active': StatusLook('Active', AppColors.success),
  'locked': StatusLook('Locked', AppColors.warning),
  'closed': StatusLook('Closed', AppColors.inkSoft),
  'cancelled': StatusLook('Cancelled', AppColors.inkSoft),
};
StatusLook _look(Map<String, StatusLook> of, String status) =>
    of[status] ?? StatusLook(status, AppColors.inkSoft);
StatusLook raterStatus(String s) => _look(_raterStatus, s);
StatusLook appraisalStatus(String s) => _look(_appraisalStatus, s);
StatusLook cycleStatus(String s) => _look(_cycleStatus, s);

/// The score as the form reports it: PARS signs off on 1.00 – 4.00.
String scoreText(double? v) => v == null ? '' : v.toStringAsFixed(2);

class Person {
  Person.fromJson(Json j)
      : id = _s(j['id']),
        name = _s(j['name']),
        department = _s(j['department']),
        position = _s(j['position']),
        isHr = j['isHr'] == true;

  final String id, name, department, position;
  final bool isHr;

  String get detail =>
      [position, department].where((s) => s.isNotEmpty).join(' · ');
}

class AppraisalCycle {
  AppraisalCycle.fromJson(Json j)
      : id = _s(j['id']),
        name = _s(j['name']),
        periodStart = _s(j['periodStart']),
        periodEnd = _s(j['periodEnd']),
        status = _s(j['status']),
        requireSelfFirst = j['requireSelfBeforeSupervisor'] == true,
        hrReviewRequired = j['hrReviewRequired'] == true;

  final String id, name, periodStart, periodEnd, status;
  final bool requireSelfFirst, hrReviewRequired;

  /// "Jan 1, 2026 – Dec 31, 2026"
  String get period => [dayLabel(periodStart), dayLabel(periodEnd)]
      .where((s) => s.isNotEmpty)
      .join(' – ');
}

/// One row of "My appraisals" / "People to rate".
class AppraisalCard {
  AppraisalCard.fromJson(Json j)
      : id = _s(j['id']),
        cycle = AppraisalCycle.fromJson(asJson(j['cycle'])),
        employee = Person.fromJson(asJson(j['employee'])),
        status = _s(j['status']),
        released = j['releasedAt'] != null,
        acknowledged = j['acknowledgedAt'] != null,
        myRole = _s(j['myRole']),
        myStatus = _s(j['myStatus']),
        closesAt = _sOrNull(j['closesAt']),
        displayScore = _d(j['displayScore']),
        grade = _s(j['grade']);

  final String id, status, myRole, myStatus, grade;
  final AppraisalCycle cycle;
  final Person employee;
  final bool released, acknowledged;
  final String? closesAt;
  final double? displayScore;

  bool get isMine => myRole == 'self';

  /// This person can still rate.
  bool get isOpen =>
      cycle.status == 'active' &&
      !released &&
      !const ['submitted', 'skipped'].contains(myStatus);

  StatusLook get look => isOpen ? raterStatus(myStatus) : appraisalStatus(status);

  bool isLate([DateTime? now]) {
    final at = DateTime.tryParse(closesAt ?? '');
    return at != null && at.isBefore(now ?? DateTime.now());
  }

  String due([DateTime? now]) {
    if (isMine && released && !acknowledged) {
      return 'Please review and acknowledge your results';
    }
    if (!isOpen || closesAt == null || myStatus == 'reopened') return '';
    return '${isLate(now) ? 'Closed' : 'Due'} ${manilaDate(closesAt, time: true)}';
  }
}

class ScaleOption {
  ScaleOption.fromJson(Json j)
      : id = _s(j['id']),
        label = _s(j['label']),
        description = _s(j['description']),
        value = _d(j['value']),
        isNa = j['isNa'] == true;

  final String id, label, description;
  final double? value;
  final bool isNa;
}

class Question {
  Question.fromJson(Json j)
      : id = _s(j['id']),
        label = _s(j['label']),
        helpText = _s(j['helpText']),
        type = _s(j['itemType']),
        options = asJsonList(asJson(j['scale'])['options'])
            .map(ScaleOption.fromJson)
            .toList(),
        scaleAllowsNa = asJson(j['scale'])['allowNa'] == true,
        isRequired = j['isRequired'] == true,
        commentAbove = _d(j['requiresCommentAbove']),
        commentBelow = _d(j['requiresCommentBelow']),
        ratedBy = [for (final r in (j['ratedBy'] as List? ?? [])) '$r'],
        isCustom = j['isCustom'] == true;

  final String id, label, helpText;

  /// 'rating' | 'number' | 'acknowledgement' | text of any kind
  final String type;
  final List<ScaleOption> options;
  final bool scaleAllowsNa, isRequired, isCustom;
  final double? commentAbove, commentBelow;
  final List<String> ratedBy;

  List<ScaleOption> get marks => options.where((o) => !o.isNa).toList();
  ScaleOption? get naOption => options.where((o) => o.isNa).firstOrNull;
  bool get allowNa => scaleAllowsNa || naOption != null;
  ScaleOption? optionOf(Answer? a) =>
      options.where((o) => o.id == a?.optionId).firstOrNull;
}

class FormSection {
  FormSection.fromJson(Json j)
      : id = _s(j['id']),
        title = _s(j['title']),
        description = _s(j['description']),
        weight = _d(j['weight']),
        isScored = j['isScored'] == true,
        allowsCustomItems = j['allowsCustomItems'] == true,
        questions = asJsonList(j['items']).map(Question.fromJson).toList();

  final String id, title, description;
  final double? weight;
  final bool isScored, allowsCustomItems;
  final List<Question> questions;

  /// The marks, spelled out once instead of under every question.
  List<ScaleOption> get guide =>
      (questions.where((q) => q.type == 'rating').firstOrNull?.marks ?? [])
          .where((o) => o.description.isNotEmpty)
          .toList();
}

/// One person's answer to one question.
class Answer {
  const Answer({
    this.optionId,
    this.number,
    this.text = '',
    this.comment = '',
    this.isNa = false,
    this.needsReview = false,
    this.raterId = '',
    this.questionId = '',
  });

  Answer.fromJson(Json j)
      : optionId = _sOrNull(j['optionId']),
        number = _d(j['numericValue']),
        text = _s(j['textValue']),
        comment = _s(j['comment']),
        isNa = j['isNa'] == true,
        needsReview = j['needsReview'] == true,
        raterId = _s(j['raterId']),
        questionId = _s(j['questionId']);

  final String? optionId;
  final double? number;
  final String text, comment, raterId, questionId;
  final bool isNa;

  /// HR moved the answer to another form; it has to be checked.
  final bool needsReview;

  /// Any change also counts as checking the answer.
  Answer mark(String? option, {bool na = false}) => Answer(
      optionId: option, number: number, text: text, comment: comment, isNa: na);
  Answer withNumber(double? n) => Answer(
      optionId: optionId, number: n, text: text, comment: comment, isNa: isNa);
  Answer withText(String t) => Answer(
      optionId: optionId, number: number, text: t, comment: comment, isNa: isNa);
  Answer withComment(String c) => Answer(
      optionId: optionId, number: number, text: text, comment: c, isNa: isNa);

  Json toJson(String questionId) => {
        'questionId': questionId,
        'optionId': optionId,
        'numericValue': number,
        'textValue': text,
        'comment': comment,
        'isNa': isNa,
      };
}

class Rater {
  Rater.fromJson(Json j)
      : id = _s(j['id']),
        role = _s(j['role']),
        employeeId = _s(asJson(j['employee'])['id']),
        name = _s(asJson(j['employee'])['name']),
        status = _s(j['status']),
        overallComment = _s(j['overallComment']);

  final String id, role, employeeId, name, status, overallComment;
}

class Appraisal {
  Appraisal.fromJson(Json j)
      : id = _s(j['id']),
        employee = Person.fromJson(asJson(j['employee'])),
        status = _s(j['status']),
        scoreMin = _d(asJson(j['scoreScale'])['min']) ?? 0,
        scoreMax = _d(asJson(j['scoreScale'])['max']) ?? 0,
        computedScore = _d(j['computedDisplayScore']),
        displayScore = _d(j['displayScore']),
        grade = _s(asJson(j['finalBand'])['label']),
        isOverridden = j['isOverridden'] == true,
        overrideReason = _s(j['overrideReason']),
        releasedAt = _sOrNull(j['releasedAt']),
        acknowledgedAt = _sOrNull(j['acknowledgedAt']),
        acknowledgementComment = _s(j['acknowledgementComment']),
        raters = asJsonList(j['raters']).map(Rater.fromJson).toList(),
        answers = asJsonList(j['responses']).map(Answer.fromJson).toList(),
        canManage = asJson(j['visibility'])['canManage'] == true,
        isSubject = asJson(j['visibility'])['isSubject'] == true,
        released = asJson(j['visibility'])['released'] == true,
        selfHidden = asJson(j['visibility'])['selfHiddenUntilSubmitted'] == true,
        myRoles = [
          for (final r in (asJson(j['visibility'])['myRoles'] as List? ?? []))
            '$r'
        ];

  final String id, status, grade, overrideReason, acknowledgementComment;
  final Person employee;
  final double scoreMin, scoreMax;
  final double? computedScore, displayScore;
  final bool isOverridden, canManage, isSubject, released, selfHidden;
  final String? releasedAt, acknowledgedAt;
  final List<Rater> raters;
  final List<Answer> answers;
  final List<String> myRoles;

  Rater? rater(String role) => raters.where((r) => r.role == role).firstOrNull;
}

/// GET /appraisals/:id/form
class AppraisalForm {
  AppraisalForm.fromJson(Json j)
      : appraisal = Appraisal.fromJson(asJson(j['appraisal'])),
        cycle = AppraisalCycle.fromJson(asJson(j['cycle'])),
        sections = asJsonList(asJson(j['form'])['sections'])
            .map(FormSection.fromJson)
            .toList(),
        raterId = _s(asJson(j['myRater'])['id']),
        role = _sOrNull(asJson(j['myRater'])['role']),
        myStatus = _s(asJson(j['myRater'])['status']),
        blockedReason = _s(asJson(j['myRater'])['blockedReason']);

  final Appraisal appraisal;
  final AppraisalCycle cycle;
  final List<FormSection> sections;

  /// The rating this person writes; [role] is null when they don't rate here.
  final String raterId, myStatus, blockedReason;
  final String? role;

  bool get editable => role != null && blockedReason.isEmpty;
}

/// One employee in a cycle, as HR follows it.
class CycleMember {
  CycleMember.fromJson(Json j)
      : id = _s(j['id']),
        employee = Person.fromJson(asJson(j['employee'])),
        status = _s(j['status']),
        formName = _s(asJson(j['form'])['name']),
        displayScore = _d(j['displayScore']),
        grade = _s(j['grade']),
        isOverridden = j['isOverridden'] == true,
        released = j['releasedAt'] != null,
        raters = asJsonList(j['raters']).map(Rater.fromJson).toList(),
        missingHead = j['missingSupervisor'] == true,
        missingHr = j['missingHr'] == true,
        releaseProblem = _s(j['releaseProblem']),
        canManage = j['canManage'] == true;

  final String id, status, formName, grade, releaseProblem;
  final Person employee;
  final double? displayScore;
  final bool isOverridden, released, missingHead, missingHr, canManage;
  final List<Rater> raters;

  Rater? rater(String role) => raters.where((r) => r.role == role).firstOrNull;
}

/// The result of a bulk action: how many worked, and who was left out and why.
class BulkResult {
  BulkResult(this.done, this.skipped);
  final int done;
  final List<String> skipped;
}

class HistoryEvent {
  HistoryEvent.fromJson(Json j)
      : type = _s(j['eventType']),
        actor = _s(asJson(j['actor'])['name']),
        at = _sOrNull(j['createdAt']),
        payload = asJson(j['payload']);

  final String type, actor;
  final String? at;
  final Json payload;
}

class AppraisalApi {
  AppraisalApi([ApiClient? client]) : _client = client;
  final ApiClient? _client;
  ApiClient get _api => _client ?? AppSession.instance.api;

  static const _hr = '/appraisals/admin';

  Future<({List<AppraisalCard> mine, List<AppraisalCard> toRate})> mine() async {
    final r = asJson(await _api.get('/appraisals/mine'));
    return (
      mine: asJsonList(r['mine']).map(AppraisalCard.fromJson).toList(),
      toRate: asJsonList(r['toRate']).map(AppraisalCard.fromJson).toList(),
    );
  }

  Future<AppraisalForm> form(String id) async =>
      AppraisalForm.fromJson(asJson(await _api.get('/appraisals/$id/form')));

  Future<void> save(String id, Json body) =>
      _api.put('/appraisals/$id/responses', body: body);

  Future<void> submit(String id, String role, String comment) =>
      _api.post('/appraisals/$id/submit',
          body: {'role': role, 'overallComment': comment});

  Future<void> acknowledge(String id, String comment) =>
      _api.post('/appraisals/$id/acknowledge', body: {'comment': comment});

  Future<void> addIndicator(String id, String sectionId, String label) =>
      _api.post('/appraisals/$id/items',
          body: {'sectionId': sectionId, 'label': label});

  Future<void> removeIndicator(String id, String itemId) =>
      _api.post('/appraisals/$id/items/$itemId/remove');

  // ---- HR ----
  Future<List<AppraisalCycle>> cycles() async =>
      asJsonList(await _api.get('$_hr/cycles'))
          .map(AppraisalCycle.fromJson)
          .toList();

  Future<({AppraisalCycle cycle, List<CycleMember> members})> progress(
      String cycleId) async {
    final r = asJson(await _api.get('$_hr/cycles/$cycleId/progress'));
    return (
      cycle: AppraisalCycle.fromJson(asJson(r['cycle'])),
      members: asJsonList(r['appraisals']).map(CycleMember.fromJson).toList(),
    );
  }

  /// [action] is 'activate', 'lock' or 'close'.
  Future<void> setCycleStatus(String cycleId, String action) =>
      _api.post('$_hr/cycles/$cycleId/$action');

  Future<List<Person>> people(String cycleId) async =>
      asJsonList(await _api.get('$_hr/cycles/$cycleId/eligible'))
          .map(Person.fromJson)
          .toList();

  static List<String> _skipped(Json r) => [
        for (final x in asJsonList(r['skipped'])) '${x['name']}: ${x['reason']}'
      ];

  Future<BulkResult> release(String cycleId, List<String> appraisalIds) async {
    final r = asJson(await _api.post('$_hr/cycles/$cycleId/release',
        body: {'appraisalIds': appraisalIds}));
    return BulkResult((r['released'] as num?)?.toInt() ?? 0, _skipped(r));
  }

  Future<BulkResult> assignHr(
      String cycleId, String employeeId, List<String> appraisalIds) async {
    final r = asJson(await _api.post('$_hr/cycles/$cycleId/assign-rater', body: {
      'role': 'hr',
      'employeeId': employeeId,
      'appraisalIds': appraisalIds,
      'replace': false,
    }));
    return BulkResult((r['assigned'] as num?)?.toInt() ?? 0, _skipped(r));
  }

  /// HR's actions on one appraisal: assign-rater, reopen, override,
  /// override/clear, remove.
  Future<void> manage(String id, String action, [Json? body]) =>
      _api.post('$_hr/appraisals/$id/$action', body: body);

  Future<List<HistoryEvent>> events(String id) async =>
      asJsonList(await _api.get('$_hr/appraisals/$id/events'))
          .map(HistoryEvent.fromJson)
          .toList();
}
