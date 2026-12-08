import 'package:flutter/material.dart';

import '../../api/learner_api.dart';
import '../../api/session.dart';
import 'site_routes.dart';
import 'ui_kit.dart';

enum FollowKind { school, competition }

/// Follow or unfollow a school or a competition, to hear about its matches.
/// Players get the toggle, visitors a prompt to log in, and coaches nothing.
class FollowButton extends StatefulWidget {
  const FollowButton({super.key, required this.kind, required this.id});

  final FollowKind kind;
  final int id;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  bool? _following;
  bool _busy = false;
  String? _error;
  bool _loadedFor = false;

  LearnerApi get _api => LearnerApi(SessionScope.read(context).api);

  Future<void> _load() async {
    try {
      final f = await _api.favourites();
      final ids = (widget.kind == FollowKind.school ? f.schools : f.competitions).map((i) => i.id);
      if (mounted) setState(() => _following = ids.contains(widget.id));
    } catch (_) {
      // The button stays hidden; the page itself is unaffected.
      if (mounted) setState(() => _following = null);
    }
  }

  Future<void> _toggle() async {
    final on = !(_following ?? false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.kind == FollowKind.school ? _api.setFollowSchool(widget.id, on) : _api.setFollowCompetition(widget.id, on));
      if (mounted) setState(() => _following = on);
    } catch (e) {
      if (mounted) setState(() => _error = learnerError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    final noun = widget.kind == FollowKind.school ? 'school' : 'competition';
    if (user == null) {
      if (session.isRestoring) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerRight,
        child: SiteButton(
          label: 'LOG IN TO FOLLOW',
          small: true,
          variant: SiteButtonVariant.outline,
          onPressed: () => openSiteRoute(context, SiteRoutes.login),
        ),
      );
    }
    if (!user.isLearner) return const SizedBox.shrink();
    if (!_loadedFor) {
      _loadedFor = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
    final following = _following;
    if (following == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerRight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SiteButton(
            label: following ? 'FOLLOWING ✓' : 'FOLLOW THIS ${noun.toUpperCase()}',
            small: true,
            variant: following ? SiteButtonVariant.outline : SiteButtonVariant.green,
            onPressed: _busy ? null : _toggle,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!, style: TextStyle(fontSize: 12, color: Colors.red.shade700, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}
