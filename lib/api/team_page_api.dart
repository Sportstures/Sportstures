import '../data/api_matches.dart';
import '../data/sports_data.dart';
import 'api_client.dart';

/// A team's record, worked out by the server from its finished matches.
class TeamRecord {
  const TeamRecord({
    this.played = 0,
    this.won = 0,
    this.drawn = 0,
    this.lost = 0,
    this.pointsFor = 0,
    this.pointsAgainst = 0,
    this.winRate,
    this.averageScored,
    this.averageConceded,
    this.form = const [],
  });

  final int played;
  final int won;
  final int drawn;
  final int lost;
  final int pointsFor;
  final int pointsAgainst;

  /// A percentage; null before the first finished match.
  final double? winRate;
  final double? averageScored;
  final double? averageConceded;

  /// The last five results, oldest first: `W`, `D` or `L`.
  final List<String> form;

  factory TeamRecord.fromJson(Map<String, dynamic> json) {
    int n(String key) => (json[key] as num?)?.toInt() ?? 0;
    double? d(String key) => (json[key] as num?)?.toDouble();
    return TeamRecord(
      played: n('played'),
      won: n('won'),
      drawn: n('drawn'),
      lost: n('lost'),
      pointsFor: n('pointsFor'),
      pointsAgainst: n('pointsAgainst'),
      winRate: d('winRate'),
      averageScored: d('averageScored'),
      averageConceded: d('averageConceded'),
      form: [for (final f in (json['form'] as List? ?? const [])) '$f'],
    );
  }
}

/// A team's public page: who they are, how they have done and their matches.
class TeamProfile {
  const TeamProfile({
    required this.id,
    required this.name,
    required this.record,
    required this.data,
    this.schoolId,
    this.schoolName,
    this.town,
    this.sport,
    this.level,
    this.gender,
    this.coach,
    this.playerCount,
    this.description,
    this.foundedYear,
  });

  final int id;
  final String name;
  final int? schoolId;
  final String? schoolName;
  final String? town;
  final String? sport;

  /// Shown as "U/16", "1st Team".
  final String? level;
  final String? gender;
  final String? coach;
  final int? playerCount;
  final String? description;
  final int? foundedYear;
  final TeamRecord record;

  /// Its upcoming matches and latest results.
  final SportsData data;
}

class TeamPageApi {
  TeamPageApi(this.api);

  final ApiClient api;

  Future<TeamProfile> team(int id) async {
    final results = await Future.wait<Object?>([
      api.get('/api/teams/$id/record'),
      _fixtures(id, 'upcoming', 'asc'),
      _fixtures(id, 'past', 'desc'),
    ]);
    final body = Map<String, dynamic>.from(results[0] as Map);
    final t = Map<String, dynamic>.from(body['team'] as Map);
    final school = t['school'] is Map ? t['school'] as Map : const {};
    final sport = t['sport'] is Map ? t['sport'] as Map : const {};
    final coach = t['coach'] is Map ? t['coach'] as Map : const {};
    final gender = t['genderCategory'] as String?;
    return TeamProfile(
      id: id,
      name: '${t['name'] ?? ''}',
      schoolId: school['id'] as int?,
      schoolName: school['name'] as String?,
      town: school['town'] as String?,
      sport: sport['name'] as String?,
      level: t['level'] == null ? null : ApiMatchSource.ageGroupLabel('${t['level']}'),
      gender: gender == null || gender.isEmpty ? null : '${gender[0].toUpperCase()}${gender.substring(1)}',
      coach: coach['name'] as String?,
      playerCount: (t['playerCount'] as num?)?.toInt(),
      description: t['description'] as String?,
      foundedYear: (t['foundedYear'] as num?)?.toInt(),
      record: TeamRecord.fromJson(Map<String, dynamic>.from(body['record'] as Map? ?? const {})),
      data: ApiMatchSource.parse(results[1] as List<Map<String, dynamic>>, results[2] as List<Map<String, dynamic>>),
    );
  }

  Future<List<Map<String, dynamic>>> _fixtures(int id, String when, String order) async {
    final body = await api.get('/api/fixtures', query: {'teamId': id, 'when': when, 'order': order, 'limit': 10}) as Map;
    return [for (final f in (body['fixtures'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)];
  }
}
