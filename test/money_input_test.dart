import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/money_input.dart';
import 'package:hris_mobile/screens/create_other_request_screen.dart';

void main() {
  TextEditingValue edit(String text, {String before = '', int? cursor}) =>
      const MoneyFormatter().formatEditUpdate(
        TextEditingValue(text: before),
        TextEditingValue(
            text: text,
            selection:
                TextSelection.collapsed(offset: cursor ?? text.length)),
      );

  test('an amount takes only numbers and gets commas', () {
    expect(edit('500').text, '500');
    expect(edit('10000').text, '10,000');
    expect(edit('1234567.5').text, '1,234,567.5');
    expect(edit('₱50,000.00').text, '50,000.00');
    expect(edit('50a', before: '50').text, '50');
    expect(edit('-5').text, '5');
    expect(edit('abc').text, '');
    expect(edit('1.234', before: '1.23').text, '1.23');
    expect(edit('1.2.', before: '1.2').text, '1.2');
  });

  test('keeps the cursor and never multiplies the amount', () {
    // "1,000" with a 5 typed after the 1.
    expect(edit('15,000', before: '1,000', cursor: 2).selection.end, 2);
    final v = edit('1,0000', before: '1,000');
    expect((v.text, v.selection.end), ('10,000', 6));
    // Deleting the dot drops the decimals.
    expect(edit('10000', before: '100.00', cursor: 3).text, '100');
  });

  test('finishes with two decimals and sends the plain number', () {
    expect(moneyFixed('10,000'), '10,000.00');
    expect(moneyFixed('1500.5'), '1,500.50');
    expect(moneyFixed('.5'), '0.50');
    expect(moneyFixed(''), '');
    expect(moneyPlain('10,000.00'), '10000.00');
  });

  testWidgets('Loan Amount shows 10,000.00 after leaving the field',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester
        .pumpWidget(const MaterialApp(home: CreateOtherRequestScreen()));
    await tester.tap(find.text('Company ID'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Company Loan'));
    await tester.pumpAndSettle();

    final ctrl = tester
        .widget<TextField>(find.ancestor(
            of: find.text('0.00'), matching: find.byType(TextField)))
        .controller!;
    await tester.enterText(
        find.byWidgetPredicate((w) => w is TextField && w.controller == ctrl),
        '10000');
    await tester.pump();
    expect(ctrl.text, '10,000');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(ctrl.text, '10,000.00');
    expect(tester.takeException(), isNull);
  });
}
