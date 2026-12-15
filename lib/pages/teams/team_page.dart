import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/api_exception.dart';
import '../../api/session.dart';
import '../../api/team_page_api.dart';
import '../../theme/app_colors.dart';
import '../../widgets/site/match_rows.dart';
import '../../widgets/site/page_hero.dart';
import '../../widgets/site/site_routes.dart';
import '../../widgets/site/site_scaffold.dart';
import '../../widgets/site/ui_kit.dart';

/// A team's public page: record, recent form and its matches. `/team?id=<id>`.
class TeamPage extends StatelessWidget {
  const TeamPage({super.key});

  static String routeFor(int id) => '${SiteRoutes.team}?id=$id';

  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(Uri.tryParse(ModalRoute.of(context)?.settings.name ?? '')?.queryParameters['id'] ?? '');
    return _TeamView(key: ValueKey(id), api: SessionScope.read(context).api, id: id);
  }
}

class _TeamView extends StatefulWidget {
  const _TeamView({super.key, required this.api, required this.id});

  final ApiClient api;
  final int? id;

  @override
  State<_TeamView> createState() => _TeamViewState();
}

class _TeamViewState extends State<_TeamView> {
  static const _notFound = 'We could not find that team.';

  TeamProfile? _team;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final id = widget.id;
    if (id == null) {
      setState(() => _error = _notFound);
      return;
    }
    try {
      final team = await TeamPageApi(widget.api).team(id);
      if (mounted) setState(() => _team = team);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.status == 404 ? _notFound : e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _team;
    return SiteScaffold(
      currentRoute: SiteRoutes.team,
      children: [
        PageHero(
          title: t?.name ?? 'Team',
          breadcrumb: 'Team',
          subtitle: t == null ? '' : [?t.schoolName, ?t.sport].join(' · '),
        ),
        ContentWidth(
          child: Padding(
            padding: const EdgeInsets.only(top: 28, bottom: 56),
            child: t != null
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _About(team: t),
                    const SizedBox(height: 16),
                    _Record(record: t.record),
                    const SizedBox(height: 16),
                    SectionCard(
                      title: 'Coming up',
                      child: t.data.fixtures.isEmpty
                          ? const EmptyState('No matches scheduled.')
                          : DividedColumn(children: [for (final f in t.data.fixtures) FixtureRow(fixture: f)]),
                    ),
                    const SizedBox(height: 16),
                    SectionCard(
                      title: 'Latest results',
                      child: t.data.results.isEmpty
                          ? const EmptyState('No results yet.')
                          : DividedColumn(children: [for (final r in t.data.results) ResultRow(result: r)]),
                    ),
                  ])
                : _error == null
                    ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                    : SectionCard(
                        title: "Couldn't open this team",
                        child: Column(children: [
                          EmptyState(_error!),
                          if (_error != _notFound) SiteButton(label: 'TRY AGAIN', small: true, onPressed: _load),
                          const SizedBox(height: 12),
                        ]),
                      ),
          ),
        ),
      ],
    );
  }
}

const _muted = TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5);

class _About extends StatelessWidget {
  const _About({required this.team});

  final TeamProfile team;

  @override
  Widget build(BuildContext context) {
    final facts = <(String, String)>[
      if (team.level != null) ('Level', team.level!),
      if (team.gender != null) ('Category', team.gender!),
      if (team.coach != null) ('Coach', team.coach!),
      if (team.playerCount != null) ('Players', '${team.playerCount}'),
      if (team.town != null && team.town!.isNotEmpty) ('Town', team.town!),
      if (team.foundedYear != null) ('Founded', '${team.foundedYear}'),
    ];
    final schoolId = team.schoolId;
    return SectionCard(
      title: 'About',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (team.description != null && team.description!.trim().isNotEmpty) ...[
              Text(team.description!, style: _muted),
              const SizedBox(height: 12),
            ],
            Wrap(spacing: 28, runSpacing: 10, children: [
              for (final (label, value) in facts)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4)),
                  Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                ]),
            ]),
            if (schoolId != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => openSiteRoute(context, '${SiteRoutes.school}?id=$schoolId'),
                child: Text('${team.schoolName ?? 'SCHOOL'} · VIEW SCHOOL'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Record extends StatelessWidget {
  const _Record({required this.record});

  final TeamRecord record;

  String _avg(double? v) => v == null ? '–' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  @override
  Widget build(BuildContext context) {
    if (record.played == 0) {
      return const SectionCard(title: 'Record', child: EmptyState('No finished matches yet.'));
    }
    final stats = <(String, String)>[
      ('Played', '${record.played}'),
      ('Won', '${record.won}'),
      ('Drawn', '${record.drawn}'),
      ('Lost', '${record.lost}'),
      ('Win rate', record.winRate == null ? '–' : '${_avg(record.winRate)}%'),
      ('Scored', '${record.pointsFor}'),
      ('Conceded', '${record.pointsAgainst}'),
      ('Avg scored', _avg(record.averageScored)),
      ('Avg conceded', _avg(record.averageConceded)),
    ];
    return SectionCard(
      title: 'Record',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 28, runSpacing: 12, children: [
            for (final (label, value) in stats)
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
                Text(label.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4)),
              ]),
          ]),
          if (record.form.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(children: [
              const Text('FORM', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4)),
              const SizedBox(width: 10),
              for (final r in record.form)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: StatusPill(r, color: r == 'W' ? AppColors.green : (r == 'L' ? Colors.red : AppColors.muted)),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
