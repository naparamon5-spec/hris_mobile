import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'appraisals.dart';

/// Something left to do before a rating can be submitted. [anchor] is the
/// question or section it is about, or null.
class Blocker {
  const Blocker(this.text, [this.anchor]);
  final String text;
  final String? anchor;
}

/// One open appraisal: the form, my answers, autosave and submit. Same rules as
/// the website's useAppraisalForm.
class AppraisalFormController extends ChangeNotifier {
  AppraisalFormController(this.id, {AppraisalApi? api})
      : _api = api ?? AppraisalApi();

  static const saveDelay = Duration(milliseconds: 1500);
  static const _overall = 'overall';

  final String id;
  final AppraisalApi _api;

  AppraisalForm? form;
  bool loading = true;
  String error = '';

  /// Goes up with every load, so text fields start over with what came back.
  int loads = 0;

  final Map<String, Answer> answers = {};
  String overallComment = '';

  /// Question id -> edit number. A save only clears what did not change while
  /// it ran.
  final Map<String, int> _unsaved = {};
  int _edits = 0;
  Timer? _timer;
  Future<bool>? _running;
  bool saving = false;
  bool savedOnce = false;
  String saveError = '';
  bool _gone = false;

  bool get hasUnsaved => _unsaved.isNotEmpty;
  bool get editable => form?.editable ?? false;
  String? get role => form?.role;

