import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/session.dart';
import 'package:website/data/api_matches.dart';
import 'package:website/pages/matches/match_page.dart';
import 'package:website/widgets/site/match_rows.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _team(int id, String school) => {
      'id': id,
      'name': '$school Rugby U19',
      'level': 'u19',
      'school': {'id': id * 10, 'name': school, 'province': 'Gauteng', 'town': 'Soweto'},
    };

Map<String, dynamic> _fixture({String status = 'finished', int? home = 5, int? away = 29, Map<String, int>? pending, bool report = false}) => {
      'id': 99,
      'matchDate': DateTime.utc(2026, 8, 15, 13).toIso8601String(),
      'status': status,
      'venue': 'Northview High Sports Ground',
      'matchType': 'league',
      'competition': {'id': 11, 'name': 'Gauteng Rugby U19 Championship'},
      'sport': {'id': 7, 'name': 'Rugby'},
      'homeTeam': _team(4, 'Northview High'),
      'awayTeam': _team(5, 'Protea Glen Secondary'),
      'score': home == null ? null : {'home': home, 'away': away},
      'pendingGoals': pending,
      'reportFiled': report,
    };

Map<String, dynamic> _goal(int id, String side, int minute, String? player, {String status = 'confirmed', int points = 1}) => {
      'id': id,
      'side': side,
      'team': {'id': side == 'home' ? 4 : 5, 'name': 'T'},
      'points': points,
      'minute': minute,
      'player': player == null ? null : {'id': id, 'name': player},
      'status': status,
    };

class _Backend {
  Map<String, dynamic> fixture = _fixture();
  List<Map<String, dynamic>> goals = [];
  bool missing = false;
  bool report = false;
  final seen = <http.Request>[];

  http.Response handle(http.Request r) {
    seen.add(r);
    final path = r.url.path;
    if (path == '/api/auth/login') {
      return _json(200, {'accessToken': 'A', 'refreshToken': 'R', 'user': {'id': 7, 'role': 'learner', 'firstName': 'Lee'}});
    }
    if (path == '/api/fixtures/99/goals') {
      if (missing) return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'Fixture not found'}});
      return _json(200, {'fixture': fixture, 'goals': goals, 'score': {'home': 0, 'away': 0}});
    }
    if (path == '/api/fixtures/99/lineups') {
      return _json(200, {
        'home': {
          'teamId': 4,
          'submitted': true,
          'lineup': {
            'formation': '4-4-2',
            'starters': [
              {'userId': 1, 'name': 'Sipho Dlamini', 'jerseyNumber': 9, 'position': 'Striker'}
            ],
            'bench': [
              {'userId': 2, 'name': 'Bheki Zulu', 'jerseyNumber': 15}
            ],
          },
        },
        'away': {'teamId': 5, 'submitted': false, 'lineup': null},
      });
    }
    if (path == '/api/fixtures/99/report') {
      return _json(200, {'report': {'summary': 'A tight match until the second half.', 'author': {'name': 'Thabo Mokoena'}}});
    }
    return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
  }
}

Future<_Backend> _pump(WidgetTester tester, {_Backend? backend, bool signedIn = false, String route = '/match?id=99'}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final b = backend ?? _Backend();
  final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
  if (signedIn) await session.login('lee@x.co.za', 'Passw0rdOK');
  await tester.pumpWidget(SessionScope(
    session: session,
    child: MaterialApp(onGenerateRoute: (_) => MaterialPageRoute<void>(settings: RouteSettings(name: route), builder: (_) => const MatchPage())),
  ));
  await tester.pumpAndSettle();
  return b;
}

