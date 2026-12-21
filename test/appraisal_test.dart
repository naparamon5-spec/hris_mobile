import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/appraisal_form.dart';
import 'package:hris_mobile/data/appraisals.dart';
import 'package:hris_mobile/data/modules.dart';
import 'package:hris_mobile/data/notifications/notification_routes.dart';
import 'package:hris_mobile/screens/appraisal_cycle_screen.dart';
import 'package:hris_mobile/screens/appraisal_screen.dart';
import 'package:hris_mobile/screens/appraisals_screen.dart';

import 'fake_modules.dart';

void main() {
  late FakeServer server;
  setUp(() => server = FakeServer());

  Future<AppraisalFormController> open(Map<String, dynamic> form) async {
    server.on('GET /appraisals/a1/form', form);
    server.on('PUT /appraisals/a1/responses', {});
    final c = AppraisalFormController('a1', api: AppraisalApi(server.api));
    await c.load();
    return c;
  }

  test('modules stay hidden when the server does not have them', () async {
    final none = await ModuleAccess.load(server.api);
    expect(none.appraisals || none.managesMemos, isFalse);

    server.on('GET /appraisals/access', {'enabled': true, 'canManage': false});
    server.on('GET /memos/access',
        {'enabled': true, 'canManage': true, 'minReplyDays': 5});
    final some = await ModuleAccess.load(server.api);
    expect(some.appraisals, isTrue);
    expect(some.managesAppraisals, isFalse);
    expect(some.managesMemos, isTrue);
    expect(some.minReplyDays, 5);
  });

  test('a top mark needs a reason, and only my answers are sent', () async {
    final c = await open(appraisalForm());
    final [q1, q2] = c.form!.sections.first.questions;
    expect(c.answers, isEmpty, reason: "the employee's answer is not mine");
    expect(c.blockers, hasLength(2));

    c.setAnswer(q1.id, const Answer().mark('o4'));
    c.setAnswer(q2.id, const Answer().mark('o3'));
    expect(c.needsReason(q1), 'top');
    expect(c.blockers.single.text, contains('top mark'));

    c.setAnswer(q1.id, c.answers[q1.id]!.withComment('Led the audit'));
    expect(c.blockers, isEmpty);

    server.on('POST /appraisals/a1/submit', {});
    expect(await c.submit(), '');
    final put = server.sent('PUT', '/responses').single.body;
    expect(put['role'], 'supervisor');
    expect(put['responses'], hasLength(2));
    // Saved before it was submitted.
    final order = server.calls.map((x) => x.method).toList();
    expect(order.indexOf('PUT'), lessThan(order.indexOf('POST')));
    c.dispose();
  });

  test('answers that could not be saved are kept, and block submitting',
      () async {
    final c = await open(appraisalForm());
    server.on('PUT /appraisals/a1/responses', {'message': 'Cycle is locked.'},
        status: 400);
    c.setAnswer('q1', const Answer().mark('o3'));
    expect(await c.submit(), 'Cycle is locked.');
    expect(c.hasUnsaved, isTrue);
    expect(server.sent('POST', '/submit'), isEmpty);
    c.dispose();
  });

  testWidgets('rating on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server.on('GET /appraisals/a1/form', appraisalForm());
    server.on('PUT /appraisals/a1/responses', {});
    await tester.pumpWidget(MaterialApp(
        home: AppraisalScreen(id: 'a1', api: AppraisalApi(server.api))));
    await tester.pumpAndSettle();
    expect(find.text('Ana Reyes'), findsWidgets);
    expect(find.text('For HR'), findsNothing);

    await tester.ensureVisible(find.text('4').first);
    await tester.tap(find.text('4').first);
    await tester.pump();
    expect(find.text('A top mark needs a reason.'), findsOneWidget);
    await tester.pump(AppraisalFormController.saveDelay);
    await tester.pumpAndSettle();
    expect(server.sent('PUT', '/responses'), hasLength(1));
    expect(find.text('All answers saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the employee sees and acknowledges the result', (tester) async {
    server.on('GET /appraisals/a1/form',
        appraisalForm(role: null, isSubject: true, released: true));
    server.on('POST /appraisals/a1/acknowledge', {});
    await tester.pumpWidget(MaterialApp(
        home: AppraisalScreen(id: 'a1', api: AppraisalApi(server.api))));
    await tester.pumpAndSettle();
    expect(find.text('3.42'), findsOneWidget);
    await tester.ensureVisible(find.text('Acknowledge'));
    await tester.tap(find.text('Acknowledge'));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/acknowledge'), hasLength(1));
  });

  testWidgets('only people who are ready are released', (tester) async {
    Map<String, dynamic> member(String id, String name, String? problem) => {
          'id': id,
          'employee': {...person, 'id': id, 'name': name},
          'status': problem == null ? 'calibration' : 'draft',
          'displayScore': problem == null ? 3.1 : null,
          'raters': [],
          'missingSupervisor': problem != null,
          'releaseProblem': problem,
          'canManage': true,
        };
    server.on('GET /appraisals/admin/cycles/c1/progress', {
      'cycle': cycle(),
      'appraisals': [
        member('a1', 'Ana Reyes', null),
        member('a2', 'Carl Diaz', 'Not finished yet'),
      ],
    });
    server.on('POST /appraisals/admin/cycles/c1/release',
        {'released': 1, 'skipped': []});
    await tester.pumpWidget(MaterialApp(
        home: AppraisalCycleScreen(id: 'c1', api: AppraisalApi(server.api))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('Release'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of the people you selected'), findsOneWidget);
    await tester.tap(find.text('Release').last);
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/release').single.body['appraisalIds'], ['a1']);
  });

  test('an appraisal notification opens Appraisals, whatever its text', () {
    expect(
        screenForNotification(
            kind: 'appraisal', title: 'Reopened', body: 'Before your leave'),
        isA<AppraisalsScreen>());
  });
}
