import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/session.dart';
import 'package:website/pages/teams/team_page.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _side(int id, String school) => {
      'id': id,
      'name': '$school Football 1st Team',
      'level': '1st_team',
      'school': {'id': id * 10, 'name': school, 'province': 'Gauteng', 'town': 'Soweto'},
    };

Map<String, dynamic> _fixture(int id, String status, {int? home, int? away}) => {
      'id': id,
      'matchDate': DateTime.utc(2026, 8, 15, 13).toIso8601String(),
      'status': status,
      'matchType': 'league',
      'sport': {'id': 7, 'name': 'Football'},
      'homeTeam': _side(4, 'Protea Glen'),
      'awayTeam': _side(5, 'Northview High'),
      'score': home == null ? null : {'home': home, 'away': away},
    };

Future<List<http.Request>> _pump(WidgetTester tester, {String route = '/team?id=4', bool missing = false, bool noGames = false}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seen = <http.Request>[];
  final session = Session(ApiClient(
    baseUrl: 'http://api.test',
    httpClient: MockClient((r) async {
      seen.add(r);
      final path = r.url.path;
      if (path == '/api/teams/4/record') {
        if (missing) return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'Team not found'}});
        return _json(200, {
          'team': {
            ..._side(4, 'Protea Glen'),
            'genderCategory': 'boys',
            'sport': {'id': 7, 'name': 'Football'},
            'playerCount': 18,
            'coach': {'id': 1, 'name': 'Thabo Mokoena'},
            'description': 'The school first team.',
            'foundedYear': 1999,
          },
          'record': noGames
              ? {'played': 0, 'won': 0, 'drawn': 0, 'lost': 0, 'pointsFor': 0, 'pointsAgainst': 0, 'winRate': null, 'form': []}
              : {
                  'played': 4, 'won': 3, 'drawn': 0, 'lost': 1, 'pointsFor': 9, 'pointsAgainst': 4,
                  'winRate': 75, 'averageScored': 2.3, 'averageConceded': 1, 'form': ['W', 'L', 'W', 'W'],
                },
        });
      }
      if (path == '/api/fixtures') {
        final past = r.url.queryParameters['when'] == 'past';
        if (noGames) return _json(200, {'fixtures': []});
        return _json(200, {'fixtures': [past ? _fixture(1, 'finished', home: 3, away: 1) : _fixture(2, 'scheduled')]});
      }
      return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
    }),
  ));
  await tester.pumpWidget(SessionScope(
    session: session,
    child: MaterialApp(onGenerateRoute: (_) => MaterialPageRoute<void>(settings: RouteSettings(name: route), builder: (_) => const TeamPage())),
  ));
  await tester.pumpAndSettle();
  return seen;
}

void main() {
  testWidgets('shows who the team is, its record, form and matches without signing in', (tester) async {
    final seen = await _pump(tester);
    expect(find.byWidgetPredicate((w) => w is Text && (w.data ?? '').toLowerCase() == 'protea glen football 1st team'), findsWidgets);
    expect(find.text('Thabo Mokoena'), findsOneWidget);
    expect(find.text('1st Team'), findsOneWidget);
    expect(find.text('Boys'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('W'), findsNWidgets(3));
    expect(find.text('L'), findsOneWidget);
    expect(find.text('COMING UP'), findsOneWidget);
    expect(find.text('LATEST RESULTS'), findsOneWidget);
    expect(seen.where((r) => r.url.path == '/api/fixtures').every((r) => r.url.queryParameters['teamId'] == '4'), isTrue);
  });

  testWidgets('a team with no finished matches says so', (tester) async {
    await _pump(tester, noGames: true);
    expect(find.text('No finished matches yet.'), findsOneWidget);
    expect(find.text('No matches scheduled.'), findsOneWidget);
    expect(find.text('No results yet.'), findsOneWidget);
  });

  testWidgets('an unknown team gets a plain message', (tester) async {
    await _pump(tester, missing: true);
    expect(find.text('We could not find that team.'), findsOneWidget);
  });

  testWidgets('a link without an id gets the same message', (tester) async {
    await _pump(tester, route: '/team');
    expect(find.text('We could not find that team.'), findsOneWidget);
  });
}
