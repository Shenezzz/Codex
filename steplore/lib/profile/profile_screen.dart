import 'package:flutter/material.dart';

import 'profile_activity.dart';
import 'profile_data.dart';
import 'profile_forms.dart';
import 'profile_widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.api,
    required this.userId,
    required this.signOut,
    required this.onAppearanceChanged,
    required this.openBadges,
    required this.onPageChanged,
  });

  final ProfileApi api;
  final String userId;
  final Future<void> Function() signOut;
  final ValueChanged<Json> onAppearanceChanged;
  final VoidCallback openBadges;
  final ValueChanged<bool> onPageChanged;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler<void>(
    onPopWithResult: (_) => _navigator.currentState?.maybePop(),
    child: Navigator(
      key: _navigator,
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => _ProfileJournal(screen: widget),
      ),
    ),
  );
}

class _ProfileJournal extends StatefulWidget {
  const _ProfileJournal({required this.screen});

  final ProfileScreen screen;

  @override
  State<_ProfileJournal> createState() => _ProfileJournalState();
}

class _ProfileJournalState extends State<_ProfileJournal> {
  late Future<ProfileData> _profile = widget.screen.api.load();

  Future<void> _reload() async {
    final loading = widget.screen.api.load();
    setState(() {
      _profile = loading;
    });
    try {
      await loading;
    } catch (_) {
      // The FutureBuilder presents the retry state.
    }
  }

  Future<void> _openEditor(ProfileData data, {bool showTitles = false}) async {
    final saved = await _push<bool>(
      MaterialPageRoute(
        builder: (_) => ProfileEditor(
          api: widget.screen.api,
          data: data,
          showTitles: showTitles,
        ),
      ),
    );
    if (mounted && saved == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
      await _reload();
    }
  }

  Future<void> _openSettings(ProfileData data) async {
    final changed = await _push<bool>(
      MaterialPageRoute(
        builder: (_) => ProfileSettings(
          api: widget.screen.api,
          data: data,
          userId: widget.screen.userId,
          signOut: widget.screen.signOut,
          onAppearanceChanged: widget.screen.onAppearanceChanged,
        ),
      ),
    );
    if (mounted && changed == true) await _reload();
  }

  Future<T?> _push<T>(Route<T> route) async {
    widget.screen.onPageChanged(true);
    try {
      return await Navigator.of(context).push(route);
    } finally {
      if (mounted) widget.screen.onPageChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ProfileData>(
    future: _profile,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const _ProfileSkeleton();
      }
      if (!snapshot.hasData) {
        return ProfileList(
          children: [
            const Text('Could not load your explorer journal.'),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: _reload,
                child: const Text('Retry'),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: widget.screen.signOut,
                child: const Text('Sign out'),
              ),
            ),
          ],
        );
      }

