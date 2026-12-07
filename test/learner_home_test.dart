import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/learner_api.dart';
import 'package:website/api/session.dart';
import 'package:website/pages/learner/learner_home_page.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _team(int id, String name, {String? membership, bool favorite = false, String school = 'Northview High'}) => {
      'id': id,
      'name': name,
      'level': 'u19',
      'ageGroup': 'U/19',
      'sport': {'id': 7, 'name': 'Rugby'},
      'school': {'id': 3, 'name': school},
      'membership': membership,
      'favorite': favorite,
    };

class _Backend {
  _Backend({this.role = 'learner'});

  final String role;
  List<Map<String, dynamic>> mine = [];
  Map<String, String?> membership = {'11': null, '12': 'active'};
  bool joinConflict = false;
  bool schoolFollowed = true;
  final calls = <String>[];

  http.Response handle(http.Request r) {
    final call = '${r.method} ${r.url.path}';
    calls.add(call);
    final path = r.url.path;
    if (path == '/api/auth/login') {
      return _json(200, {'accessToken': 'A', 'refreshToken': 'R', 'user': {'id': 7, 'role': role, 'firstName': 'Lee'}});
    }
    if (path == '/api/me/teams') {
      return _json(200, {
        'teams': [
          if (membership['12'] == 'active')
            {'status': 'active', 'jerseyNumber': 9, 'position': 'Striker', 'team': _team(12, 'Northview Rugby U19')},
          if (membership['11'] == 'pending') {'status': 'pending', 'team': _team(11, 'Northview Netball U19')},
        ],
      });
    }
    if (path == '/api/me/school-sports') {
      return _json(200, {
        'school': {'id': 3, 'name': 'Northview High'},
        'sports': [
          {
            'sport': {'id': 7, 'name': 'Rugby'},
            'mySport': true,
            'teams': [_team(12, 'Northview Rugby U19', membership: membership['12'])],
          },
          {
            'sport': {'id': 8, 'name': 'Netball'},
            'mySport': false,
            'teams': [_team(11, 'Northview Netball U19', membership: membership['11'])],
          },
        ],
        'addedTeams': [],
      });
    }
    if (path == '/api/me/favorites') {
      return _json(200, {
        'sports': [
          {'id': 7, 'name': 'Rugby'}
        ],
        'teams': [_team(40, 'Protea Glen Rugby U19', favorite: true, school: 'Protea Glen Secondary')],
        'schools': schoolFollowed
            ? [
                {'id': 5, 'name': 'Protea Glen Secondary', 'town': 'Soweto', 'province': 'Gauteng'}
              ]
            : [],
        'competitions': [
          {'id': 11, 'name': 'Gauteng Rugby U19 Championship', 'sport': {'id': 7, 'name': 'Rugby'}}
        ],
      });
    }
    if (path == '/api/teams/11/join-requests' && r.method == 'POST') {
      if (joinConflict) return _json(409, {'error': {'code': 'REQUEST_PENDING', 'message': 'You have already asked to join this team'}});
      membership['11'] = 'pending';
      return _json(201, {'member': {}});
    }
    if (path == '/api/teams/11/membership' && r.method == 'DELETE') {
      membership['11'] = null;
      return _json(200, {'message': 'ok'});
    }
    if (path == '/api/teams/12/membership' && r.method == 'DELETE') {
      membership['12'] = null;
      return _json(200, {'message': 'You have left the team'});
    }
    if (path == '/api/me/favorites/schools/5' && r.method == 'DELETE') {
      schoolFollowed = false;
      return _json(200, {});
    }
    if (path == '/api/sports') {
      return _json(200, {
        'sports': [
          {'id': 7, 'name': 'Rugby'},
          {'id': 8, 'name': 'Netball'},
        ],
      });
    }
    if (path.startsWith('/api/me/favorites/') || path.startsWith('/api/competitions/')) return _json(200, {});
    return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
  }
}

Future<_Backend> _pump(WidgetTester tester, {String role = 'learner', bool signIn = true}) async {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final b = _Backend(role: role);
  final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
  if (signIn) await session.login('lee@x.co.za', 'Passw0rdOK');
  await tester.pumpWidget(SessionScope(session: session, child: const MaterialApp(home: LearnerHomePage())));
  await tester.pumpAndSettle();
  return b;
}

