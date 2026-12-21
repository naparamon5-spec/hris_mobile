import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/manila_date.dart';
import 'package:hris_mobile/data/memo_pdf.dart';
import 'package:hris_mobile/data/memos.dart';
import 'package:hris_mobile/screens/memo_form_screen.dart';
import 'package:hris_mobile/screens/memo_screen.dart';
import 'package:hris_mobile/screens/memos_screen.dart';

import 'fake_modules.dart';

void main() {
  late FakeServer server;
  setUp(() {
    server = FakeServer();
    server.on('GET /memos/employees', [person]);
    server.on('GET /memos/types', [nte]);
    server.on('GET /memos/violations', [
      {'id': 'v1', 'name': 'Tardiness', 'category': 'Attendance'}
    ]);
    server.on('GET /memos/employees/E1/history',
        {'memos': [], 'oldMemos': [], 'offenses': null});
  });

  test('dates are read in Manila', () {
    expect(manilaDate('2026-12-16T17:30:00.000Z', time: true),
        'Dec 17, 2026, 1:30 AM');
    expect(manilaToday(DateTime.utc(2026, 12, 31, 16)), '2027-01-01');
    expect(addDays('2026-12-28', 5), '2027-01-02');
    expect([1, 2, 3, 4, 11, 21].map(offenseLabel).join(' '),
        '1st offense 2nd offense 3rd offense 4th offense 11th offense 21st offense');
  });

  testWidgets('the list shows memos and searches on the server',
      (tester) async {
    server.on('GET /memos', {'total': 1, 'memos': [memo('issued')]});
    await tester.pumpWidget(
        MaterialApp(home: MemosScreen(api: MemoApi(server.api))));
    await tester.pumpAndSettle();
    expect(find.text('Ana Reyes'), findsOneWidget);
    expect(find.text('Issued'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ana');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(server.sent('GET', '/memos'), hasLength(2));
  });

  testWidgets('a notice to explain starts with the shortest deadline',
      (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server.on('POST /memos', memo('draft'));
    await tester.pumpWidget(MaterialApp(
        home: MemoFormScreen(minReplyDays: 5, api: MemoApi(server.api))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose an employee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Reyes'));
    await tester.pumpAndSettle();
    expect(find.text('Explanation due'), findsNothing);
    await tester.tap(find.text('Choose a type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notice to Explain'));
    await tester.pumpAndSettle();
    expect(find.text('Explanation due'), findsOneWidget);
    expect(find.text('Offense level'), findsNothing);
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    final body = server.sent('POST', '/memos').single.body;
    expect(body['employeeId'], 'E1');
    expect(body['replyDue'], addDays(manilaToday(), 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a warning needs a reason before the memo is issued',
      (tester) async {
    server.on('GET /memos/m1', memo('draft'));
    server.on('POST /memos/m1/issue', {
      'message': 'Please check',
      'warnings': ['Fewer than 5 calendar days to explain.'],
    }, status: 400);
    await tester.pumpWidget(
        MaterialApp(home: MemoScreen(id: 'm1', api: MemoApi(server.api))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Issue'));
    await tester.tap(find.text('Issue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Issue').last);
    await tester.pumpAndSettle();
    expect(find.text('Fewer than 5 calendar days to explain.'), findsOneWidget);

    await tester.tap(find.text('Issue anyway'));
    await tester.pumpAndSettle();
    expect(find.text('Please give a reason.'), findsOneWidget);
    expect(server.sent('POST', '/issue'), hasLength(1));

    server.on('POST /memos/m1/issue', memo('issued'));
    await tester.enterText(find.byType(TextField), 'Agreed with the employee');
    await tester.tap(find.text('Issue anyway'));
    await tester.pumpAndSettle();
    expect(server.sent('POST', '/issue').last.body['reason'],
        'Agreed with the employee');
    expect(find.text('MEMO-2026-0007'), findsWidgets);
  });

  test('the PDF is made, and never quietly drops a letter', () async {
    final m = Memo.fromJson(memo('issued'));
    expect((await buildMemoPdf(m, 'Test Company')).length, greaterThan(1000));
    expect(memoFields(m).toString(), isNot(contains(m.remarks)));
    final long = Memo.fromJson(
        {...memo('issued'), 'body': List.filled(300, 'A line.').join('\n')});
    expect(await buildMemoPdf(long, 'Test Company'), isNotEmpty);
    final odd = Memo.fromJson({...memo('issued'), 'body': 'Hello 你好'});
    expect(() => buildMemoPdf(odd, 'Test Company'),
        throwsA(isA<MemoPdfException>()));
  });
}