      final data = snapshot.requireData;
      final identity = data.identity;
      final totals = data.totals;
      final units = identity['distance_units'] as String;
      final colors = Theme.of(context).colorScheme;
      final next = data.nextTitle;
      final size = totals['localSize'] as int;
      final local = totals['localVisited'] as int;
      final count = totals['visited'] as int;
      final bio = identity['biography'] as String;
      return RefreshIndicator(
        onRefresh: _reload,
        child: ProfileList(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.onPrimaryContainer,
                  child: Icon(
                    avatars[identity['avatar']]?.$1 ?? Icons.explore_outlined,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        identity['display_name'] as String,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        '@${identity['username']}',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      Text(
                        data.equippedLabel,
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Joined ${profileDate(context, identity['created_at'] as String)}',
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _openSettings(data),
                  tooltip: 'Settings',
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            if (bio.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(bio),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => _openEditor(data),
                child: const Text('Edit profile'),
              ),
            ),
            const ProfileHeading('Exploration record'),
            _StatGrid(
              metrics: [
                (
                  Icons.directions_walk,
                  'Distance walked',
                  profileDistance(context, totals['distance'], units),
                ),
                (
                  Icons.hexagon_outlined,
                  'Cells discovered',
                  profileNumber(context, count),
                ),
                (
                  Icons.crop_square,
                  'Area explored',
                  profileArea(context, totals['area'], units),
                ),
                (
                  Icons.workspace_premium_outlined,
                  'Achievements',
                  profileNumber(context, totals['achievements']),
                ),
                (
                  Icons.terrain_outlined,
                  'Expeditions',
                  profileNumber(context, totals['sessions']),
                ),
                (
                  Icons.calendar_today_outlined,
                  'Active days',
                  profileNumber(context, totals['active_days']),
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: const Text('More statistics'),
              children: [
                ProfileMetric(
                  'Total walking time',
                  profileDuration(totals['duration_ms']),
                ),
                ProfileMetric(
                  'Longest expedition by time',
                  profileDuration(totals['longest_ms']),
                ),
                ProfileMetric(
                  'New cells this week',
                  profileNumber(context, totals['new_this_week']),
                ),
              ],
            ),
            const ProfileHeading('Local exploration'),
            if (size > 0) ...[
              ProfileMetric(
                '$local of $size cells',
                '${(100 * local / size).round()}%',
              ),
              LinearProgressIndicator(
                value: local / size,
                borderRadius: BorderRadius.circular(6),
                semanticsLabel: 'Local exploration',
              ),
            ] else
              const Text(
                'Your local region appears after you initialize it in Explore.',
              ),
            ProfileHeading(
              'Explorer titles',
              action: TextButton(
                onPressed: () => _openEditor(data, showTitles: true),
                child: const Text('View titles'),
              ),
            ),
            if (next != null) ...[
              ProfileMetric(
                'Next title · ${next['label']}',
                '$count / ${next['required_cells']} cells',
              ),
              LinearProgressIndicator(
                value: count / (next['required_cells'] as int),
                borderRadius: BorderRadius.circular(6),
                semanticsLabel: 'Progress to ${next['label']}',
              ),
            ] else
              const Text('You have unlocked every explorer title.'),
            ProfileHeading(
              'Featured achievements',
              action: TextButton(
                onPressed: () => _openEditor(data),
                child: const Text('Edit'),
              ),
            ),
            if (data.featured.isEmpty)
              const Text(
                'Choose up to three earned achievements to display here.',
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final badge in data.featured)
                    Chip(
                      avatar: const Icon(
                        Icons.workspace_premium_outlined,
                        size: 19,
                      ),
                      label: Text(badge['title'] as String),
                    ),
                ],
              ),
            if (data.recentBadges.isNotEmpty) ...[
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Recently unlocked'),
                children: [
                  for (final badge in data.recentBadges)
                    ProfileMetric(
                      badge['title'] as String,
                      profileDate(context, badge['earned_at'] as String),
                    ),
                ],
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: widget.screen.openBadges,
                child: const Text('Open Badges'),
              ),
            ),
            const ProfileHeading('Activity calendar'),
            ProfileHeatmap(data: data),
            ProfileHeading(
              'Recent expeditions',
              action: TextButton(
                onPressed: () => _push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        ProfileHistory(api: widget.screen.api, units: units),
                  ),
                ),
                child: const Text('View all activities'),
              ),
            ),
            if (data.recent.isEmpty)
              const Text(
                'Your completed walks will appear here after validation.',
              )
            else
              for (final activity in data.recent)
                ExpeditionTile(activity: activity, units: units),
            const ProfileHeading('Settings and account'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.tune),
              title: const Text('Appearance, privacy and account'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSettings(data),
            ),
          ],
        ),
      );
    },
  );
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.metrics});
  final List<(IconData, String, String)> metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 560 ? 3 : 2;
      final colors = Theme.of(context).colorScheme;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (icon, label, value) in metrics)
            SizedBox(
              width: (constraints.maxWidth - 8 * (columns - 1)) / columns,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 18, color: colors.primary),
                      const SizedBox(height: 4),
                      Text(
                        value,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        label,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Semantics(
      label: 'Loading explorer journal',
      liveRegion: true,
      child: ProfileList(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: CircleAvatar(radius: 27, backgroundColor: color),
          ),
          for (final height in [24.0, 96.0, 96.0, 48.0, 112.0])
            Container(
              height: height,
              margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
        ],
      ),
    );
  }
}
