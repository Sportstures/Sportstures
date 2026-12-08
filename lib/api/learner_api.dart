import '../data/api_matches.dart';
import 'api_client.dart';
import 'api_exception.dart';

/// A team as a learner sees it: its name, sport and school.
class LearnerTeam {
  const LearnerTeam({
    required this.id,
    required this.name,
    this.level,
    this.sport,
    this.schoolName,
    this.schoolId,
    this.membership,
    this.favorite = false,
  });

  final int id;
  final String name;
  final String? level;
  final String? sport;
  final String? schoolName;
  final int? schoolId;

  /// `active` (on the team), `pending` (asked to join) or null.
  final String? membership;
  final bool favorite;

  bool get isMember => membership == 'active';
  bool get isPending => membership == 'pending';

  factory LearnerTeam.fromJson(Map<String, dynamic> json) {
    final sport = json['sport'] is Map ? json['sport'] as Map : null;
    final school = json['school'] is Map ? json['school'] as Map : null;
    return LearnerTeam(
      id: json['id'] as int,
      name: '${json['name']}',
      level: json['ageGroup'] as String? ?? ApiMatchSource.ageGroupLabel(json['level'] as String?),
      sport: sport?['name'] as String?,
      schoolName: school?['name'] as String?,
      schoolId: school?['id'] as int?,
      membership: json['membership'] as String?,
      favorite: json['favorite'] == true,
    );
  }

  LearnerTeam copyWith({String? membership, bool clearMembership = false, bool? favorite}) => LearnerTeam(
        id: id,
        name: name,
        level: level,
        sport: sport,
        schoolName: schoolName,
        schoolId: schoolId,
        membership: clearMembership ? null : (membership ?? this.membership),
        favorite: favorite ?? this.favorite,
      );
}

/// The sports at the learner's school, each with its teams.
class SchoolSportGroup {
  const SchoolSportGroup({required this.sport, required this.mySport, required this.teams});

  final String? sport;
  final bool mySport;
  final List<LearnerTeam> teams;
}

class SchoolSports {
  const SchoolSports({this.schoolName, this.schoolId, this.groups = const [], this.addedTeams = const []});

  final String? schoolName;
  final int? schoolId;
  final List<SchoolSportGroup> groups;

  /// Teams from other schools the learner has added.
  final List<LearnerTeam> addedTeams;

  factory SchoolSports.fromJson(Map<String, dynamic> json) {
    final school = json['school'] is Map ? json['school'] as Map : null;
    return SchoolSports(
      schoolName: school?['name'] as String?,
      schoolId: school?['id'] as int?,
      groups: [
        for (final g in (json['sports'] as List? ?? const []))
          if (g is Map)
            SchoolSportGroup(
              sport: g['sport'] is Map ? (g['sport'] as Map)['name'] as String? : null,
              mySport: g['mySport'] == true,
              teams: [for (final t in (g['teams'] as List? ?? const [])) LearnerTeam.fromJson(Map<String, dynamic>.from(t as Map))],
            ),
      ],
      addedTeams: [for (final t in (json['addedTeams'] as List? ?? const [])) LearnerTeam.fromJson(Map<String, dynamic>.from(t as Map))],
    );
  }
}

/// A school or competition the learner follows.
class FollowedItem {
  const FollowedItem({required this.id, required this.name, this.detail});

  final int id;
  final String name;
  final String? detail;
}

class Favourites {
  const Favourites({this.sports = const [], this.teams = const [], this.schools = const [], this.competitions = const []});

  final List<FollowedItem> sports;
  final List<LearnerTeam> teams;
  final List<FollowedItem> schools;
  final List<FollowedItem> competitions;

  factory Favourites.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> maps(Object? list) => [for (final m in (list as List? ?? const [])) if (m is Map) Map<String, dynamic>.from(m)];
    return Favourites(
      sports: [for (final s in maps(json['sports'])) FollowedItem(id: s['id'] as int, name: '${s['name']}')],
      teams: [for (final t in maps(json['teams'])) LearnerTeam.fromJson(t)],
      schools: [
        for (final s in maps(json['schools']))
          FollowedItem(id: s['id'] as int, name: '${s['name']}', detail: [s['town'], s['province']].whereType<String>().join(', ')),
      ],
      competitions: [
        for (final c in maps(json['competitions']))
          FollowedItem(id: c['id'] as int, name: '${c['name']}', detail: c['sport'] is Map ? (c['sport'] as Map)['name'] as String? : null),
      ],
    );
  }
}

/// A team the learner is on, or has asked to join.
class MyTeam {
  const MyTeam({required this.team, required this.status, this.jerseyNumber, this.position});

  final LearnerTeam team;
  final String status;
  final int? jerseyNumber;
  final String? position;

  bool get isPending => status == 'pending';
}

/// What a learner does: the teams they are on, join requests, and what they follow.
class LearnerApi {
  LearnerApi(this._client);

  final ApiClient _client;

  Future<List<MyTeam>> myTeams() async {
    final body = await _client.get('/api/me/teams') as Map;
    return [
      for (final t in (body['teams'] as List? ?? const []))
        if (t is Map)
          MyTeam(
            status: '${t['status']}',
            jerseyNumber: t['jerseyNumber'] as int?,
            position: t['position'] as String?,
            team: LearnerTeam.fromJson({...Map<String, dynamic>.from(t['team'] as Map), 'membership': '${t['status']}'}),
          ),
    ];
  }

  Future<SchoolSports> schoolSports() async =>
      SchoolSports.fromJson(Map<String, dynamic>.from(await _client.get('/api/me/school-sports') as Map));

  Future<Favourites> favourites() async => Favourites.fromJson(Map<String, dynamic>.from(await _client.get('/api/me/favorites') as Map));

  /// Asks to join [teamId]; the coach approves. Throws [ApiException] (for example `REQUEST_PENDING`).
  Future<void> requestToJoin(int teamId) => _client.post('/api/teams/$teamId/join-requests', body: const {});

  /// Leaves the team, or cancels the request.
  Future<void> leave(int teamId) => _client.delete('/api/teams/$teamId/membership');

  Future<void> setFavouriteTeam(int teamId, bool on) =>
      on ? _client.put('/api/me/favorites/teams/$teamId') : _client.delete('/api/me/favorites/teams/$teamId');

  /// Every sport, A to Z. Empty when they cannot be loaded, so the rest of the page still works.
  Future<List<FollowedItem>> allSports() async {
    try {
      final body = await _client.get('/api/sports', auth: false) as Map;
      return [for (final s in (body['sports'] as List? ?? const [])) if (s is Map) FollowedItem(id: s['id'] as int, name: '${s['name']}')];
    } on ApiException {
      return const [];
    }
  }

  Future<void> setFavouriteSport(int sportId, bool on) =>
      on ? _client.put('/api/me/favorites/sports/$sportId') : _client.delete('/api/me/favorites/sports/$sportId');

  Future<void> setFollowSchool(int schoolId, bool on) =>
      on ? _client.put('/api/me/favorites/schools/$schoolId') : _client.delete('/api/me/favorites/schools/$schoolId');

  Future<void> setFollowCompetition(int competitionId, bool on) =>
      on ? _client.put('/api/competitions/$competitionId/follow') : _client.delete('/api/competitions/$competitionId/follow');
}

/// The message to show for a learner action that failed.
String learnerError(Object error) {
  if (error is ApiException) {
    return switch (error.code) {
      'ALREADY_MEMBER' => 'You are already on this team.',
      'REQUEST_PENDING' => 'You have already asked to join this team.',
      _ => error.message,
    };
  }
  return 'Something went wrong. Please try again.';
}
