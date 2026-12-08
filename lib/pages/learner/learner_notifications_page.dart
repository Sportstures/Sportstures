import 'package:flutter/material.dart';

import '../../api/notifications_api.dart';
import '../../widgets/site/site_routes.dart';
import '../coach/coach_notifications_page.dart';
import '../matches/match_page.dart';
import 'learner_guard.dart';

/// A player's inbox, and which kinds of notification to get.
class LearnerNotificationsPage extends StatelessWidget {
  const LearnerNotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LearnerGuard(
      currentRoute: SiteRoutes.learnerNotifications,
      title: 'Notifications',
      subtitle: 'Results, live scores and news from your teams and schools.',
      builder: (context, learner) => const NotificationsInbox(
        currentRoute: SiteRoutes.learnerNotifications,
        subtitle: 'Results, live scores and news from your teams and schools.',
        settings: learnerNotificationSettings,
        routeFor: learnerNotificationRoute,
        emptyText: 'Nothing yet. Results and live scores from what you follow will show here.',
      ),
    );
  }
}

/// The settings a player is shown, as (category, title, hint).
const learnerNotificationSettings = [
  ('matchResults', 'Match results', 'A match you follow has finished.'),
  ('liveMatches', 'Live matches', 'A match you follow kicks off, or a goal is scored.'),
  ('fixtureChanges', 'Match changes', 'A match you follow is scheduled, moved, postponed or cancelled.'),
  ('teamMembership', 'My teams', 'Your coach answers your request to join, or changes your team.'),
  ('lineupSelection', 'Lineups', 'You are picked for a lineup, or taken out of one.'),
];

/// Where tapping a notification leads, or null when it has nowhere to go.
String? learnerNotificationRoute(AppNotification n) {
  final id = n.fixtureId;
  if (id != null) return MatchPage.routeFor(id);
  if (n.type.startsWith('join_') || n.type.startsWith('squad_') || n.type == 'team_updated' || n.type == 'player_updated') {
    return SiteRoutes.learner;
  }
  return null;
}