void main() {
  testWidgets('a learner sees their teams, their school and what they follow', (tester) async {
    await _pump(tester);
    expect(find.text('Welcome, Lee.'), findsOneWidget);
    expect(find.text('ON THE TEAM'), findsWidgets);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('NORTHVIEW HIGH'), findsOneWidget);
    expect(find.text('ASK TO JOIN'), findsOneWidget);
    expect(find.text('Protea Glen Secondary'), findsOneWidget);
    expect(find.text('Gauteng Rugby U19 Championship'), findsOneWidget);
    expect(find.text('Protea Glen Rugby U19'), findsOneWidget);
    expect(find.text('Rugby'), findsWidgets);
  });

  testWidgets('asking to join a team sends the request and shows it as waiting', (tester) async {
    final b = await _pump(tester);
    await tester.tap(find.text('ASK TO JOIN'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('POST /api/teams/11/join-requests'));
    expect(find.text('Request sent. Your coach will answer it.'), findsOneWidget);
    expect(find.text('WAITING FOR THE COACH'), findsWidgets);
    expect(find.text('Cancel request'), findsOneWidget);

    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('DELETE /api/teams/11/membership'));
    expect(find.text('ASK TO JOIN'), findsOneWidget);
  });

  testWidgets('a request that already exists says so in plain words', (tester) async {
    final b = await _pump(tester);
    b.joinConflict = true;
    await tester.tap(find.text('ASK TO JOIN'));
    await tester.pumpAndSettle();
    expect(find.text('You have already asked to join this team.'), findsOneWidget);
  });

  testWidgets('leaving a team removes it from My teams', (tester) async {
    final b = await _pump(tester);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('DELETE /api/teams/12/membership'));
    expect(find.text('You left Northview Rugby U19.'), findsOneWidget);
    expect(find.text('Leave'), findsNothing);
  });

  testWidgets('unfollowing a school and starring a team call the backend', (tester) async {
    final b = await _pump(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Unfollow').first);
    await tester.pumpAndSettle();
    expect(b.calls, contains('DELETE /api/me/favorites/schools/5'));
    expect(find.text('Protea Glen Secondary'), findsNothing);

    await tester.tap(find.byTooltip('Stop following this team'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('DELETE /api/me/favorites/teams/40'));
  });

  test('a team level is shown the way the rest of the site shows it', () {
    expect(LearnerTeam.fromJson({'id': 1, 'name': 'X', 'level': '1st_team'}).level, '1st Team');
    expect(LearnerTeam.fromJson({'id': 1, 'name': 'X', 'level': 'u16'}).level, 'U/16');
    expect(LearnerTeam.fromJson({'id': 1, 'name': 'X', 'level': 'u16', 'ageGroup': 'U/16'}).level, 'U/16');
  });

  testWidgets('favourite sports are chips that switch on and off', (tester) async {
    final b = await _pump(tester);
    expect(tester.widget<FilterChip>(find.byKey(const ValueKey('sport-7'))).selected, isTrue);
    expect(tester.widget<FilterChip>(find.byKey(const ValueKey('sport-8'))).selected, isFalse);

    await tester.tap(find.byKey(const ValueKey('sport-8')));
    await tester.pumpAndSettle();
    expect(b.calls, contains('PUT /api/me/favorites/sports/8'));

    await tester.tap(find.byKey(const ValueKey('sport-7')));
    await tester.pumpAndSettle();
    expect(b.calls, contains('DELETE /api/me/favorites/sports/7'));
  });

  testWidgets('a visitor is asked to log in, and a coach is told this page is for players', (tester) async {
    final visitor = await _pump(tester, signIn: false);
    expect(find.text('Log in to continue'.toUpperCase()), findsOneWidget);
    expect(visitor.calls.where((c) => c.contains('/api/me/')), isEmpty);

    final coach = await _pump(tester, role: 'coach');
    expect(find.text('PLAYERS ONLY'), findsOneWidget);
    expect(coach.calls.where((c) => c.contains('/api/me/')), isEmpty);
  });
}
