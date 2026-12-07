import 'package:flutter/material.dart';

import '../../api/api_exception.dart';
import '../../api/learner_api.dart';
import '../../api/session.dart';
import '../../theme/app_colors.dart';
import '../../widgets/site/page_hero.dart';
import '../../widgets/site/site_routes.dart';
import '../../widgets/site/site_scaffold.dart';
import '../../widgets/site/ui_kit.dart';
import 'learner_guard.dart';

/// "My Sportstures": a learner's teams, their school's teams to join, and what they follow.
class LearnerHomePage extends StatelessWidget {
  const LearnerHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return LearnerGuard(
      currentRoute: SiteRoutes.learner,
      title: 'My Sportstures',
      subtitle: 'Your teams, your school and what you follow.',
      builder: (context, learner) => _LearnerHome(learner: learner),
    );
  }
}

class _Data {
  const _Data({required this.teams, required this.school, required this.favourites, required this.sports});

  final List<MyTeam> teams;
  final SchoolSports school;
  final Favourites favourites;
  final List<FollowedItem> sports;
}

class _LearnerHome extends StatefulWidget {
  const _LearnerHome({required this.learner});

  final AppUser learner;

  @override
  State<_LearnerHome> createState() => _LearnerHomeState();
}

class _LearnerHomeState extends State<_LearnerHome> {
  late final LearnerApi _api = LearnerApi(SessionScope.read(context).api);
  late Future<_Data> _future = _load();
  String? _error;
  String? _notice;

