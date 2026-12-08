import '../ai/ai_service.dart';
import '../widgets/site/site_routes.dart';
import 'api_client.dart';

/// The backend's Sportstures assistant (`POST /api/assistant/chat`). It recognises a fixed set of
/// questions and answers them from the database: about the asker's own teams when signed in, and
/// about public fixtures, results and leagues when not.
class AssistantApi {
  AssistantApi(this._client);

  final ApiClient _client;

  /// Throws [ApiException] when the assistant cannot be reached.
  Future<AiAnswer> chat(String message, {required bool signedIn}) async {
    final body = await _client.post('/api/assistant/chat', body: {'message': message}, auth: signedIn) as Map;
    return AiAnswer(
      text: '${body['reply'] ?? ''}',
      suggestions: [for (final s in (body['suggestions'] as List? ?? const [])) '$s'],
      actions: [
        for (final a in (body['actions'] as List? ?? const []))
          if (a is Map)
            if (assistantRoute(Map<String, dynamic>.from(a)) case final route?) AiAction(label: '${a['label']}', route: route),
      ],
    );
  }
}

/// The website page for one of the assistant's buttons, or null when the site has no such page.
String? assistantRoute(Map<String, dynamic> action) {
  final fixtureId = action['fixtureId'];
  final competitionId = action['competitionId'];
  return switch (action['type']) {
    'match' when fixtureId is int => '${SiteRoutes.match}?id=$fixtureId',
    // The coach's dashboard lists these to-dos with working buttons.
    'lineup' || 'result' || 'report' => SiteRoutes.coach,
    'squad' => SiteRoutes.coachTeam,
    'team' => SiteRoutes.learner,
    'competition' when competitionId is int => '${SiteRoutes.competition}?id=$competitionId',
    'find_schools' => SiteRoutes.schools,
    'profile' => SiteRoutes.account,
    'login' => SiteRoutes.login,
    'signup' => SiteRoutes.signup,
    _ => null,
  };
}

/// What to offer before the first question, the same as the backend suggests.
List<String> assistantStarters({required bool signedIn, required bool coach}) {
  if (!signedIn) return const ["What's on this week?", 'Any matches live?', 'Latest results', "Who's top of the log?"];
  if (coach) return const ["What's my next match?", 'What needs my attention?', 'How did we do last time?', 'Where are we on the log?'];
  return const ['When do we play next?', "What's on this week?", 'Latest results', 'Where are we on the log?'];
}
