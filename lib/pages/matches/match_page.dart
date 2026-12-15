import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/api_exception.dart';
import '../../api/match_page_api.dart';
import '../../api/match_results_api.dart';
import '../../api/session.dart';
import '../../theme/app_colors.dart';
import '../../utils/formatters.dart';
import '../../widgets/site/page_hero.dart';
import '../../widgets/site/site_routes.dart';
import '../../widgets/site/site_scaffold.dart';
import '../../widgets/site/ui_kit.dart';
import '../competitions/competition_page.dart';
import '../teams/team_page.dart';

/// One match: the score, the goals, the lineups and the report. Public: `/match?id=<id>`.
class MatchPage extends StatelessWidget {
  const MatchPage({super.key});

  static String routeFor(int id) => '${SiteRoutes.match}?id=$id';

  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(Uri.tryParse(ModalRoute.of(context)?.settings.name ?? '')?.queryParameters['id'] ?? '');
    // Watched, because on a page refresh the saved sign-in is only restored after the first build.
    final session = SessionScope.of(context);
    return _MatchView(key: ValueKey(id), api: session.api, id: id, signedIn: session.isSignedIn);
  }
}

/// How often a live match asks for new goals.
const matchPollInterval = Duration(seconds: 15);

class _MatchView extends StatefulWidget {
  const _MatchView({super.key, required this.api, required this.id, required this.signedIn});

  final ApiClient api;
  final int? id;
  final bool signedIn;

  @override
  State<_MatchView> createState() => _MatchViewState();
}

class _MatchViewState extends State<_MatchView> {
  static const _notFound = 'We could not find that match.';

