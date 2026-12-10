import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'explore/explore_screen.dart';
import 'profile/profile_data.dart';
import 'profile/profile_screen.dart';

enum AppTab {
  explore('Explore', Icons.explore_outlined, 'Explore'),
  badges('Badges', Icons.workspace_premium_outlined, 'Badges'),
  friends('Friends', Icons.people_outline, 'Friend connections'),
  profile('Profile', Icons.person_outline, 'Profile and privacy settings');

  const AppTab(this.label, this.icon, this.feature);
  final String label;
  final IconData icon;
  final String feature;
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
  bool _profilePageOpen = false;
  ProfileApi? _profile;
  String _theme = 'system';
  bool _reducedMotion = false;
  bool _editedAppearance = false;

  @override
  void initState() {
    super.initState();
    if (widget.client case final client?) {
      _profile = ProfileApi(client, widget.userId);
      _loadAppearance();
    }
  }

  Future<void> _loadAppearance() async {
    try {
      final appearance = await _profile!.appearance();
      if (mounted && !_editedAppearance && appearance != null) {
        _applyAppearance(appearance);
      }
    } catch (_) {
      // The shell remains usable when offline.
    }
  }

  void _applyAppearance(Json identity) {
    setState(() {
      _editedAppearance = true;
      _theme = identity['theme'] as String;
      _reducedMotion = identity['reduced_motion'] as bool;
    });
  }

  Future<void> _logout() async {
    if (_signingOut) return;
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
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final brightness = switch (_theme) {
      'light' => Brightness.light,
      'dark' => Brightness.dark,
      _ => media.platformBrightness,
    };
    return Theme(
      data: ThemeData(
        colorSchemeSeed: const Color(0xff235847),
        brightness: brightness,
      ),
      child: MediaQuery(
        data: media.copyWith(
          disableAnimations: media.disableAnimations || _reducedMotion,
        ),
        child: _shell(),
      ),
    );
  }

  Widget _shell() => Scaffold(
    appBar: _profilePageOpen ? null : AppBar(title: Text(_tab.label)),
    body: SafeArea(
      child: IndexedStack(
        index: _tab == AppTab.explore ? 0 : 1,
        sizing: StackFit.expand,
        children: [
          ExploreScreen(
            userId: widget.userId,
            visible: _tab == AppTab.explore,
            client: widget.client,
          ),
          if (_tab == AppTab.profile && _profile != null)
            ProfileScreen(
              api: _profile!,
              userId: widget.userId,
              signOut: _logout,
              onAppearanceChanged: _applyAppearance,
              openBadges: () => setState(() => _tab = AppTab.badges),
              onPageChanged: (open) => setState(() => _profilePageOpen = open),
            )
          else
            ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  _tab == AppTab.profile
                      ? 'Profile is unavailable. Sign in with a connected account.'
                      : '${_tab.feature} — not implemented.',
                ),
                if (_tab == AppTab.profile) ...[
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: _signingOut ? null : _logout,
                      child: const Text('Sign out'),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    ),
    bottomNavigationBar: _profilePageOpen
        ? null
        : NavigationBar(
            selectedIndex: _tab.index,
            onDestinationSelected: (index) =>
                setState(() => _tab = AppTab.values[index]),
            destinations: [
              for (final tab in AppTab.values)
                NavigationDestination(icon: Icon(tab.icon), label: tab.label),
            ],
          ),
  );
}
