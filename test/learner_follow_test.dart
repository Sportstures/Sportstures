import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/session.dart';
import 'package:website/pages/learner/learner_notifications_page.dart';
import 'package:website/widgets/site/follow_button.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

class _Backend {
  _Backend({this.role = 'learner'});

  final String role;
  bool schoolFollowed = false;
  final calls = <String>[];
  final settings = <String, bool>{'matchResults': true, 'liveMatches': true, 'fixtureChanges': true, 'teamMembership': true, 'lineupSelection': true};

  http.Response handle(http.Request r) {
    calls.add('${r.method} ${r.url.path}');
    final path = r.url.path;
    if (path == '/api/auth/login') {
      return _json(200, {'accessToken': 'A', 'refreshToken': 'R', 'user': {'id': 7, 'role': role, 'firstName': 'Lee'}});
    }
    if (path == '/api/me/favorites') {
      return _json(200, {
        'sports': [],
        'teams': [],
        'schools': schoolFollowed
            ? [
                {'id': 5, 'name': 'Protea Glen Secondary'}
              ]
            : [],
        'competitions': [],
      });
    }
    if (path == '/api/me/favorites/schools/5') {
      schoolFollowed = r.method == 'PUT';
      return _json(200, {});
    }
    if (path == '/api/competitions/11/follow') return _json(200, {'competitionId': 11, 'following': r.method == 'PUT'});
    if (path == '/api/me/notifications/settings') {
      if (r.method == 'PUT') settings.addAll({for (final e in (jsonDecode(r.body) as Map).entries) '${e.key}': e.value == true});
      return _json(200, {'settings': settings});
    }
    if (path == '/api/me/notifications') {
      return _json(200, {
        'notifications': [
          {
            'id': 1,
            'type': 'match_result',
            'title': 'Full time: Northview High 5 - 29 Protea Glen',
            'body': null,
            'data': {'fixtureId': 99},
            'read': false,
            'createdAt': DateTime.utc(2026, 12, 6, 15).toIso8601String(),
          },
        ],
        'unreadCount': 1,
        'hasMore': false,
      });
    }
    if (path.startsWith('/api/me/notifications/')) return _json(200, {});
    return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
  }
}

Future<_Backend> _pump(WidgetTester tester, Widget page, {String role = 'learner', bool signIn = true}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final b = _Backend(role: role);
  final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
  if (signIn) await session.login('lee@x.co.za', 'Passw0rdOK');
  await tester.pumpWidget(SessionScope(
    session: session,
    child: MaterialApp(
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => settings.name == '/' ? Scaffold(body: SingleChildScrollView(child: page)) : Scaffold(body: Text('opened ${settings.name}')),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return b;
}

void main() {
  testWidgets('a player follows and unfollows a school', (tester) async {
    final b = await _pump(tester, const FollowButton(kind: FollowKind.school, id: 5));
    expect(find.text('FOLLOW THIS SCHOOL'), findsOneWidget);

    await tester.tap(find.text('FOLLOW THIS SCHOOL'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('PUT /api/me/favorites/schools/5'));
    expect(find.text('FOLLOWING ✓'), findsOneWidget);

    await tester.tap(find.text('FOLLOWING ✓'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('DELETE /api/me/favorites/schools/5'));
    expect(find.text('FOLLOW THIS SCHOOL'), findsOneWidget);
  });

  testWidgets('a school the player already follows shows as followed', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final b = _Backend()..schoolFollowed = true;
    final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
    await session.login('lee@x.co.za', 'Passw0rdOK');
    await tester.pumpWidget(SessionScope(session: session, child: const MaterialApp(home: Scaffold(body: FollowButton(kind: FollowKind.school, id: 5)))));
    await tester.pumpAndSettle();
    expect(find.text('FOLLOWING ✓'), findsOneWidget);
  });

  testWidgets('a player follows a competition', (tester) async {
    final b = await _pump(tester, const FollowButton(kind: FollowKind.competition, id: 11));
    await tester.tap(find.text('FOLLOW THIS COMPETITION'));
    await tester.pumpAndSettle();
    expect(b.calls, contains('PUT /api/competitions/11/follow'));
    expect(find.text('FOLLOWING ✓'), findsOneWidget);
  });

  testWidgets('a visitor is invited to log in, and a coach sees nothing', (tester) async {
    final visitor = await _pump(tester, const FollowButton(kind: FollowKind.school, id: 5), signIn: false);
    expect(find.text('LOG IN TO FOLLOW'), findsOneWidget);
    expect(visitor.calls.where((c) => c.contains('/api/me/')), isEmpty);

    await tester.tap(find.text('LOG IN TO FOLLOW'));
    await tester.pumpAndSettle();
    expect(find.text('opened /login'), findsOneWidget);

    final coach = await _pump(tester, const FollowButton(kind: FollowKind.school, id: 5), role: 'coach');
    expect(find.textContaining('FOLLOW'), findsNothing);
    expect(coach.calls.where((c) => c.contains('/api/me/')), isEmpty);
  });

  testWidgets("a player's inbox opens the match, and shows the player's settings", (tester) async {
    final b = await _pump(tester, const SizedBox());
    await tester.pumpWidget(const SizedBox());
    final session = Session(ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r))));
    await session.login('lee@x.co.za', 'Passw0rdOK');
    await tester.pumpWidget(SessionScope(
      session: session,
      child: MaterialApp(
        onGenerateRoute: (s) => MaterialPageRoute<void>(
          settings: s,
          builder: (_) => s.name == '/' ? const LearnerNotificationsPage() : Scaffold(body: Text('opened ${s.name}')),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Full time: Northview High 5 - 29 Protea Glen'), findsOneWidget);
    expect(find.text('Match results'), findsOneWidget);
    expect(find.text('Live matches'), findsOneWidget);
    expect(find.text('Scores to confirm'), findsNothing);

    await tester.tap(find.text('Live matches'));
    await tester.pumpAndSettle();
    expect(b.settings['liveMatches'], isFalse);

    await tester.tap(find.text('Full time: Northview High 5 - 29 Protea Glen'));
    await tester.pumpAndSettle();
    expect(find.text('opened /match?id=99'), findsOneWidget);

    // Leave the page so its refresh timer stops.
    await tester.pumpWidget(const SizedBox());
  });
}
