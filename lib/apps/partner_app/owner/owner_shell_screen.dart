import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import 'screens/owner_audit_log_screen.dart';
import 'screens/owner_orders_leads_screen.dart';
import 'screens/owner_revenue_screen.dart';

class OwnerShellScreen extends StatefulWidget {
  final ValueChanged<int>? onTabChanged;
  final ValueChanged<double>? onMembersHeaderCollapseChanged;

  const OwnerShellScreen({
    super.key,
    this.onTabChanged,
    this.onMembersHeaderCollapseChanged,
  });

  @override
  State<OwnerShellScreen> createState() => _OwnerShellScreenState();
}

class _OwnerShellScreenState extends State<OwnerShellScreen> {
  int _tabIndex = 0;
  String _auditFilter = 'All';

  void _setTab(int nextTab, {String? filter}) {
    setState(() {
      if (filter != null) _auditFilter = filter;
      _tabIndex = nextTab;
    });
    widget.onTabChanged?.call(nextTab);
  }

  void _openAuditTab(String filter) => _setTab(1, filter: filter);

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          return BlocBuilder<SmartGymBloc, SmartGymState>(
            builder: (context, state) {
              final pendingCount = state.trainerRequests.length;
              return Scaffold(
                backgroundColor: p.bg,
                extendBody: true,
                body: IndexedStack(
                  index: _tabIndex,
                  children: [
                    OwnerRevenueScreen(
                      onOpenWalkInLeads: () => _setTab(2),
                      onOpenAuditLog: _openAuditTab,
                    ),
                    OwnerAuditLogScreen(
                      embedded: true,
                      activeFilter: _auditFilter,
                      onFilterChanged: (f) => setState(() => _auditFilter = f),
                      onHeaderCollapseChanged: (progress) {
                        if (_tabIndex == 1) {
                          widget.onMembersHeaderCollapseChanged?.call(progress);
                        }
                      },
                    ),
                    const OwnerOrdersLeadsScreen(),
                  ],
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
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                            BoxShadow(
                              color: p.gold.withValues(alpha: 0.06),
                              blurRadius: 12,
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
                                border: Border.all(
                                  color: p.border.withValues(alpha: 0.9),
                                ),
                              ),
                              child: Row(
                                children: [
                                  _buildNavItem(
                                    p: p,
                                    navKey: const ValueKey('owner_nav_home'),
                                    index: 0,
                                    activeIcon: Icons.home_rounded,
                                    inactiveIcon: Icons.home_outlined,
                                    label: 'Home',
                                    badgeCount: 0,
                                  ),
                                  _buildNavItem(
                                    p: p,
                                    navKey: const ValueKey('owner_nav_audit'),
                                    index: 1,
                                    activeIcon: Icons.people_alt_rounded,
                                    inactiveIcon: Icons.people_outline_rounded,
                                    label: 'Members',
                                    badgeCount: 0,
                                  ),
                                  _buildNavItem(
                                    p: p,
                                    navKey:
                                        const ValueKey('owner_nav_trainers'),
                                    index: 2,
                                    activeIcon: Icons.bar_chart_rounded,
                                    inactiveIcon: Icons.bar_chart_outlined,
                                    label: 'Trainers',
                                    badgeCount: pendingCount,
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
    required int badgeCount,
  }) {
    final selected = _tabIndex == index;
    return Expanded(
      child: GestureDetector(
        key: navKey,
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_tabIndex == index) return;
          HapticFeedback.selectionClick();
          _setTab(index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: selected
                ? p.gold.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    selected ? activeIcon : inactiveIcon,
                    size: 21,
                    color: selected ? p.gold : p.textMuted,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -9,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4.5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: p.gold,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '$badgeCount',
                          style: TextStyle(
                            color: p.onAccent,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? p.gold : p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