  Future<_Data> _load() async {
    final results = await Future.wait([_api.myTeams(), _api.schoolSports(), _api.favourites(), _api.allSports()]);
    return _Data(
      teams: results[0] as List<MyTeam>,
      school: results[1] as SchoolSports,
      favourites: results[2] as Favourites,
      sports: results[3] as List<FollowedItem>,
    );
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  /// Does one thing, then refreshes the page. A failure is shown at the top.
  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() {
      _error = null;
      _notice = null;
    });
    try {
      await action();
      if (mounted) setState(() => _notice = done);
    } catch (e) {
      if (mounted) setState(() => _error = learnerError(e));
    }
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.learner.firstName;
    return SiteScaffold(
      currentRoute: SiteRoutes.learner,
      children: [
        PageHero(
          title: 'My Sportstures',
          breadcrumb: 'My Sportstures',
          subtitle: first == null || first.isEmpty ? 'Your teams, your school and what you follow.' : 'Welcome, $first.',
        ),
        ContentWidth(
          child: Padding(
            padding: const EdgeInsets.only(top: 28, bottom: 56),
            child: FutureBuilder<_Data>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()));
                }
                if (snapshot.hasError) {
                  return SectionCard(
                    title: 'My Sportstures',
                    child: Column(
                      children: [
                        EmptyState(snapshot.error is ApiException ? (snapshot.error! as ApiException).message : 'Could not load your page.'),
                        const SizedBox(height: 8),
                        SiteButton(label: 'TRY AGAIN', small: true, onPressed: _reload),
                        const SizedBox(height: 12),
                      ],
                    ),
                  );
                }
                return _content(snapshot.data!);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _content(_Data d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, style: TextStyle(fontSize: 13, color: Colors.red.shade700, fontWeight: FontWeight.w700)),
          ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_notice!, style: const TextStyle(fontSize: 13, color: AppColors.green, fontWeight: FontWeight.w700)),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: SiteButton(
            label: 'NOTIFICATIONS',
            small: true,
            variant: SiteButtonVariant.outline,
            onPressed: () => openSiteRoute(context, SiteRoutes.learnerNotifications),
          ),
        ),
        const SizedBox(height: 12),
        _myTeams(d.teams),
        const SizedBox(height: 20),
        _schoolTeams(d.school),
        const SizedBox(height: 20),
        _following(d.favourites, d.school),
        const SizedBox(height: 20),
        _sports(d.sports, d.favourites.sports),
      ],
    );
  }

  Widget _myTeams(List<MyTeam> teams) {
    return SectionCard(
      title: 'My teams',
      child: teams.isEmpty
          ? const EmptyState('You are not on a team yet. Ask to join one from your school below.')
          : DividedColumn(
              children: [
                for (final m in teams)
                  _TeamRow(
                    key: ValueKey('my-team-${m.team.id}'),
                    team: m.team,
                    pill: m.isPending ? const StatusPill('WAITING FOR THE COACH', color: AppColors.orange) : const StatusPill('ON THE TEAM', color: AppColors.green),
                    action: TextButton(
                      onPressed: () => _run(() => _api.leave(m.team.id), done: m.isPending ? 'Request cancelled.' : 'You left ${m.team.name}.'),
                      child: Text(m.isPending ? 'Cancel request' : 'Leave'),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _schoolTeams(SchoolSports school) {
    if (school.schoolName == null) {
      return const SectionCard(title: 'My school', child: EmptyState('Your account is not linked to a school yet.'));
    }
    return SectionCard(
      title: school.schoolName!,
      trailing: school.schoolId == null
          ? null
          : TextButton(onPressed: () => openSiteRoute(context, '${SiteRoutes.school}?id=${school.schoolId}'), child: const Text('School page')),
      child: school.groups.isEmpty
          ? const EmptyState('Your school has no teams on Sportstures yet.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final g in school.groups) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 2),
                    child: Text(
                      '${g.sport ?? 'Other'}${g.mySport ? ' · your sport' : ''}'.toUpperCase(),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4),
                    ),
                  ),
                  DividedColumn(
                    children: [
                      for (final t in g.teams)
                        _TeamRow(
                          key: ValueKey('school-team-${t.id}'),
                          team: t,
                          showSchool: false,
                          pill: t.isMember
                              ? const StatusPill('ON THE TEAM', color: AppColors.green)
                              : t.isPending
                                  ? const StatusPill('WAITING FOR THE COACH', color: AppColors.orange)
                                  : null,
                          action: t.membership == null
                              ? SiteButton(
                                  label: 'ASK TO JOIN',
                                  small: true,
                                  onPressed: () => _run(() => _api.requestToJoin(t.id), done: 'Request sent. Your coach will answer it.'),
                                )
                              : null,
                          favourite: t.favorite,
                          onFavourite: () => _run(() => _api.setFavouriteTeam(t.id, !t.favorite)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
    );
  }

  Widget _sports(List<FollowedItem> all, List<FollowedItem> mine) {
    final chosen = mine.map((s) => s.id).toSet();
    return SectionCard(
      title: 'Favourite sports',
      child: all.isEmpty
          ? const EmptyState('Sports could not be loaded.')
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in all)
                    FilterChip(
                      key: ValueKey('sport-${s.id}'),
                      label: Text(s.name),
                      selected: chosen.contains(s.id),
                      onSelected: (on) => _run(() => _api.setFavouriteSport(s.id, on)),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _following(Favourites f, SchoolSports school) {
    final favouriteTeams = f.teams.where((t) => !school.groups.any((g) => g.teams.any((s) => s.id == t.id))).toList();
    final empty = favouriteTeams.isEmpty && f.schools.isEmpty && f.competitions.isEmpty;
    return SectionCard(
      title: 'Following',
      child: empty
          ? const EmptyState('You are not following anything yet. Follow schools and competitions to hear about their matches.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (f.schools.isNotEmpty) ...[
                  const _Eyebrow('Schools'),
                  DividedColumn(
                    children: [
                      for (final s in f.schools)
                        _FollowRow(
                          key: ValueKey('school-${s.id}'),
                          item: s,
                          onOpen: () => openSiteRoute(context, '${SiteRoutes.school}?id=${s.id}'),
                          onUnfollow: () => _run(() => _api.setFollowSchool(s.id, false)),
                        ),
                    ],
                  ),
                ],
                if (f.competitions.isNotEmpty) ...[
                  const _Eyebrow('Competitions'),
                  DividedColumn(
                    children: [
                      for (final c in f.competitions)
                        _FollowRow(
                          key: ValueKey('competition-${c.id}'),
                          item: c,
                          onOpen: () => openSiteRoute(context, '${SiteRoutes.competition}?id=${c.id}'),
                          onUnfollow: () => _run(() => _api.setFollowCompetition(c.id, false)),
                        ),
                    ],
                  ),
                ],
                if (favouriteTeams.isNotEmpty) ...[
                  const _Eyebrow('Teams from other schools'),
                  DividedColumn(
                    children: [
                      for (final t in favouriteTeams)
                        _TeamRow(
                          key: ValueKey('favourite-team-${t.id}'),
                          team: t,
                          favourite: true,
                          onFavourite: () => _run(() => _api.setFavouriteTeam(t.id, false)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4)),
      );
}

class _TeamRow extends StatelessWidget {
  const _TeamRow({super.key, required this.team, this.pill, this.action, this.favourite, this.onFavourite, this.showSchool = true});

  final LearnerTeam team;
  final Widget? pill;
  final Widget? action;
  final bool showSchool;

  /// Null hides the star.
  final bool? favourite;
  final VoidCallback? onFavourite;

  @override
  Widget build(BuildContext context) {
    final details = [if (showSchool) team.schoolName, team.sport, team.level].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 6,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 160, maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(team.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                if (details.isNotEmpty) Text(details, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          ?pill,
          ?action,
          if (favourite != null)
            IconButton(
              tooltip: favourite! ? 'Stop following this team' : 'Follow this team',
              icon: Icon(favourite! ? Icons.star : Icons.star_border, color: favourite! ? AppColors.orange : AppColors.muted),
              onPressed: onFavourite,
            ),
        ],
      ),
    );
  }
}

class _FollowRow extends StatelessWidget {
  const _FollowRow({super.key, required this.item, required this.onOpen, required this.onUnfollow});

  final FollowedItem item;
  final VoidCallback onOpen;
  final VoidCallback onUnfollow;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.ink)),
                  if (item.detail != null && item.detail!.isNotEmpty) Text(item.detail!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
          ),
        ),
        TextButton(onPressed: onUnfollow, child: const Text('Unfollow')),
      ],
    );
  }
}
