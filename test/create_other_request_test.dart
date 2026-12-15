import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/screens/create_other_request_screen.dart';

void main() {
  testWidgets('Benefits Upgrade month can be picked on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
        const MaterialApp(home: CreateOtherRequestScreen()));
    await tester.tap(find.text('Company ID'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Benefits Upgrade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Benefits Upgrade'));
    await tester.pumpAndSettle();

    expect(find.text('January'), findsOneWidget);
    await tester.tap(find.text('January'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('September'));
    await tester.pumpAndSettle();

    expect(find.text('September'), findsOneWidget);
    expect(find.text('January'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
