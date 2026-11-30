import 'package:flutter/material.dart';

import '../payments.dart';
import '../profile_service.dart';
import 'explore_screen.dart';
import 'home_screen.dart';
import 'learn_screen.dart';
import 'manage/admin_panel.dart';
import 'manage/institute_dashboard.dart';
import 'manage/mentor_dashboard.dart';
import 'mentors_screen.dart';
import 'profile_screen.dart';

/// Bottom navigation. Tabs depend on the account role (profiles.role):
///   student   → Home · Explore · Learn · Mentors · Profile
///   institute → Home · Explore · Dashboard · Profile
///   mentor    → Home · Explore · Dashboard · Mentors · Profile
///   admin     → Home · Explore · Learn · Admin · Profile
/// The Android back button returns to Home before closing the app.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _Tab {
  const _Tab(this.label, this.icon, this.selected, this.page);
  final String label;
  final IconData icon, selected;
  final Widget page;
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  String _role = 'student';

  @override
  void initState() {
    super.initState();
    loadMyProfile().then((p) {
      if (mounted && p != null) setState(() => _role = '${p['role'] ?? 'student'}');
      if ((p?['role'] ?? 'student') == 'student') Payments.instance.start();
    }).catchError((_) {});
  }

  void _goTab(int i) => setState(() => _tab = i);

  List<_Tab> _tabs() {
    final home = _Tab('Home', Icons.home_outlined, Icons.home, HomeScreen(onExplore: () => _goTab(1)));
    const explore = _Tab('Explore', Icons.search, Icons.search, ExploreScreen());
    final learn = _Tab('Learn', Icons.menu_book_outlined, Icons.menu_book, LearnScreen(onExplore: () => _goTab(1)));
    const mentors = _Tab('Mentors', Icons.people_outline, Icons.people, MentorsScreen());
    const profile = _Tab('Profile', Icons.person_outline, Icons.person, ProfileScreen());
    switch (_role) {
      case 'institute':
        return [home, explore, const _Tab('Dashboard', Icons.dashboard_outlined, Icons.dashboard, InstituteDashboard(embedded: true)), profile];
      case 'mentor':
        return [home, explore, const _Tab('Dashboard', Icons.dashboard_outlined, Icons.dashboard, MentorDashboard()), mentors, profile];
      case 'admin':
        return [home, explore, learn, const _Tab('Admin', Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, AdminPanel()), profile];
      default:
        return [home, explore, learn, mentors, profile];
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs();
    final idx = _tab < tabs.length ? _tab : 0;
    return PopScope(
      canPop: idx == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTab(0);
      },
      child: Scaffold(
        body: IndexedStack(index: idx, children: tabs.map((t) => t.page).toList()),
        bottomNavigationBar: NavigationBar(
          selectedIndex: idx,
          onDestinationSelected: _goTab,
          destinations: tabs.map((t) => NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selected), label: t.label)).toList(),
        ),
      ),
    );
  }
}
