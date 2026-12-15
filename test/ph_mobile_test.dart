import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/ph_mobile.dart';
import 'package:hris_mobile/screens/create_other_request_screen.dart';

void main() {
  test('reads every common way to write a PH mobile number', () {
    for (final s in [
      '9171234567', '09171234567', '+639171234567', '63 917 123 4567', //
      '0917-123-4567', '(0917) 123 4567',
    ]) {
      expect(phMobileDigits(s), '9171234567', reason: s);
      expect(isPhMobile(s), isTrue, reason: s);
    }
    for (final s in ['', 'abc', '917123456', '+1 202 555 0123', '8123 4567']) {
      expect(isPhMobile(s), isFalse, reason: s);
    }
  });

  testWidgets('Company ID contact number takes only PH mobile digits',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester
        .pumpWidget(const MaterialApp(home: CreateOtherRequestScreen()));

    expect(find.text('+63'), findsOneWidget);
    final field = find.ancestor(
        of: find.text('+63'), matching: find.byType(TextField));
    final ctrl = tester.widget<TextField>(field).controller!;
    final target = find.byWidgetPredicate(
        (w) => w is TextField && w.controller == ctrl);

    await tester.enterText(target, '+63 917 abc 123 4567 89');
    expect(ctrl.text, '917-123-4567');
    await tester.enterText(target, '9171');
    expect(ctrl.text, '917-1');
    expect(ctrl.selection.baseOffset, 5); // cursor after the typed digit
    expect(find.text('Format: +63 917-123-4567'), findsOneWidget);

    // Every digit typed shows up, whatever it starts with.
    var typed = '';
    await tester.enterText(target, '');
    for (final (key, shown) in [
      ('0', '0'), ('9', '9'), ('1', '91'), ('7', '917'), ('1', '917-1'), //
    ]) {
      typed = ctrl.text + key;
      await tester.enterText(target, typed);
      expect(ctrl.text, shown);
    }
    await tester.enterText(target, '1234');
    await tester.pump();
    expect(ctrl.text, '123-4');
    expect(find.text('The number must start with 9'), findsOneWidget);

    // Email comes before Contact Number, Relationship after it.
    double y(String label) => tester.getTopLeft(find.textContaining(label)).dy;
    expect(y('Email'), lessThan(y('Contact Number')));
    expect(y('Relationship'), greaterThan(y('Contact Number')));
    expect(tester.takeException(), isNull);
  });
}