  void _tell() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _timer?.cancel();
    super.dispose();
  }

  static String _message(Object e, String fallback) =>
      e is ApiException ? e.message : fallback;

  Future<void> load() async {
    error = '';
    try {
      final f = await _api.form(id);
      form = f;
      // Anything typed while this was loading is newer than what came back.
      if (!f.editable) _unsaved.clear();
      answers.removeWhere((k, _) => !_unsaved.containsKey(k));
      for (final a in f.appraisal.answers) {
        if (a.raterId == f.raterId && !_unsaved.containsKey(a.questionId)) {
          answers[a.questionId] = a;
        }
      }
      if (!_unsaved.containsKey(_overall)) {
        overallComment = f.appraisal.raters
                .where((r) => r.id == f.raterId)
                .firstOrNull
                ?.overallComment ??
            '';
      }
      loads++;
    } catch (e) {
      error = _message(e, 'Unable to open this appraisal.');
    } finally {
      loading = false;
      _tell();
    }
  }

  void _touch(String key) {
    _unsaved[key] = ++_edits;
    _timer?.cancel();
    _timer = Timer(saveDelay, save);
    _tell();
  }

  void setAnswer(String questionId, Answer answer) {
    if (!editable) return;
    answers[questionId] = answer;
    _touch(questionId);
  }

  void setOverall(String text) {
    if (!editable) return;
    overallComment = text;
    _touch(_overall);
  }

  Future<void> _saveBatch() async {
    final batch = Map.of(_unsaved);
    await _api.save(id, {
      'role': role,
      'responses': [
        for (final q in batch.keys)
          if (q != _overall) answers[q]!.toJson(q),
      ],
      if (batch.containsKey(_overall)) 'overallComment': overallComment,
    });
    batch.forEach((k, n) {
      if (_unsaved[k] == n) _unsaved.remove(k);
    });
  }

  /// Saves everything waiting. False when it could not.
  Future<bool> save() {
    _timer?.cancel();
    if (_running != null) return _running!;
    if (_unsaved.isEmpty) return Future.value(true);
    return _running = _saveAll().whenComplete(() => _running = null);
  }

  Future<bool> _saveAll() async {
    saving = true;
    _tell();
    try {
      while (_unsaved.isNotEmpty) {
        await _saveBatch();
      }
      saveError = '';
      savedOnce = true;
      return true;
    } catch (e) {
      saveError = _message(e, 'Unable to save your answers.');
      return false;
    } finally {
      saving = false;
      _tell();
    }
  }

  String get saveLabel {
    if (saving) return 'Saving…';
    if (saveError.isNotEmpty) return 'Not saved. $saveError';
    if (hasUnsaved) return 'Not saved yet';
    return savedOnce ? 'All answers saved' : 'Answers save as you go';
  }

  // ---- What is left to do ----

  bool isMine(Question q) => role != null && q.ratedBy.contains(role);

  List<Question> get _questions =>
      [for (final s in form?.sections ?? <FormSection>[]) ...s.questions]
          .where(isMine)
          .toList();

  bool isAnswered(Question q) {
    final a = answers[q.id];
    if (a == null) return false;
    if (a.isNa) return true;
    return switch (q.type) {
      'rating' => a.optionId != null,
      'number' => a.number != null,
      _ => a.text.trim().isNotEmpty,
    };
  }

  /// 'top' / 'low' when the chosen mark still needs a written reason, or ''.
  String needsReason(Question q) {
    final a = answers[q.id];
    if (q.type != 'rating' || a?.optionId == null || a!.isNa) return '';
    if (a.comment.trim().isNotEmpty) return '';
    final value = q.optionOf(a)?.value;
    if (value == null) return '';
    if (q.commentAbove != null && value >= q.commentAbove!) return 'top';
    if (q.commentBelow != null && value <= q.commentBelow!) return 'low';
    return '';
  }

  ({int done, int total}) get progress {
    final required = _questions.where((q) => q.isRequired);
    return (done: required.where(isAnswered).length, total: required.length);
  }

  /// Same checks as the server, so Submit explains itself before it is pressed.
  List<Blocker> get blockers {
    final f = form;
    if (f == null || !editable) return const [];
    final list = <Blocker>[];
    for (final s in f.sections) {
      if (s.allowsCustomItems && s.isScored && s.questions.isEmpty) {
        list.add(Blocker(
            role == 'supervisor'
                ? '${s.title}: add at least one indicator'
                : '${s.title}: your immediate head still has to add the indicators',
            s.id));
      }
    }
    for (final q in _questions) {
      final label = q.label.replaceFirst(RegExp(r'[.\s]+$'), '');
      final reason = needsReason(q);
      if (q.isRequired && !isAnswered(q)) {
        list.add(Blocker('$label: not answered', q.id));
      } else if (reason.isNotEmpty) {
        list.add(Blocker(
            '$label: ${reason == 'top' ? 'say what earned the top mark' : 'explain the low score'}',
            q.id));
      }
    }
    final self = f.appraisal.rater('self');
    if (role == 'supervisor' &&
        f.cycle.requireSelfFirst &&
        self != null &&
        !const ['submitted', 'skipped'].contains(self.status)) {
      list.add(Blocker(
          '${f.appraisal.employee.name} has not submitted their self-assessment yet'));
    }
    return list;
  }

  /// The immediate head (or HR) writes the KPI / KRA rows until someone has
  /// submitted.
  bool get canEditIndicators {
    final f = form;
    if (f == null) return false;
    final a = f.appraisal;
    if (a.releasedAt != null ||
        !const ['draft', 'active'].contains(f.cycle.status)) {
      return false;
    }
    if (a.raters.any((r) => r.role != 'hr' && r.status == 'submitted')) {
      return false;
    }
    return a.canManage || a.myRoles.contains('supervisor');
  }

  // ---- Actions. Each returns an error message, or '' ----

  Future<String> _run(Future<void> Function() call, String fallback) async {
    try {
      await call();
    } catch (e) {
      return _message(e, fallback);
    }
    await load();
    return '';
  }

  /// Submitting and changing indicators reload the form, so waiting answers are
  /// saved first.
  Future<String> submit() async {
    if (!await save()) return saveError;
    return _run(
        () => _api.submit(id, role!, overallComment), 'Unable to submit.');
  }

  Future<String> acknowledge(String comment) =>
      _run(() => _api.acknowledge(id, comment), 'Unable to acknowledge.');

  Future<String> addIndicator(String sectionId, String label) async {
    if (!await save()) return saveError;
    return _run(() => _api.addIndicator(id, sectionId, label),
        'Unable to add the indicator.');
  }

  Future<String> removeIndicator(String itemId) async {
    _unsaved.remove(itemId);
    if (!await save()) return saveError;
    return _run(() => _api.removeIndicator(id, itemId),
        'Unable to remove the indicator.');
  }
}
