import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/app_session.dart';
import 'package:hris_mobile/screens/dashboard_screen.dart';
import 'package:hris_mobile/screens/requests_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final routes = <String, Object>{};

  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.test/api/v1');
    // The app's own session, talking to a fake server.
    http.runWithClient(
      () => AppSession.instance.api.accessToken = 'test',
      () => MockClient((req) async {
        final body = routes[req.url.path.replaceFirst('/api/v1', '')];
        return http.Response(
            jsonEncode(body ?? {'message': 'Off'}), body == null ? 404 : 200,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  setUp(() {
    routes.clear();
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  Future<void> open(WidgetTester tester,
      [Widget screen = const RequestsScreen()]) async {
    tester.view.physicalSize = const Size(375, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: screen)));
    await tester.pumpAndSettle();
  }

  testWidgets('the menu shows only what the server switched on',
      (tester) async {
    await open(tester);
    expect(find.text('Other Requests'), findsOneWidget);
    expect(find.text('My Community'), findsNothing);
    expect(find.text('Appraisals'), findsNothing);
    expect(find.text('Memos'), findsNothing);
  });

  testWidgets('HR sees all of it', (tester) async {
    routes['/appraisals/access'] = {'enabled': true, 'canManage': true};
    routes['/memos/access'] = {'enabled': true, 'canManage': true};
    await open(tester);
    expect(find.text('Appraisals'), findsOneWidget);
    expect(find.text('Manage appraisals'), findsOneWidget);
    // Appraisals sits in Record / Request, right after Other Requests.
    double top(String label) => tester.getTopLeft(find.text(label)).dy;
    expect(top('Appraisals'), greaterThan(top('Other Requests')));
    expect(top('Appraisals'), lessThan(top('Manage appraisals')));
    expect(find.text('PERFORMANCE'), findsNothing);
    expect(find.text('Memos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Community opens from Home and shows real contact details', (tester) async {
    const ana = {
      'id': 'E1',
      'name': 'Ana Reyes',
      'role': 'Accountant',
      'department': 'Accounting',
      'photo': '',
    };
    routes['/auth/directory'] = {
      'data': [
        ana,
        // The same person again, for a second position.
        {...ana, 'role': 'Trainer', 'department': 'Training'},
        {...ana, 'id': 'E2', 'name': 'Ben Cruz', 'department': 'Sales'},
      ]
    };
    routes['/auth/directory/E1'] = {
      'data': {...ana, 'full_name': 'Ana Reyes', 'mobile': '09150000000'}
    };
    routes['/auth/directory/locals'] = {
      'data': [
        {'id': '1', 'name': 'Reception', 'local': '101', 'location': 'Lobby'}
      ]
    };
    await open(tester, const DashboardScreen());
    await tester.tap(find.byTooltip('My Community'));
    await tester.pumpAndSettle();
    expect(find.text('2 people'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'accounting');
    await tester.pumpAndSettle();
    expect(find.text('Ben Cruz'), findsNothing);
    expect(find.text('Accountant / Trainer · Accounting / Training'),
        findsOneWidget);
    await tester.tap(find.text('Ana Reyes'));
    await tester.pumpAndSettle();
    expect(find.text('09150000000'), findsOneWidget);
    // No e-mail in HRIS, so no row; and no call or message buttons.
    for (final gone in ['Email', 'Call', 'Message']) {
      expect(find.text(gone), findsNothing);
    }
    await tester.tap(find.byTooltip('Copy mobile'));
    await tester.pump();
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byTooltip('Copied'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Phone directory'));
    await tester.pumpAndSettle();
    expect(find.text('Local 101'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
