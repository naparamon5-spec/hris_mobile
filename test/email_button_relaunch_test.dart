// The email's Approve / Disapprove button must work every time it is tapped,
// in the whole running app (HrisApp), not only the first time:
//   - tapped, cancelled, then tapped again
//   - the same after the app was closed and reopened by the link
//   - tapped while the app sat in the background long enough to be signed out
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/app_session.dart';
import 'package:hris_mobile/main.dart';
import 'package:hris_mobile/screens/company_select_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  late Directory tmp;
  MockStreamHandlerEventSink? links;
  var uptime = 1000000;
  final calls = <String>[];

  String link(String action, String id) {
    final body = base64Url
        .encode(utf8.encode(jsonEncode({'v': 3, 'a': action, 'i': id})))
        .replaceAll('=', '');
    return 'https://hris-api.ardentnetworks.com.ph/email-action?token=$body.sig';
  }

  final server = MockClient((req) async {
    calls.add('${req.method} ${req.url.path}');
    if (req.url.path.endsWith('/auth/logout')) {
      await Future<void>.delayed(const Duration(seconds: 1)); // a real network
    }
    if (req.url.path.endsWith('/public/email-action')) {
      return http.Response(
          jsonEncode({
            'ok': true,
            'message': 'LOA#1 has been approved.',
            'type': 'loa',
            'id': '1',
            'action': 'approve',
            'witness': false,
          }),
          200,
          headers: {'content-type': 'application/json'});
    }
    return http.Response('{"data":[]}', 200,
        headers: {'content-type': 'application/json'});
  });

  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.test/api/v1');
    tmp = Directory.systemTemp.createTempSync('hris_test');
    http.runWithClient(() => AppSession.instance, () => server);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  setUp(() {
    calls.clear();
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
        appName: 'ANI HRIS',
        packageName: 'com.ardentnetworks.hris',
        version: '9.9.9',
        buildNumber: '1',
        buildSignature: '');
    AppSession.instance.api.accessToken = null;
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path);
    m.setMockMethodCallHandler(
        const MethodChannel('com.ardentnetworks.hris/clock'),
        (_) async => uptime);
    m.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.app_links/messages'),
        (_) async => null);
    m.setMockStreamHandler(const EventChannel('com.llfbandit.app_links/events'),
        MockStreamHandler.inline(onListen: (_, sink) {
      links = sink;
    }));
  });

  Future<void> wait(WidgetTester t, int ms) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  // A fresh start of the app, up to the first real screen.
  Future<void> launch(WidgetTester t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpWidget(HrisApp(key: UniqueKey()));
    await wait(t, 4000);
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await wait(t, 2000);
    expect(find.byType(CompanySelectScreen), findsOneWidget);
  }

  // What the OS does when the email's button is tapped.
  Future<void> deliver(WidgetTester t, String url) async {
    links!.success(url);
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
  }

  Future<void> tapInEmail(WidgetTester t, String url) async {
    await deliver(t, url);
    await wait(t, 1000);
  }

  // Lets plugins that aren't faked here (push, badge) answer "not available".
  Future<void> settlePlugins(WidgetTester t, int ms) async {
    for (var i = 0; i < ms ~/ 500; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await wait(t, 500);
    }
  }

  void goTo(WidgetTester t, List<AppLifecycleState> states) {
    for (final s in states) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
  }

  final prompt = find.text('Approve this request?');

  // One test on purpose: the app's start-up state is shared for the whole run,
  // as it is on a phone. Every case runs; the ones that fail are listed.
  testWidgets('the email button works every time it is tapped', (t) async {
    final failed = <String>[];
    Future<void> scenario(String name, Future<void> Function() body) async {
      try {
        await body();
      } on TestFailure catch (e) {
        failed.add('$name => ${e.message}');
      }
      // Leave nothing open for the next case.
      for (final b in ['Cancel', 'OK']) {
        if (find.text(b).evaluate().isNotEmpty) await t.tap(find.text(b).last);
        await wait(t, 500);
      }
      AppSession.instance.api.accessToken = null;
      await wait(t, 5000);
    }

    await launch(t);

    await scenario('tapped, cancelled, tapped again', () async {
      await tapInEmail(t, link('approve', '1'));
      expect(prompt, findsOneWidget, reason: 'first tap did nothing');
      await t.tap(find.text('Cancel'));
      await wait(t, 5000);
      await tapInEmail(t, link('approve', '1'));
      expect(prompt, findsOneWidget, reason: 'second tap did nothing');
    });

    await scenario('one tap delivered twice (iOS)', () async {
      await deliver(t, link('approve', '2'));
      await deliver(t, link('approve', '2'));
      await wait(t, 1000);
      expect(prompt, findsOneWidget, reason: 'asked twice for one tap');
      await t.tap(find.text('Cancel'));
      await wait(t, 5000);
      expect(prompt, findsNothing, reason: 'asked twice for one tap');
    });

    await scenario('Approve tapped, then Disapprove instead', () async {
      await tapInEmail(t, link('approve', '6'));
      expect(prompt, findsOneWidget, reason: 'first tap did nothing');
      await tapInEmail(t, link('disapprove', '6'));
      expect(find.text('Disapprove this request?'), findsOneWidget,
          reason: 'second tap did nothing');
      await t.tap(find.text('Cancel').last);
      await wait(t, 1000);
      expect(prompt, findsNothing, reason: 'the first prompt was left behind');
    });

    await scenario('cancelled, app closed, tapped again', () async {
      await launch(t);
      await tapInEmail(t, link('approve', '3'));
      expect(prompt, findsOneWidget, reason: 'first tap did nothing');
      await t.tap(find.text('Cancel'));
      await wait(t, 5000);
      await launch(t);
      await tapInEmail(t, link('approve', '3'));
      expect(prompt, findsOneWidget, reason: 'tap after a restart did nothing');
    });

    await scenario('decided, then Android hands the link over again', () async {
      await launch(t);
      await tapInEmail(t, link('approve', '4'));
      await t.tap(find.widgetWithText(ElevatedButton, 'Approve'));
      await wait(t, 3000);
      expect(calls, contains('POST /api/v1/public/email-action'),
          reason: 'decision was not sent');
      await t.tap(find.text('OK'));
      await wait(t, 5000);
      await launch(t);
      await tapInEmail(t, link('approve', '4'));
      expect(prompt, findsNothing, reason: 'asked again for a decided request');
    });

    await scenario('tapped after 4 minutes in the background', () async {
      calls.clear();
      AppSession.instance.api.accessToken = 'signed-in';
      goTo(t, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await wait(t, 500);
      uptime += 4 * 60 * 1000;
      // Android: the link arrives first, then the app comes to the front.
      await deliver(t, link('approve', '5'));
      goTo(t, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await settlePlugins(t, 8000);
      expect(calls, contains('POST /api/v1/auth/logout'),
          reason: 'the 3-minute sign-out must still happen');
      expect(prompt, findsOneWidget, reason: 'the sign-out removed the prompt');
      await t.tap(find.widgetWithText(ElevatedButton, 'Approve'));
      await wait(t, 3000);
      expect(calls, contains('POST /api/v1/public/email-action'),
          reason: 'decision was not sent');
      expect(find.text('LOA#1 has been approved.'), findsOneWidget,
          reason: 'no result shown');
    });

    expect(failed, isEmpty);
  });
}