  late final _api = MatchPageApi(widget.api);
  MatchDetails? _match;
  MatchLineups _lineups = const MatchLineups();
  MatchReport? _report;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_MatchView old) {
    super.didUpdateWidget(old);
    final match = _match;
    if (widget.signedIn != old.signedIn && match != null) {
      if (widget.signedIn) {
        _loadExtras(match);
      } else {
        setState(() {
          _lineups = const MatchLineups();
          _report = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final id = widget.id;
    if (id == null) {
      setState(() => _error = _notFound);
      return;
    }
    try {
      final match = await _api.match(id);
      if (!mounted) return;
      setState(() => _match = match);
      _schedulePoll(match);
      await _loadExtras(match);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.status == 404 ? _notFound : e.message);
    }
  }

  /// A live match refreshes itself; anything else stops asking.
  void _schedulePoll(MatchDetails match) {
    _poll?.cancel();
    if (!match.isLive) return;
    _poll = Timer.periodic(matchPollInterval, (_) async {
      try {
        final fresh = await _api.match(match.id);
        if (!mounted) return;
        setState(() => _match = fresh);
        if (!fresh.isLive) {
          _poll?.cancel();
          await _loadExtras(fresh);
        }
      } on ApiException {
        // Keep what is on screen; the next tick tries again.
      }
    });
  }

  /// Lineups and the report are only for signed-in people.
  Future<void> _loadExtras(MatchDetails match) async {
    if (!widget.signedIn || match.status == 'scheduled' && !match.reportFiled) return;
    try {
      final lineups = await _api.lineups(match.id);
      final report = match.reportFiled ? await MatchResultsApi(widget.api).report(match.id) : null;
      if (mounted) {
        setState(() {
          _lineups = lineups;
          _report = report;
        });
      }
    } on ApiException {
      // The score and goals are the main thing; they stay without these.
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _match;
    return SiteScaffold(
      currentRoute: SiteRoutes.match,
      children: [
        PageHero(
          title: m == null ? 'Match' : '${m.home.schoolName} vs ${m.away.schoolName}',
          breadcrumb: 'Match',
          subtitle: m == null ? '' : [?m.competitionName, ?m.sport].join(' · '),
        ),
        ContentWidth(
          child: Padding(
            padding: const EdgeInsets.only(top: 28, bottom: 56),
            child: m != null
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _Scoreboard(match: m),
                    if (m.goals.isNotEmpty) ...[const SizedBox(height: 16), _Goals(match: m)],
                    if (_report != null) ...[const SizedBox(height: 16), _Report(report: _report!)],
                    ..._lineupSection(m),
                  ])
                : _error == null
                    ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                    : SectionCard(
                        title: "Couldn't open this match",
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

  List<Widget> _lineupSection(MatchDetails m) {
    if (m.status == 'scheduled' || m.status == 'cancelled' || m.status == 'postponed') return const [];
    if (!widget.signedIn) {
      return const [
        SizedBox(height: 16),
        SectionCard(title: 'Lineups', child: EmptyState('Sign in to see the team lineups.')),
      ];
    }
    return [const SizedBox(height: 16), _Lineups(match: m, lineups: _lineups)];
  }
}

const _muted = TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45);

class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.match});

  final MatchDetails match;

  (String, Color) get _status => switch (match.status) {
        'live' => ('Live', Colors.red),
        'finished' => ('Full time', AppColors.muted),
        'postponed' => ('Postponed', AppColors.orange),
        'cancelled' => ('Cancelled', Colors.red),
        _ => ('Upcoming', AppColors.green),
      };

  String? get _outcome {
    if (match.status != 'finished' || !match.hasScore) return null;
    final h = match.homeScore!;
    final a = match.awayScore!;
    if (h == a) return 'Draw';
    return '${h > a ? match.home.schoolName : match.away.schoolName} won';
  }

  Widget _team(BuildContext context, MatchSide side, {required bool bold}) {
    final id = side.schoolId;
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(side.schoolName,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: bold ? FontWeight.w900 : FontWeight.w700, color: AppColors.ink, height: 1.3)),
        if (side.teamName.isNotEmpty && side.teamName != side.schoolName)
          InkWell(
            onTap: side.teamId == null ? null : () => openSiteRoute(context, TeamPage.routeFor(side.teamId!)),
            child: Text(side.teamName,
                textAlign: TextAlign.center,
                style: side.teamId == null ? _muted : _muted.copyWith(color: AppColors.green, fontWeight: FontWeight.w700)),
          ),
      ],
    );
    return Expanded(
      child: id == null
          ? name
          : InkWell(onTap: () => openSiteRoute(context, '${SiteRoutes.school}?id=$id'), child: Padding(padding: const EdgeInsets.all(6), child: name)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (label, color) = _status;
    final h = match.homeScore;
    final a = match.awayScore;
    final competitionId = match.competitionId;
    final pending = match.pendingHome + match.pendingAway;
    return SectionCard(
      title: 'Match',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        child: Column(
          children: [
            StatusPill(label, color: color),
            const SizedBox(height: 8),
            Text('${formatLongDate(match.startsAt)} · ${formatTime(match.startsAt)}',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink)),
            if (match.venue != null && match.venue!.isNotEmpty) Text(match.venue!, textAlign: TextAlign.center, style: _muted),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _team(context, match.home, bold: h != null && a != null && h > a),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: match.hasScore && match.status != 'scheduled'
                      ? Text('$h - $a', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: AppColors.ink))
                      : const Text('VS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.muted)),
                ),
                _team(context, match.away, bold: h != null && a != null && a > h),
              ],
            ),
            if (_outcome != null) ...[
              const SizedBox(height: 10),
              Text(_outcome!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.green)),
            ],
            if (match.isLive && pending > 0) ...[
              const SizedBox(height: 10),
              Text(
                pending == 1 ? '1 goal is waiting for the other coach to confirm.' : '$pending goals are waiting for the other coach to confirm.',
                textAlign: TextAlign.center,
                style: _muted,
              ),
            ],
            if (match.isLive) const Padding(padding: EdgeInsets.only(top: 8), child: Text('This page updates by itself.', style: _muted)),
            if (competitionId != null && match.competitionName != null) ...[
              const SizedBox(height: 14),
              TextButton(
                onPressed: () => openSiteRoute(context, CompetitionPage.routeFor(competitionId)),
                child: Text('${match.competitionName} · VIEW TABLE'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Goals extends StatelessWidget {
  const _Goals({required this.match});

  final MatchDetails match;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Scoring',
      child: DividedColumn(
        children: [
          for (final g in match.goals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(g.minute == null ? '' : "${g.minute}'", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.muted)),
                  ),
                  Expanded(
                    child: Text(
                      [g.playerName ?? (g.isHome ? match.home.schoolName : match.away.schoolName), if (g.playerName != null) '(${g.isHome ? match.home.schoolName : match.away.schoolName})'].join(' '),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink),
                    ),
                  ),
                  Text(g.points == 1 ? 'Goal' : '+${g.points}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.green)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report});

  final MatchReport report;

  @override
  Widget build(BuildContext context) => SectionCard(
        title: 'Match report',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(report.summary, style: const TextStyle(fontSize: 13, color: AppColors.ink, height: 1.6)),
              if (report.author != null) ...[const SizedBox(height: 8), Text('By ${report.author}', style: _muted)],
            ],
          ),
        ),
      );
}

class _Lineups extends StatelessWidget {
  const _Lineups({required this.match, required this.lineups});

  final MatchDetails match;
  final MatchLineups lineups;

  Widget _side(String school, MatchLineup? lineup) {
    List<Widget> rows(List<LineupPlayer> players) => [
          for (final p in players)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                [if (p.jerseyNumber != null) '${p.jerseyNumber}.', p.name, if (p.position != null && p.position!.isNotEmpty) '· ${p.position}'].join(' '),
                style: const TextStyle(fontSize: 13, color: AppColors.ink),
              ),
            ),
        ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(school, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink)),
        if (lineup?.formation != null) Text('Formation ${lineup!.formation}', style: _muted),
        const SizedBox(height: 6),
        if (lineup == null)
          const Text('Lineup not available.', style: _muted)
        else ...[
          ...rows(lineup.starters),
          if (lineup.bench.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('BENCH', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4)),
            ...rows(lineup.bench),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = _side(match.home.schoolName, lineups.home);
    final away = _side(match.away.schoolName, lineups.away);
    return SectionCard(
      title: 'Lineups',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 560
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: home), const SizedBox(width: 24), Expanded(child: away)])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [home, const SizedBox(height: 18), away]),
        ),
      ),
    );
  }
}
