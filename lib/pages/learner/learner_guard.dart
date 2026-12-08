import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../widgets/site/page_hero.dart';
import '../../widgets/site/site_routes.dart';
import '../../widgets/site/site_scaffold.dart';
import '../../widgets/site/ui_kit.dart';

/// Shows [builder] only to a signed-in player. Visitors get a log in prompt, coaches and
/// administrators an explanation, and a saved login being checked a spinner.
class LearnerGuard extends StatelessWidget {
  const LearnerGuard({
    super.key,
    required this.currentRoute,
    required this.title,
    required this.subtitle,
    required this.builder,
  });

  final String currentRoute;
  final String title;
  final String subtitle;
  final Widget Function(BuildContext context, AppUser learner) builder;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    if (user != null && user.isLearner) return builder(context, user);

    final Widget body;
    if (session.isRestoring) {
      body = const Center(child: CircularProgressIndicator());
    } else if (user == null) {
      body = SectionCard(
        title: 'Log in to continue',
        child: Column(
          children: [
            const EmptyState('This page is for signed-in players.'),
            const SizedBox(height: 12),
            SiteButton(label: 'LOG IN', small: true, onPressed: () => openSiteRoute(context, SiteRoutes.login)),
            const SizedBox(height: 12),
          ],
        ),
      );
    } else {
      body = const SectionCard(
        title: 'Players only',
        child: Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: EmptyState('This page is for player accounts. Coaches have their own area under My Team.'),
        ),
      );
    }
    return SiteScaffold(
      currentRoute: currentRoute,
      children: [
        PageHero(title: title, breadcrumb: title, subtitle: subtitle),
        ContentWidth(child: Padding(padding: const EdgeInsets.symmetric(vertical: 56), child: body)),
      ],
    );
  }
}
