import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/live/live_providers.dart';
import '../../core/theme/aura_scaffold.dart';
import '../../core/theme/feedback.dart';
import '../../core/theme/floating_nav_bar.dart';
import '../history/history_screen.dart';
import '../history/session_screen.dart';
import '../live/live_screen.dart';
import '../settings/settings_screen.dart';

/// Live, History and Settings behind the floating pill bar. Tabs keep their state, so a recording continues while you
/// look at something else. Back on History or Settings returns to Live instead of closing the app.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;

  void _select(int i) {
    if (i == 1) ref.invalidate(historyProvider);
    setState(() => _tab = i);
  }

  void _open(String id) => Navigator.of(context).push(fadeRoute((_) => SessionScreen(id: id)));

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: AuraScaffold(
        floatingBar: FloatingNavBar(currentIndex: _tab, onChanged: _select),
        body: IndexedStack(
          index: _tab,
          children: [
            LiveScreen(onOpenSession: _open),
            HistoryScreen(onOpen: _open, onRecord: () => _select(0)),
            const SettingsScreen(),
          ],
        ),
      ),
    );
  }
}
