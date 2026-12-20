import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../domain/models/gym_subscription.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../analytics/owner_analytics_widgets.dart';
import '../owner_add_member_screen.dart';
import '../owner_gym_settings_sheet.dart';
import '../owner_team_qr_sheet.dart';
import 'owner_audit_log_screen.dart';
import 'owner_home_quick_sheets.dart';
import 'owner_subscription_screen.dart';

class OwnerRevenueScreen extends StatefulWidget {
  final VoidCallback? onOpenWalkInLeads;
  final ValueChanged<String>? onOpenAuditLog;

  const OwnerRevenueScreen({
    super.key,
    this.onOpenWalkInLeads,
    this.onOpenAuditLog,
  });

  @override
  State<OwnerRevenueScreen> createState() => _OwnerRevenueScreenState();
}

class _OwnerRevenueScreenState extends State<OwnerRevenueScreen> {
  final Set<String> _hiddenTrialGyms = <String>{};
  final Set<String> _checkedTrialGyms = <String>{};

  void _syncTrialBannerPrefs(String gymId, SubscriptionPhase phase) {
    if (phase != SubscriptionPhase.trial ||
        gymId.isEmpty ||
        _checkedTrialGyms.contains(gymId)) {
      return;
    }
    _checkedTrialGyms.add(gymId);
    SharedPreferences.getInstance().then((prefs) async {
      final key = 'owner_trial_banner_seen_$gymId';
      final alreadySeen = prefs.getBool(key) ?? false;
      if (alreadySeen) {
        if (mounted) {
          setState(() => _hiddenTrialGyms.add(gymId));
        }
      } else {
        // Show once on first open, then hide on subsequent sessions until <= 2 days left.
        await prefs.setBool(key, true);
      }
    }).catchError((_) {});
  }

  void _openAudit(BuildContext context, String filter) {
    if (widget.onOpenAuditLog != null) {
      widget.onOpenAuditLog!(filter);
    } else {
      OwnerAuditLogScreen.open(context, initialFilter: filter);
    }
  }

