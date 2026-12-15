import 'api_client.dart';
import 'api_exception.dart';

/// One side of a match: the team, and the school it plays for.
class MatchSide {
  const MatchSide({required this.teamName, required this.schoolName, this.teamId, this.schoolId, this.town});

  final int? teamId;
  final String teamName;
  final String schoolName;
  final int? schoolId;
  final String? town;

  factory MatchSide.fromJson(Object? json) {
    final team = json is Map ? json : const {};
    final school = team['school'] is Map ? team['school'] as Map : const {};
    return MatchSide(
      teamName: '${team['name'] ?? ''}',
      schoolName: '${school['name'] ?? team['name'] ?? ''}',
      teamId: team['id'] as int?,
      schoolId: school['id'] as int?,
      town: school['town'] as String?,
    );
  }
}

/// A goal (or try, or point) that counts in the match.
class MatchGoal {
  const MatchGoal({required this.isHome, required this.points, this.minute, this.playerName, this.teamName = ''});

  final bool isHome;
  final int points;
  final int? minute;
  final String? playerName;
  final String teamName;
}

/// One match, as anyone may see it.
class MatchDetails {
  const MatchDetails({
    required this.id,
    required this.startsAt,
    required this.status,
    required this.matchType,
    required this.home,
    required this.away,
    required this.goals,
    this.venue,
    this.competitionId,
    this.competitionName,
    this.sport,
    this.homeScore,
    this.awayScore,
    this.pendingHome = 0,
    this.pendingAway = 0,
    this.reportFiled = false,
  });

  final int id;
  final DateTime startsAt;

  /// `scheduled`, `live`, `finished`, `postponed` or `cancelled`.
  final String status;
  final String matchType;
  final MatchSide home;
  final MatchSide away;

  /// The goals that count, in match order.
  final List<MatchGoal> goals;
  final String? venue;
  final int? competitionId;
  final String? competitionName;
  final String? sport;

  /// Null until the match has a score.
  final int? homeScore;
  final int? awayScore;

  /// Goals a coach added that the other coach has not confirmed yet, so they are not in the score.
  final int pendingHome;
  final int pendingAway;
  final bool reportFiled;

  bool get isLive => status == 'live';
  bool get hasScore => homeScore != null && awayScore != null;

  factory MatchDetails.fromJson(Map<String, dynamic> body) {
    final f = Map<String, dynamic>.from(body['fixture'] as Map);
    final score = f['score'] is Map ? f['score'] as Map : null;
    final pending = f['pendingGoals'] is Map ? f['pendingGoals'] as Map : const {};
    final competition = f['competition'] is Map ? f['competition'] as Map : null;
    final sport = f['sport'] is Map ? f['sport'] as Map : null;
    return MatchDetails(
      id: f['id'] as int,
      startsAt: DateTime.parse('${f['matchDate']}').toLocal(),
      status: '${f['status']}',
      matchType: '${f['matchType'] ?? ''}',
      home: MatchSide.fromJson(f['homeTeam']),
      away: MatchSide.fromJson(f['awayTeam']),
      goals: [
        for (final g in (body['goals'] as List? ?? const []))
          if (g is Map && g['status'] == 'confirmed')
            MatchGoal(
              isHome: g['side'] == 'home',
              points: g['points'] as int? ?? 1,
              minute: g['minute'] as int?,
              playerName: g['player'] is Map ? (g['player'] as Map)['name'] as String? : null,
              teamName: g['team'] is Map ? '${(g['team'] as Map)['name']}' : '',
            ),
      ],
      venue: f['venue'] as String?,
      competitionId: competition?['id'] as int?,
      competitionName: competition?['name'] as String?,
      sport: sport?['name'] as String?,
      homeScore: score?['home'] as int?,
      awayScore: score?['away'] as int?,
      pendingHome: pending['home'] as int? ?? 0,
      pendingAway: pending['away'] as int? ?? 0,
      reportFiled: f['reportFiled'] == true,
    );
  }
}

class LineupPlayer {
  const LineupPlayer({required this.name, this.jerseyNumber, this.position});

  final String name;
  final int? jerseyNumber;
  final String? position;
}

/// A team's lineup for the match.
class MatchLineup {
  const MatchLineup({required this.starters, required this.bench, this.formation});

  final List<LineupPlayer> starters;
  final List<LineupPlayer> bench;
  final String? formation;

  factory MatchLineup.fromJson(Map<String, dynamic> json) {
    List<LineupPlayer> players(Object? list) => [
          for (final p in (list as List? ?? const []))
            if (p is Map)
              LineupPlayer(name: '${p['name'] ?? 'Player'}', jerseyNumber: p['jerseyNumber'] as int?, position: p['position'] as String?),
        ];
    return MatchLineup(formation: json['formation'] as String?, starters: players(json['starters']), bench: players(json['bench']));
  }
}

/// Both teams' lineups. Either is null until the team has sent it in.
class MatchLineups {
  const MatchLineups({this.home, this.away});

  final MatchLineup? home;
  final MatchLineup? away;

  bool get any => home != null || away != null;
}

/// Reads one match. The match and its goals are public; the lineups need a signed-in person.
class MatchPageApi {
  MatchPageApi(this._client);

  final ApiClient _client;

  Future<MatchDetails> match(int id) async =>
      MatchDetails.fromJson(Map<String, dynamic>.from(await _client.get('/api/fixtures/$id/goals', auth: false) as Map));

  /// Lineups, or none when they cannot be read.
  Future<MatchLineups> lineups(int id) async {
    try {
      final body = Map<String, dynamic>.from(await _client.get('/api/fixtures/$id/lineups') as Map);
      MatchLineup? side(String key) {
        final s = body[key];
        final lineup = s is Map ? s['lineup'] : null;
        return lineup is Map ? MatchLineup.fromJson(Map<String, dynamic>.from(lineup)) : null;
      }

      return MatchLineups(home: side('home'), away: side('away'));
    } on ApiException {
      return const MatchLineups();
    }
  }
}
