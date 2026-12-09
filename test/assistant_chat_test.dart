import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/assistant_api.dart';
import 'package:website/api/session.dart';
import 'package:website/data/match_store.dart';
import 'package:website/widgets/site/ai_assistant.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

class _Backend {
  _Backend({this.role = 'learner', this.down = false});

  final String role;
  final bool down;
  final chats = <http.Request>[];

  http.Response handle(http.Request r) {
    final path = r.url.path;
    if (path == '/api/auth/login') {
      return _json(200, {'accessToken': 'A', 'refreshToken': 'R', 'user': {'id': 7, 'role': role, 'firstName': 'Lee'}});
    }
    if (path == '/api/assistant/chat') {
      chats.add(r);
      if (down) return _json(500, {'error': {'code': 'INTERNAL', 'message': 'Something went wrong'}});
      final signedIn = r.headers.containsKey('Authorization');
      return _json(200, {
        'intent': 'nextMatch',
        'reply': signedIn
            ? 'Your next match\n• Sat 13 Dec, 15:00 — Northview Rugby vs Protea Glen (home)'
            : "This week's matches\n• Sat 13 Dec, 15:00 — Northview High vs Protea Glen",
        'actions': signedIn
            ? [
                {'label': 'Open match', 'type': 'match', 'fixtureId': 99},
                {'label': 'Something new', 'type': 'not_on_the_website'},
              ]
            : [
                {'label': 'Log in', 'type': 'login'}
              ],
        'suggestions': ['Latest results', 'Where are we on the log?'],
      });
    }
    return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
  }
}

Future<_Backend> _pump(WidgetTester tester, {_Backend? backend, bool signIn = false}) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final b = backend ?? _Backend();
  final client = ApiClient(baseUrl: 'http://api.test', httpClient: MockClient((r) async => b.handle(r)));
  final session = Session(client);
  if (signIn) await session.login('lee@x.co.za', 'Passw0rdOK');
  await tester.pumpWidget(SessionScope(
    session: session,
    child: MatchScope(
      store: MatchStore.api(client),
      child: MaterialApp(
        onGenerateRoute: (s) => MaterialPageRoute<void>(
          settings: s,
          builder: (_) => s.name == '/'
              ? const Scaffold(body: Align(alignment: Alignment.bottomRight, child: AiAssistantLauncher()))
              : Scaffold(body: Text('opened ${s.name}')),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Ask Sportstures'));
  await tester.pumpAndSettle();
  return b;
}

void main() {
  test("the assistant's buttons open the matching pages of the site", () {
    expect(assistantRoute({'type': 'match', 'fixtureId': 99}), '/match?id=99');
    expect(assistantRoute({'type': 'competition', 'competitionId': 4}), '/competition?id=4');
    expect(assistantRoute({'type': 'lineup', 'fixtureId': 99, 'teamId': 3}), '/coach');
    expect(assistantRoute({'type': 'squad', 'teamId': 3}), '/coach/team');
    expect(assistantRoute({'type': 'find_schools'}), '/schools');
    expect(assistantRoute({'type': 'login'}), '/login');
    expect(assistantRoute({'type': 'signup'}), '/signup');
    expect(assistantRoute({'type': 'profile'}), '/account');
    expect(assistantRoute({'type': 'match'}), isNull, reason: 'a match button needs its match');
    expect(assistantRoute({'type': 'something_new'}), isNull);
  });

  testWidgets('a visitor asks a starter question and the backend answers, without a login', (tester) async {
    final b = await _pump(tester);
    expect(find.text("What's on this week?"), findsOneWidget);
    expect(find.textContaining('live scores, results and who is top of the log'), findsOneWidget);
    expect(find.text('Matches, results and the log'), findsOneWidget);

    await tester.tap(find.text("What's on this week?"));
    await tester.pumpAndSettle();
    expect(b.chats, hasLength(1));
    expect(jsonDecode(b.chats.single.body), {'message': "What's on this week?"});
    expect(b.chats.single.headers.containsKey('Authorization'), isFalse);
    expect(find.textContaining('Northview High vs Protea Glen'), findsOneWidget);
    expect(find.text('Latest results'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('opened /login'), findsOneWidget);
  });

  testWidgets('signed in, the question carries the login, and a match button opens the match', (tester) async {
    final b = await _pump(tester, signIn: true);
    expect(find.text('When do we play next?'), findsOneWidget);
    expect(find.textContaining('when your teams play next'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'when do we play');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(b.chats.single.headers['Authorization'], 'Bearer A');
    expect(find.textContaining('Northview Rugby vs Protea Glen'), findsOneWidget);
    expect(find.text('Something new'), findsNothing, reason: 'a button for a page the site lacks is left out');

    await tester.tap(find.widgetWithText(OutlinedButton, 'Open match'));
    await tester.pumpAndSettle();
    expect(find.text('opened /match?id=99'), findsOneWidget);
  });

  testWidgets('a coach is offered coach questions', (tester) async {
    await _pump(tester, backend: _Backend(role: 'coach'), signIn: true);
    expect(find.text('What needs my attention?'), findsOneWidget);
    expect(find.textContaining('what needs your attention'), findsOneWidget);
  });

  testWidgets('when the assistant is down, the panel still answers instead of breaking', (tester) async {
    final b = await _pump(tester, backend: _Backend(down: true));
    await tester.tap(find.text('Latest results'));
    await tester.pumpAndSettle();
    expect(b.chats, hasLength(1));
    expect(find.text('Looking it up…'), findsNothing);
    // The matches can't load in this test either, so the fallback says so plainly.
    expect(find.textContaining("couldn't load the matches"), findsOneWidget);
  });
}
