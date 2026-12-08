import 'package:flutter/material.dart';

import '../../api/learner_api.dart';
import '../../api/session.dart';
import '../../data/api_matches.dart';
import '../../data/sports_data.dart';
import '../../theme/app_colors.dart';
import 'match_rows.dart';
import 'site_routes.dart';
import 'ui_kit.dart';

/// "For you": a signed-in player's next matches and latest results, from their own school and
/// teams, the teams and schools they follow and their favourite sports. Nothing for anyone else.
class ForYouSection extends StatelessWidget {
  const ForYouSection({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    // maybeOf: pages are also built without a session (sample mode, tests), like the header.
    final user = SessionScope.maybeOf(context)?.user;
    if (user == null || !user.isLearner) return const SizedBox.shrink();
    // Keyed by the person, so a different sign-in loads their own feed.
    return Padding(padding: padding, child: _ForYou(key: ValueKey(user.id)));
  }
}

/// How many of each to show.
const forYouUpcoming = 5;
const forYouResults = 3;

class _Feed {
  const _Feed({required this.data, required this.picked});

  final SportsData data;

  /// Whether the player has picked any sport, team or school. With none, the feed is every match.
  final bool picked;
}

class _ForYou extends StatefulWidget {
  const _ForYou({super.key});

  @override
  State<_ForYou> createState() => _ForYouState();
}

class _ForYouState extends State<_ForYou> {
  late Future<_Feed> _future = _load();

  Future<_Feed> _load() async {
    final api = SessionScope.read(context).api;
    Future<List<Map<String, dynamic>>> read(Map<String, Object?> query) async {
      final body = await api.get('/api/fixtures', query: {'favorites': true, ...query}) as Map;
      return [for (final f in (body['fixtures'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)];
    }

    final results = await Future.wait<Object>([
      read({'when': 'upcoming', 'order': 'asc', 'limit': forYouUpcoming}),
      read({'when': 'past', 'order': 'desc', 'limit': forYouResults}),
      LearnerApi(api).favourites(),
    ]);
    final favourites = results[2] as Favourites;
    return _Feed(
      data: ApiMatchSource.parse(results[0] as List<Map<String, dynamic>>, results[1] as List<Map<String, dynamic>>),
      picked: favourites.sports.isNotEmpty || favourites.teams.isNotEmpty || favourites.schools.isNotEmpty,
    );
  }

  void _retry() {
    setState(() {
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'For you',
      trailing: CardLink(label: 'MY SPORTSTURES', onTap: () => openSiteRoute(context, SiteRoutes.learner)),
      child: FutureBuilder<_Feed>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) {
            return Column(children: [
              const EmptyState("Your matches couldn't be loaded."),
              const SizedBox(height: 8),
              SiteButton(label: 'TRY AGAIN', small: true, onPressed: _retry),
              const SizedBox(height: 12),
            ]);
          }
          final feed = snapshot.data!;
          final upcoming = feed.data.fixtures.take(forYouUpcoming).toList();
          final results = feed.data.results.take(forYouResults).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!feed.picked)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text.rich(
                    TextSpan(
                      text: 'Showing every match. ',
                      children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.baseline,
                          baseline: TextBaseline.alphabetic,
                          child: InkWell(
                            onTap: () => openSiteRoute(context, SiteRoutes.learner),
                            child: const Text(
                              'Pick your sports and follow schools',
                              style: TextStyle(fontSize: 12, color: AppColors.green, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const TextSpan(text: ' to see just yours.'),
                      ],
                    ),
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ),
              if (upcoming.isEmpty && results.isEmpty)
                const EmptyState('No matches yet for your teams, schools and sports.')
              else ...[
                if (upcoming.isNotEmpty) ...[
                  const _Heading('Coming up'),
                  DividedColumn(children: [for (final f in upcoming) FixtureRow(fixture: f)]),
                ],
                if (results.isNotEmpty) ...[
                  const _Heading('Latest results'),
                  DividedColumn(children: [for (final r in results) ResultRow(result: r)]),
                ],
              ],
              const SizedBox(height: 4),
            ],
          );
        },
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 2),
        child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4)),
      );
}
