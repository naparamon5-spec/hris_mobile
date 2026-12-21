// Made-up appraisal and memo answers, in the shapes hris-server sends.
import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:hris_mobile/data/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Call = ({String method, String path, Map<String, dynamic> body});

class FakeServer {
  FakeServer() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.test/api/v1');
    api = ApiClient(
      httpClient: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v1', '');
        calls.add((
          method: req.method,
          path: path,
          body: req.body.isEmpty
              ? {}
              : (jsonDecode(req.body) as Map).cast<String, dynamic>(),
        ));
        final answer = routes['${req.method} $path'];
        if (answer == null) return http.Response('{"message":"Not found"}', 404);
        final (status, body) = answer();
        return http.Response(jsonEncode(body), status,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    )..accessToken = 'test';
  }

  late final ApiClient api;
  final calls = <Call>[];
  final routes = <String, (int, Object) Function()>{};

  void on(String route, Object body, {int status = 200}) =>
      routes[route] = () => (status, body);

  List<Call> sent(String method, String pathEnd) => calls
      .where((c) => c.method == method && c.path.endsWith(pathEnd))
      .toList();
}

const person = {
  'id': 'E1',
  'name': 'Ana Reyes',
  'department': 'Accounting',
  'position': 'Senior Accountant',
};

Map<String, dynamic> cycle([String status = 'active']) => {
      'id': 'c1',
      'name': 'Annual Appraisal 2026',
      'periodStart': '2026-01-01',
      'periodEnd': '2026-12-31',
      'status': status,
      'requireSelfBeforeSupervisor': false,
      'hrReviewRequired': true,
    };

Map<String, dynamic> rating(String id, String label) => {
      'id': id,
      'label': label,
      'itemType': 'rating',
      'isRequired': true,
      'requiresCommentAbove': 4,
      'requiresCommentBelow': 1,
      'ratedBy': ['self', 'supervisor'],
      'scale': {
        'allowNa': false,
        'options': [
          for (var i = 1; i <= 4; i++)
            {
              'id': 'o$i',
              'label': '$i',
              'value': i,
              'description': 'What a mark of $i means',
              'isNa': false,
            },
        ],
      },
    };

Map<String, dynamic> appraisalForm({
  String? role = 'supervisor',
  bool canManage = false,
  bool isSubject = false,
  bool released = false,
}) =>
    {
      'appraisal': {
        'id': 'a1',
        'employee': person,
        'status': released ? 'released' : 'self_submitted',
        'scoreScale': {'min': 1, 'max': 4},
        'computedDisplayScore': released ? 3.42 : null,
        'displayScore': released ? 3.42 : null,
        'finalBand': released ? {'label': 'Exceeds Expectations'} : null,
        'releasedAt': released ? '2026-12-18T02:00:00.000Z' : null,
        'raters': [
          {
            'id': 'r1',
            'role': 'self',
            'employee': {'id': 'E1', 'name': 'Ana Reyes'},
            'status': 'submitted',
          },
          {
            'id': 'r2',
            'role': 'supervisor',
            'employee': {'id': 'E2', 'name': 'Ben Cruz'},
            'status': released ? 'submitted' : 'in_progress',
          },
        ],
        'responses': [
          {'raterId': 'r1', 'questionId': 'q1', 'optionId': 'o3', 'comment': ''},
        ],
        'visibility': {
          'canManage': canManage,
          'isSubject': isSubject,
          'released': released,
          'myRoles': [?role],
        },
      },
      'cycle': cycle(),
      'form': {
        'sections': [
          {
            'id': 's1',
            'title': 'Core Values',
            'weight': 40,
            'isScored': true,
            'allowsCustomItems': false,
            'items': [
              rating('q1', 'Works well with other departments.'),
              rating('q2', 'Finishes work on time.'),
            ],
          },
        ],
      },
      'myRater': role == null
          ? null
          : {
              'id': role == 'self' ? 'r1' : 'r2',
              'role': role,
              'status': 'in_progress',
              'blockedReason': null,
            },
    };

const nte = {
  'id': 't1',
  'name': 'Notice to Explain',
  'kind': 'disciplinary',
  'needsViolation': true,
  'countsAsOffense': false,
  'hasReplyDeadline': true,
  'isActive': true,
};

Map<String, dynamic> memo(String status) => {
      'id': 'm1',
      'memoNo': status == 'draft' ? null : 'MEMO-2026-0007',
      'status': status,
      'type': nte,
      'violation': {'id': 'v1', 'name': 'Tardiness', 'category': 'Attendance'},
      'employee': person,
      'memoDate': '2026-12-16',
      'incidentDate': '2026-12-15',
      'replyDue': '2026-12-21',
      'subject': 'Late arrival on December 15',
      'body': 'You were “late” – please explain.\n\nThank you.',
      'remarks': 'Second time this month.',
      'updatedAt': '2026-12-16T01:00:00.000Z',
      'follows': [],
      'followUps': [],
    };