void main() {
  testWidgets('a finished match shows the score and who won, without signing in', (tester) async {
    final b = await _pump(tester);
    expect(find.text('5 - 29'), findsOneWidget);
    expect(find.text('Protea Glen Secondary won'), findsOneWidget);
    expect(find.text('FULL TIME'), findsOneWidget);
    expect(find.text('Northview High Sports Ground'), findsOneWidget);
    expect(find.textContaining('Gauteng Rugby U19 Championship'), findsWidgets);
    expect(b.seen.every((r) => !r.headers.containsKey('Authorization')), isTrue);
    expect(b.seen.any((r) => r.url.path.endsWith('/lineups')), isFalse);
    expect(find.text('Sign in to see the team lineups.'), findsOneWidget);
  });

  testWidgets('a draw is called a draw', (tester) async {
    final b = _Backend()..fixture = _fixture(home: 2, away: 2);
    await _pump(tester, backend: b);
    expect(find.text('Draw'), findsOneWidget);
  });

  testWidgets('the goals that count are listed; waiting and disputed ones are not', (tester) async {
    final b = _Backend()
      ..goals = [
        _goal(1, 'home', 12, 'Sipho Dlamini'),
        _goal(2, 'away', 40, null, points: 5),
        _goal(3, 'away', 55, 'Waiting Player', status: 'pending'),
        _goal(4, 'home', 60, 'Disputed Player', status: 'disputed'),
      ];
    await _pump(tester, backend: b);
    expect(find.text("12'"), findsOneWidget);
    expect(find.text('Sipho Dlamini (Northview High)'), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
    expect(find.textContaining('Waiting Player'), findsNothing);
    expect(find.textContaining('Disputed Player'), findsNothing);
  });

  testWidgets('signed in, the lineups and the match report show', (tester) async {
    final b = _Backend()..fixture = _fixture(report: true);
    await _pump(tester, backend: b, signedIn: true);
    expect(find.text('9. Sipho Dlamini · Striker'), findsOneWidget);
    expect(find.text('Formation 4-4-2'), findsOneWidget);
    expect(find.text('15. Bheki Zulu'), findsOneWidget);
    expect(find.text('Lineup not available.'), findsOneWidget);
    expect(find.text('A tight match until the second half.'), findsOneWidget);
    expect(find.text('By Thabo Mokoena'), findsOneWidget);
  });

  testWidgets('a sign-in that is restored after the page opens still brings the lineups', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final b = _Backend();
    final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
    await tester.pumpWidget(SessionScope(
      session: session,
      child: MaterialApp(onGenerateRoute: (_) => MaterialPageRoute<void>(settings: const RouteSettings(name: '/match?id=99'), builder: (_) => const MatchPage())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see the team lineups.'), findsOneWidget);

    await session.login('lee@x.co.za', 'Passw0rdOK');
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see the team lineups.'), findsNothing);
    expect(find.text('9. Sipho Dlamini · Striker'), findsOneWidget);

    await session.logout();
    await tester.pumpAndSettle();
    expect(find.text('9. Sipho Dlamini · Striker'), findsNothing);
    expect(find.text('Sign in to see the team lineups.'), findsOneWidget);
  });

  testWidgets('an upcoming match shows VS and no lineups', (tester) async {
    final b = _Backend()..fixture = _fixture(status: 'scheduled', home: null, away: null);
    await _pump(tester, backend: b, signedIn: true);
    expect(find.text('VS'), findsOneWidget);
    expect(find.text('UPCOMING'), findsOneWidget);
    expect(find.text('Lineups'), findsNothing);
    expect(b.seen.any((r) => r.url.path.endsWith('/lineups')), isFalse);
  });

  testWidgets('a live match shows the goals waiting, and refreshes by itself', (tester) async {
    final b = _Backend()..fixture = _fixture(status: 'live', home: 1, away: 0, pending: {'home': 0, 'away': 1});
    await _pump(tester, backend: b);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('1 - 0'), findsOneWidget);
    expect(find.text('1 goal is waiting for the other coach to confirm.'), findsOneWidget);

    b.fixture = _fixture(status: 'live', home: 1, away: 1);
    await tester.pump(matchPollInterval);
    await tester.pumpAndSettle();
    expect(find.text('1 - 1'), findsOneWidget);
    expect(find.textContaining('waiting for the other coach'), findsNothing);

    // Leaving the page stops the refreshing.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(matchPollInterval * 2);
  });

  testWidgets('a match that does not exist says so', (tester) async {
    final b = _Backend()..missing = true;
    await _pump(tester, backend: b);
    expect(find.text('We could not find that match.'), findsOneWidget);
    expect(find.text('TRY AGAIN'), findsNothing);
  });

  testWidgets('a link without an id says so', (tester) async {
    await _pump(tester, route: '/match');
    expect(find.text('We could not find that match.'), findsOneWidget);
  });

  testWidgets('tapping a result row opens that match', (tester) async {
    final data = ApiMatchSource.parse(const [], [
      {..._fixture(), 'sport': {'id': 7, 'name': 'Rugby'}},
    ]);
    final opened = <String?>[];
    await tester.pumpWidget(MaterialApp(
      onGenerateRoute: (settings) {
        if (settings.name == '/') {
          return MaterialPageRoute<void>(settings: settings, builder: (_) => Scaffold(body: ResultRow(result: data.results.first)));
        }
        opened.add(settings.name);
        return MaterialPageRoute<void>(settings: settings, builder: (_) => const Scaffold(body: Text('opened')));
      },
    ));
    await tester.tap(find.byType(ResultRow));
    await tester.pumpAndSettle();
    expect(opened, ['/match?id=99']);
  });
}
