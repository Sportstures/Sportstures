import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/session.dart';
import 'package:website/widgets/site/site_footer.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Future<List<http.Request>> _pump(WidgetTester tester, http.Response Function(http.Request) answer, {bool withSession = true}) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seen = <http.Request>[];
  final session = Session(ApiClient(
    baseUrl: 'http://api.test',
    httpClient: MockClient((r) async {
      seen.add(r);
      return answer(r);
    }),
  ));
  const footer = MaterialApp(home: Scaffold(body: SingleChildScrollView(child: SiteFooter())));
  await tester.pumpWidget(withSession ? SessionScope(session: session, child: footer) : footer);
  await tester.pumpAndSettle();
  return seen;
}

Future<void> _subscribe(WidgetTester tester, String email) async {
  await tester.enterText(find.byType(TextField), email);
  final button = find.text('Subscribe');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a valid address is sent to the backend without signing in, and the box clears', (tester) async {
    final seen = await _pump(tester, (r) => _json(201, {'subscribed': true, 'message': 'Thanks for subscribing!'}));
    await _subscribe(tester, ' fan@example.com ');
    final request = seen.single;
    expect(request.url.path, '/api/newsletter');
    expect(request.headers.containsKey('Authorization'), isFalse);
    expect(jsonDecode(request.body), {'email': 'fan@example.com', 'source': 'website'});
    expect(find.text('Thanks for subscribing!'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('a mistyped address is refused before anything is sent', (tester) async {
    final seen = await _pump(tester, (r) => _json(201, {}));
    await _subscribe(tester, 'not-an-email');
    expect(seen, isEmpty);
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('when the backend refuses, the person sees why and keeps what they typed', (tester) async {
    await _pump(tester, (r) => _json(429, {'error': {'code': 'TOO_MANY_REQUESTS', 'message': 'Too many sign-ups from here. Please try again later'}}));
    await _subscribe(tester, 'fan@example.com');
    expect(find.text('Too many sign-ups from here. Please try again later'), findsOneWidget);
    expect(find.text('Thanks for subscribing!'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'fan@example.com');
  });

  testWidgets('without a session it says so instead of claiming success', (tester) async {
    await _pump(tester, (r) => _json(201, {}), withSession: false);
    await _subscribe(tester, 'fan@example.com');
    expect(find.text('Thanks for subscribing!'), findsNothing);
    expect(find.textContaining("isn't available"), findsOneWidget);
  });
}
