import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/session.dart';
import 'package:website/widgets/site/for_you_section.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _team(int id, String school) => {
      'id': id,
      'name': '$school Rugby U19',
      'level': 'u19',
      'school': {'id': id * 10, 'name': school, 'province': 'Gauteng', 'town': 'Soweto'},
    };

Map<String, dynamic> _fixture(int id, String home, String away, {required DateTime at, String status = 'scheduled', int? hs, int? as}) => {
      'id': id,
      'matchDate': at.toUtc().toIso8601String(),
      'status': status,
      'venue': 'Main Field',
      'matchType': 'league',
      'competition': {'id': 11, 'name': 'Gauteng Rugby U19 League'},
      'sport': {'id': 7, 'name': 'Rugby'},
      'homeTeam': _team(id * 2, home),
      'awayTeam': _team(id * 2 + 1, away),
      'score': hs == null ? null : {'home': hs, 'away': as},
    };

class _Backend {
  _Backend({this.role = 'learner', this.picked = true, this.fail = false});

  final String role;
  final bool picked;
  final bool fail;
  final fixtureQueries = <Map<String, String>>[];
  final auth = <String?>[];

  http.Response handle(http.Request r) {
    final path = r.url.path;
    if (path == '/api/auth/login') {
      return _json(200, {'accessToken': 'A', 'refreshToken': 'R', 'user': {'id': 7, 'role': role, 'firstName': 'Lee'}});
    }
    if (path == '/api/fixtures') {
      fixtureQueries.add(r.url.queryParameters);
      auth.add(r.headers['Authorization']);
      if (fail) return _json(500, {'error': {'code': 'INTERNAL', 'message': 'Something went wrong'}});
      final now = DateTime.now();
      final upcoming = r.url.queryParameters['when'] == 'upcoming';
      return _json(200, {
        'fixtures': upcoming
            ? [_fixture(1, 'Northview High', 'Protea Glen Secondary', at: now.add(const Duration(days: 2)))]
            : [_fixture(2, 'Riverside College', 'Northview High', at: now.subtract(const Duration(days: 3)), status: 'finished', hs: 12, as: 20)],
      });
    }
    if (path == '/api/me/favorites') {
      return _json(200, {
        'sports': picked
            ? [
                {'id': 7, 'name': 'Rugby'}
              ]
            : [],
        'teams': [],
        'schools': [],
        'competitions': [],
      });
    }
    return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
  }
}

Future<_Backend> _pump(WidgetTester tester, {_Backend? backend, bool signIn = true}) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final b = backend ?? _Backend();
  final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
  if (signIn) await session.login('lee@x.co.za', 'Passw0rdOK');
  await tester.pumpWidget(SessionScope(
    session: session,
    child: MaterialApp(
      onGenerateRoute: (s) => MaterialPageRoute<void>(
        settings: s,
        builder: (_) => s.name == '/' ? const Scaffold(body: SingleChildScrollView(child: ForYouSection())) : Scaffold(body: Text('opened ${s.name}')),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return b;
}

void main() {
  testWidgets("a player sees their next matches and latest results, from the backend's feed", (tester) async {
    final b = await _pump(tester);
    expect(find.text('FOR YOU'), findsOneWidget);
    expect(find.text('COMING UP'), findsOneWidget);
    expect(find.text('LATEST RESULTS'), findsOneWidget);
    expect(find.textContaining('Protea Glen Secondary'), findsWidgets);
    expect(find.textContaining('Riverside College'), findsWidgets);
    expect(find.textContaining('Showing every match'), findsNothing);

    expect(b.fixtureQueries, hasLength(2));
    for (final q in b.fixtureQueries) {
      expect(q['favorites'], 'true');
    }
    expect(b.fixtureQueries.map((q) => '${q['when']} ${q['order']} ${q['limit']}'), containsAll(['upcoming asc 5', 'past desc 3']));
    expect(b.auth, everyElement('Bearer A'));
  });

  testWidgets('with nothing picked, it says it is showing every match and points to My Sportstures', (tester) async {
    await _pump(tester, backend: _Backend(picked: false));
    expect(find.textContaining('Showing every match'), findsOneWidget);
    await tester.tap(find.text('Pick your sports and follow schools'));
    await tester.pumpAndSettle();
    expect(find.text('opened /me'), findsOneWidget);
  });

  testWidgets('tapping a match in the feed opens it', (tester) async {
    await _pump(tester);
    await tester.tap(find.textContaining('Riverside College').first);
    await tester.pumpAndSettle();
    expect(find.text('opened /match?id=2'), findsOneWidget);
  });

  testWidgets('a failure says so and can be retried', (tester) async {
    await _pump(tester, backend: _Backend(fail: true));
    expect(find.text("Your matches couldn't be loaded."), findsOneWidget);
    expect(find.text('TRY AGAIN'), findsOneWidget);
  });

  testWidgets('visitors and coaches see nothing, and nothing is loaded for them', (tester) async {
    final visitor = await _pump(tester, signIn: false);
    expect(find.text('FOR YOU'), findsNothing);
    expect(visitor.fixtureQueries, isEmpty);

    final coach = await _pump(tester, backend: _Backend(role: 'coach'));
    expect(find.text('FOR YOU'), findsNothing);
    expect(coach.fixtureQueries, isEmpty);
  });
}
