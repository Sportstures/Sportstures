import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:website/api/api_client.dart';
import 'package:website/api/session.dart';
import 'package:website/pages/account/account_page.dart';

http.Response _json(int status, Object? body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _user({bool coach = false}) => {
      'id': 9,
      'role': coach ? 'coach' : 'learner',
      'firstName': 'Lerato',
      'lastName': 'Dlamini',
      'email': 'lerato@school.co.za',
      'phone': null,
      'dateOfBirth': '2009-03-02',
      'gender': 'female',
      'profile': coach
          ? {'team': null}
          : {
              'school': {'id': 3, 'name': 'Protea Glen'},
              'grade': 10,
              'className': '10B',
              'sport': {'id': 4, 'name': 'Football'},
              'teamName': null,
              'jerseyNumber': 7,
              'level': null,
            },
    };

Future<List<http.Request>> _pump(WidgetTester tester, {bool coach = false}) async {
  tester.view.physicalSize = const Size(1400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seen = <http.Request>[];
  final session = Session(ApiClient(
    baseUrl: 'http://api.test',
    httpClient: MockClient((r) async {
      seen.add(r);
      final path = r.url.path;
      if (path == '/api/auth/login') return _json(200, {'accessToken': 'A', 'refreshToken': 'R', 'user': _user(coach: coach)});
      if (path == '/api/auth/me' || path == '/api/me/profile') return _json(200, {'user': _user(coach: coach)});
      return _json(404, {'error': {'code': 'NOT_FOUND', 'message': 'no'}});
    }),
  ));
  await session.login('lerato@school.co.za', 'Passw0rdOK');
  await tester.pumpWidget(SessionScope(session: session, child: const MaterialApp(home: AccountPage())));
  await tester.pumpAndSettle();
  return seen;
}

void main() {
  testWidgets('a learner sees their school and sport and saves only what changed', (tester) async {
    final seen = await _pump(tester);
    expect(find.text('SCHOOL AND SPORT'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Protea Glen'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '10B'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, '10B'), '10C');
    await tester.enterText(find.widgetWithText(TextFormField, '7'), '11');
    final save = find.text('SAVE SCHOOL AND SPORT');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final body = jsonDecode(seen.singleWhere((r) => r.method == 'PATCH').body) as Map<String, dynamic>;
    expect(body, {
      'school': {'className': '10C'},
      'sport': {'jerseyNumber': 11},
    });
    expect(find.text('Your school and sport are saved.'), findsOneWidget);
  });

  testWidgets('clearing the sport sends sport: null', (tester) async {
    final seen = await _pump(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Football'), '');
    final save = find.text('SAVE SCHOOL AND SPORT');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(jsonDecode(seen.singleWhere((r) => r.method == 'PATCH').body), {'sport': null});
  });

  testWidgets('coaches do not get the school and sport card', (tester) async {
    await _pump(tester, coach: true);
    expect(find.text('SCHOOL AND SPORT'), findsNothing);
    expect(find.text('YOUR DETAILS'), findsOneWidget);
  });
}
