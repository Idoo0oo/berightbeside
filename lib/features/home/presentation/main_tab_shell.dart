import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/home/presentation/home_screen.dart';
import 'package:kabar/features/home/presentation/mochi_journal_tab.dart';
import 'package:kabar/features/settings/presentation/settings_screen.dart';
import 'package:kabar/shared/widgets/floating_two_tab_dock.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';

class MainTabShell extends ConsumerStatefulWidget {
  const MainTabShell({
    super.key,
    required this.onOpenValidationGate,
    this.isLiveSession = false,
    this.needsPushActivation = false,
    this.hasExtraMenus = false,
    this.uid,
    this.coupleId,
    this.displayName = 'Kamu',
    this.nudgePrefs = const UserNudgePreferences(),
  });

  final VoidCallback onOpenValidationGate;
  final bool isLiveSession;
  final bool needsPushActivation;
  final bool hasExtraMenus;
  final String? uid;
  final String? coupleId;
  final String displayName;
  final UserNudgePreferences nudgePrefs;

  @override
  ConsumerState<MainTabShell> createState() => _MainTabShellState();
}

class _MainTabShellState extends ConsumerState<MainTabShell> {
  int _selectedIndex = 0;

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          onOpenValidationGate: widget.onOpenValidationGate,
          uid: widget.uid,
          coupleId: widget.coupleId,
          initialDisplayName: widget.displayName,
          initialNudgePrefs: widget.nudgePrefs,
          isLiveSession: widget.isLiveSession,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final petName = ref.watch(
      homeControllerProvider.select((s) => s.petName),
    );

    return Scaffold(
      body: StationeryBackdrop(
        child: Column(
          children: [
            Expanded(
              child: IndexedStack(
                index: _selectedIndex,
                children: [
                  HomeScreen(
                    embeddedInShell: true,
                    onOpenValidationGate: widget.onOpenValidationGate,
                    onOpenSettings: _openSettings,
                    isLiveSession: widget.isLiveSession,
                    needsPushActivation: widget.needsPushActivation,
                    hasExtraMenus: widget.hasExtraMenus,
                    uid: widget.uid,
                    coupleId: widget.coupleId,
                    displayName: widget.displayName,
                    nudgePrefs: widget.nudgePrefs,
                  ),
                  MochiJournalTab(
                    onOpenSettings: _openSettings,
                    coupleId: widget.coupleId,
                    uid: widget.uid,
                    isLiveSession: widget.isLiveSession,
                  ),
                ],
              ),
            ),
            FloatingTwoTabDock(
              selectedIndex: _selectedIndex,
              mochiLabel: petName,
              onSelected: (index) => setState(() => _selectedIndex = index),
            ),
          ],
        ),
      ),
    );
  }
}