  void _openEnrollMember(BuildContext context, SmartGymState state) {
    if (!OwnerSubscriptionScreen.guardWriteAccess(
      context,
      state,
      actionLabel: 'enroll members',
    )) {
      return;
    }
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<SmartGymBloc>(),
          child: const OwnerAddMemberScreen(),
        ),
      ),
    );
  }

  void _openQrSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    final p = AppPalette.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BlocProvider.value(
        value: context.read<SmartGymBloc>(),
        child: const OwnerTeamQrSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          return BlocBuilder<SmartGymBloc, SmartGymState>(
            builder: (context, state) {
              final gym = state.currentGym;
              final sub = gym.subscription;
              final subPhase = sub.phase();
              _syncTrialBannerPrefs(gym.id, subPhase);
              final isPlainTrial = subPhase == SubscriptionPhase.trial &&
                  !sub.canClaimUpgradeCredit();
              final trialDaysLeft = sub.daysRemaining();
              final showSubBanner = isPlainTrial
                  ? (trialDaysLeft <= 2 || !_hiddenTrialGyms.contains(gym.id))
                  : (subPhase != SubscriptionPhase.active ||
                      sub.canClaimUpgradeCredit());
              final expiringList = state.expiringOrExpiredMembers;
              final activePtCount =
                  state.activeMembers.where((m) => m.isPtClient).length;
              final pendingEnquiries =
                  state.enquiries.where((e) => !e.converted).length;

              return RefreshIndicator(
                color: p.gold,
                backgroundColor: p.card,
                onRefresh: () async {
                  context
                      .read<SmartGymBloc>()
                      .add(const RefreshGymDataEvent());
                  await Future<void>.delayed(
                    const Duration(milliseconds: 450),
                  );
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 104),
                  children: [
                    const SizedBox(height: 12),

                    if (showSubBanner) ...[
                      _OwnerSubscriptionBanner(
                        key: const ValueKey('home_subscription_banner'),
                        sub: sub,
                        phase: subPhase,
                        isExpansionVip: state.isCurrentGymExpansionVip(),
                        onTap: () => OwnerSubscriptionScreen.open(context),
                        onDismiss: isPlainTrial && trialDaysLeft > 2
                            ? () => setState(() => _hiddenTrialGyms.add(gym.id))
                            : null,
                      ),
                      const SizedBox(height: 10),
                    ] else
                      const SizedBox(height: 8),

                    if (!gym.hasLocation) ...[
                      Material(
                        color: p.gold.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          key: const ValueKey('home_set_location_strip'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            showOwnerGymSettingsSheet(
                              context,
                              state,
                              focusLocation: true,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: p.gold,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Set gym location · For accurate QR check-ins',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Set',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: p.gold,
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: p.gold,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // 1. Single Unified Container: Total Collections + Revenue Trend
                    CredStaggeredItem(
                      index: 0,
                      child: OwnerCeoHeroCard(state: state),
                    ),
                    const SizedBox(height: 11),

                    // 2. White KPI Cards (3-column primary row + 2-column dues/leads row)
                    Row(
                      children: [
                        Expanded(
                          child: _GoldenKpiTile(
                            key: const ValueKey('home_metric_active'),
                            icon: Icons.groups_rounded,
                            value: '${state.activeMembersCount}',
                            label: 'Active Members',
                            footerText: activePtCount > 0
                                ? '▲ $activePtCount PT VIP'
                                : 'Quick View →',
                            footerColor: p.accent,
                            onTap: () => showActiveMembersSheet(
                              context,
                              onViewFullMembers: () =>
                                  _openAudit(context, 'All'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: _GoldenKpiTile(
                            key: const ValueKey('home_metric_expiring'),
                            icon: Icons.event_note_rounded,
                            value: '${expiringList.length}',
                            label: 'Expiring Soon',
                            footerText: 'Quick View →',
                            footerColor: p.gold,
                            onTap: () {
                              showExpiringMembersSheet(
                                context,
                                onViewFullMembers: () =>
                                    _openAudit(context, 'Expiring'),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: _GoldenKpiTile(
                            key: const ValueKey('home_metric_floor'),
                            icon: Icons.sensors_rounded,
                            value: '${state.liveCrowd}',
                            label:
                                '${state.liveCrowd}/${gym.maxCapacity} IN FLOOR',
                            footerText: '● Live →',
                            footerColor: p.accent,
                            onTap: () => showLiveFloorSheet(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: _GoldenCompactRowTile(
                            key: const ValueKey('home_metric_dues'),
                            icon: Icons.payments_outlined,
                            label: 'Pending Dues',
                            value: formatInr(state.totalPendingDues),
                            isAlert: state.totalPendingDues > 0,
                            onTap: () => showPendingDuesSheet(context),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: _GoldenCompactRowTile(
                            key: const ValueKey('home_metric_walkins'),
                            icon: Icons.person_search_rounded,
                            label: 'Walk-In Leads',
                            value: '$pendingEnquiries',
                            isAlert: false,
                            onTap: () => showWalkInLeadsSheet(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 3. 4 Unique Quick Actions (Zero Duplicates with KPIs or Bottom Nav)
                    Text(
                      'Quick Actions',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.3,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _GoldenQuickActionTile(
                            key: const ValueKey('home_enroll_member_btn'),
                            icon: Icons.person_add_alt_1_rounded,
                            label: 'Enroll Member',
                            onTap: () => _openEnrollMember(context, state),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _GoldenQuickActionTile(
                            key: const ValueKey('home_log_walkin_btn'),
                            icon: Icons.person_pin_circle_rounded,
                            label: 'Log Walk-In',
                            onTap: () {
                              if (!OwnerSubscriptionScreen.guardWriteAccess(
                                context,
                                state,
                                actionLabel: 'log walk-in leads',
                              )) {
                                return;
                              }
                              HapticFeedback.selectionClick();
                              showQuickLogWalkInSheet(context);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _GoldenQuickActionTile(
                            key: const ValueKey('home_share_qr_btn'),
                            icon: Icons.qr_code_2_rounded,
                            label: 'Share QR',
                            onTap: () => _openQrSheet(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _GoldenQuickActionTile(
                            key: const ValueKey('home_gym_settings_btn'),
                            icon: Icons.tune_rounded,
                            label: 'Gym Settings',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              showOwnerGymSettingsSheet(context, state);
                            },
                          ),
                        ),
                      ],
                    ),

                    if (state.members.isEmpty) ...[
                      const SizedBox(height: 10),
                      const CredEmptyState(
                        icon: Icons.people_outline_rounded,
                        label: 'No members enrolled yet.',
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _GoldenKpiTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final String footerText;
  final Color footerColor;
  final VoidCallback? onTap;

  const _GoldenKpiTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    required this.footerText,
    required this.footerColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: p.cardShadow,
      ),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(11, 12, 11, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: p.cardSubtle,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: p.gold),
                ),
                const SizedBox(height: 9),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  footerText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: footerColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoldenCompactRowTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool isAlert;
  final VoidCallback? onTap;

  const _GoldenCompactRowTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.isAlert,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: p.cardShadow,
      ),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isAlert
                    ? Color.lerp(p.border, p.danger, 0.25)!
                    : p.border,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: isAlert
                        ? p.danger.withValues(alpha: 0.08)
                        : p.cardSubtle,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: isAlert ? p.danger : p.gold,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: isAlert ? p.danger : p.textPrimary,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: p.gold,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoldenQuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _GoldenQuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: p.cardShadow,
      ),
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      colors: [
                        Color(0xFFFFEDC2),
                        Color(0xFFFFF8E8),
                      ],
                    ),
                    border: Border.all(
                      color: p.gold.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Icon(icon, size: 20, color: p.gold),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OwnerSubscriptionBanner extends StatelessWidget {
  final GymSubscription sub;
  final SubscriptionPhase phase;
  final bool isExpansionVip;
  final VoidCallback onTap;
  final VoidCallback? onDismiss;

  const _OwnerSubscriptionBanner({
    super.key,
    required this.sub,
    required this.phase,
    this.isExpansionVip = false,
    required this.onTap,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final daysLeft = sub.daysRemaining();
    final hasUpgrade = sub.canClaimUpgradeCredit();

    // Minimal 1-line calm strip for Free Trial (no plan prices / clutter — tap to view plans).
    if (phase == SubscriptionPhase.trial && !hasUpgrade) {
      final urgent = daysLeft <= 2;
      final tone = urgent ? p.amber : p.gold;
      final dayLabel = daysLeft == 1 ? '1 day left' : '$daysLeft days left';
      return Material(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: tone,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Free Trial · $dayLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: tone,
                ),
                if (onDismiss != null) ...[
                  const SizedBox(width: 4),
                  InkWell(
                    key: const ValueKey('home_trial_banner_dismiss_btn'),
                    borderRadius: BorderRadius.circular(99),
                    onTap: onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: p.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final bool isDanger = phase == SubscriptionPhase.gracePeriod ||
        phase == SubscriptionPhase.lockedReadOnly;
    final Color tone = isDanger
        ? p.danger
        : (hasUpgrade || isExpansionVip)
            ? p.accent
            : p.gold;

    late final String title;
    late final String subtitle;
    late final String cta;

    if (phase == SubscriptionPhase.lockedReadOnly) {
      title = 'READ-ONLY MODE • SUBSCRIPTION EXPIRED';
      subtitle = 'Viewing members is open • Renew to unlock enrollments';
      cta = 'Unlock';
    } else if (phase == SubscriptionPhase.gracePeriod) {
      final g = sub.graceDaysRemaining();
      title = 'SUBSCRIPTION OVERDUE • ${g}D GRACE LEFT';
      subtitle = 'Renew now before Read-Only Mode locks new entries';
      cta = 'Renew';
    } else if (hasUpgrade) {
      final rem = sub.upgradeCreditDaysLeft();
      final credit = sub.upgradeCreditInr(null, isExpansionVip);
      final remaining = sub.yearlyPayableTodayFor(
        isExpansionBranch: isExpansionVip,
      );
      title = '30-DAY UPGRADE CREDIT (${rem}D LEFT)';
      subtitle = 'Adjust ₹$credit paid — get full Year VIP for ₹$remaining';
      cta = 'Upgrade';
    } else if (phase == SubscriptionPhase.expiringSoon) {
      title = '${sub.planBadgeLabel} • ${daysLeft}D LEFT';
      subtitle = 'Renew early so remaining days stack seamlessly';
      cta = 'Renew';
    } else if (isExpansionVip) {
      title = 'CHAIN PARTNER VIP • ${daysLeft}D TRIAL LEFT';
      subtitle = 'Multi-Branch VIP Rate unlocked: ₹8,999/yr (₹3,000 Off)';
      cta = 'VIP Rate';
    } else {
      title = 'FREE TRIAL • ${daysLeft}D LEFT';
      subtitle = 'Yearly VIP ₹11,999 (₹0 Setup) or ₹1,299/mo + setup';
      cta = 'Plans';
    }

    return Material(
      color: isDanger
          ? p.danger.withValues(alpha: 0.08)
          : const Color(0xFFFFF8EB),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: tone.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isDanger
                    ? Icons.lock_clock_rounded
                    : Icons.workspace_premium_rounded,
                color: tone,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tone,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tone,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '$cta →',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
