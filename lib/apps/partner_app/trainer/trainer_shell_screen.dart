import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_theme.dart';
import 'screens/trainer_absent_radar_screen.dart';
import 'screens/trainer_meal_queue_screen.dart';
import 'screens/trainer_members_onboarding_screen.dart';

class TrainerShellScreen extends StatefulWidget {
  final ValueChanged<int>? onTabChanged;

  const TrainerShellScreen({super.key, this.onTabChanged});

  @override
  State<TrainerShellScreen> createState() => TrainerShellScreenState();
}

class TrainerShellScreenState extends State<TrainerShellScreen> {
  int _tabIndex = 0;
  String _membersFilter = 'All';
  int _membersFilterRevision = 0;

  void selectTab(int index) {
    if (index < 0 || index > 3 || _tabIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _tabIndex = index);
    widget.onTabChanged?.call(index);
  }

  void openMembersWithFilter(String filter) {
    HapticFeedback.selectionClick();
    setState(() {
      _membersFilter = filter;
      _membersFilterRevision++;
      _tabIndex = 1;
    });
    widget.onTabChanged?.call(1);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      TrainerMembersOnboardingScreen(
        mode: TrainerFloorMode.home,
        onOpenMembersTab: openMembersWithFilter,
        onSwitchToRadarTab: () => selectTab(3),
      ),
      TrainerMembersOnboardingScreen(
        mode: TrainerFloorMode.members,
        externalFilter: _membersFilter,
        filterRevision: _membersFilterRevision,
      ),
      const TrainerMealQueueScreen(),
      const TrainerAbsentRadarScreen(),
    ];
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          return Scaffold(
            backgroundColor: p.bg,
            extendBody: true,
            body: IndexedStack(
              index: _tabIndex,
              children: screens,
            ),
            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    p.bg.withValues(alpha: 0.0),
                    p.bg.withValues(alpha: 0.86),
                    p.bg,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7A5618)
                              .withValues(alpha: 0.14),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          height: 62,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: p.border, width: 1),
                          ),
                          child: Row(
                            children: [
                              _buildNavItem(
                                p: p,
                                navKey:
                                    const ValueKey('trainer_nav_admissions'),
                                index: 0,
                                activeIcon: Icons.home_rounded,
                                inactiveIcon: Icons.home_outlined,
                                label: 'Floor',
                              ),
                              const SizedBox(width: 2),
                              _buildNavItem(
                                p: p,
                                navKey: const ValueKey('trainer_nav_members'),
                                index: 1,
                                activeIcon: Icons.people_alt_rounded,
                                inactiveIcon: Icons.people_alt_outlined,
                                label: 'Members',
                              ),
                              const SizedBox(width: 2),
                              _buildNavItem(
                                p: p,
                                navKey: const ValueKey('trainer_nav_meals'),
                                index: 2,
                                activeIcon: Icons.restaurant_rounded,
                                inactiveIcon: Icons.restaurant_outlined,
                                label: 'Meals',
                              ),
                              const SizedBox(width: 2),
                              _buildNavItem(
                                p: p,
                                navKey: const ValueKey('trainer_nav_radar'),
                                index: 3,
                                activeIcon: Icons.qr_code_2_rounded,
                                inactiveIcon: Icons.qr_code_2_outlined,
                                label: 'Radar',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNavItem({
    required AppPalette p,
    required Key navKey,
    required int index,
    required IconData activeIcon,
    required IconData inactiveIcon,
    required String label,
  }) {
    final selected = _tabIndex == index;
    return Expanded(
      child: GestureDetector(
        key: navKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => selectTab(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFFF1CE) : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            border: selected
                ? Border.all(
                    color: p.gold.withValues(alpha: 0.25),
                    width: 1,
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? activeIcon : inactiveIcon,
                size: 21,
                color: selected ? p.gold : p.textMuted,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? p.textPrimary : p.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
