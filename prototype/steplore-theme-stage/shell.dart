import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/trail_illustration.dart';
import 'explore/explore_screen.dart';
import 'explore/session_store.dart';
import 'trail_theme.dart';

enum AppTab {
  explore('Explore', Icons.explore, 'Find new trails', ''),
  badges('Badges', Icons.workspace_premium, 'Badge collection',
      'Your achievements will appear here when badges are available.'),
  friends('Friends', Icons.people_alt_rounded, 'Explore together',
      'Friend connections will appear here when they are available.'),
  profile('Profile', Icons.person_rounded, 'Explorer profile',
      'Manage your StepLore session.');

  const AppTab(this.label, this.icon, this.title, this.message);
  final String label;
  final IconData icon;
  final String title;
  final String message;
}

class GameShell extends StatefulWidget {
  const GameShell({
    super.key,
    required this.userId,
    required this.signOut,
    this.client,
  });
  final String userId;
  final SupabaseClient? client;
  final Future<void> Function() signOut;

  @override
  State<GameShell> createState() => _GameShellState();
}

class _GameShellState extends State<GameShell> {
  AppTab _tab = AppTab.explore;
  bool _signingOut = false;
  bool? _firstVisit;

  @override
  void initState() {
    super.initState();
    unawaited(_greet());
  }

  Future<void> _greet() async {
    final user = widget.client?.auth.currentUser;
    final created = user == null ? null : DateTime.tryParse(user.createdAt);
    var returning = created != null &&
        DateTime.now().difference(created) > const Duration(days: 1);
    try {
      final visits = SessionStore(widget.userId, kind: 'welcome');
      returning = await visits.read() != null || returning;
      await visits.write({'seen': true});
    } catch (_) {
      // An unavailable local store should not block access to Explore.
    }
    if (mounted) setState(() => _firstVisit = !returning);
  }

  Future<void> _logout() async {
    setState(() => _signingOut = true);
    try {
      await widget.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign-out failed. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _tab == AppTab.explore ? null : AppBar(title: Text(_tab.label)),
    body: IndexedStack(
      index: _tab == AppTab.explore ? 0 : 1,
      sizing: StackFit.expand,
      children: [
        ExploreScreen(
          userId: widget.userId,
          visible: _tab == AppTab.explore,
          client: widget.client,
          firstVisit: _firstVisit,
        ),
        if (_tab != AppTab.explore)
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const TrailIllustration(),
                    const SizedBox(height: 18),
                    TrailPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(_tab.icon, color: trailInk, size: 30),
                          const SizedBox(height: 8),
                          Text(_tab.title, style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 6),
                          Text(_tab.message),
                          if (_tab == AppTab.profile) ...[
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: _signingOut ? null : _logout,
                              icon: const Icon(Icons.logout_rounded),
                              label: const Text('Sign out'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          const SizedBox.shrink(),
      ],
    ),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: trailInk, width: 2)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: NavigationBar(
          selectedIndex: _tab.index,
          onDestinationSelected: (index) => setState(() => _tab = AppTab.values[index]),
          destinations: [
            for (final tab in AppTab.values)
              NavigationDestination(icon: Icon(tab.icon, color: trailInk), label: tab.label),
          ],
        ),
      ),
    ),
  );
}
