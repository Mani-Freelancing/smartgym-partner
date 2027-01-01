import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/partner_role.dart';
import '../../shared_bloc/smart_gym_bloc.dart';
import '../../shared_bloc/smart_gym_event.dart';
import '../../shared_bloc/smart_gym_state.dart';
import 'auth/partner_login_screen.dart';
import 'auth/partner_onboarding_screen.dart';
import 'owner/owner_delete_branch_dialog.dart';
import 'owner/owner_drawer.dart';
import 'owner/owner_gym_settings_sheet.dart';
import 'owner/owner_shell_screen.dart';
import 'owner/owner_team_qr_sheet.dart';
import 'trainer/screens/trainer_profile_screen.dart';
import 'trainer/trainer_shell_screen.dart';

class PartnerAppRoot extends StatefulWidget {
  const PartnerAppRoot({super.key});

  @override
  State<PartnerAppRoot> createState() => _PartnerAppRootState();
}

class _PartnerAppRootState extends State<PartnerAppRoot>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _headerCollapseCtrl;
  Timer? _midnightTimer;
  int _ownerTabIndex = 0;
  int _trainerTabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _headerCollapseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _scheduleMidnightRefresh();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 2);
    final delay = nextMidnight.difference(now);
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      context.read<SmartGymBloc>().add(const RefreshGymDataEvent());
      _scheduleMidnightRefresh();
    });
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _headerCollapseCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed && mounted) {
      final bloc = context.read<SmartGymBloc>();
      if (bloc.state.isPartnerLoggedIn && !bloc.state.needsOnboarding) {
        bloc.add(const RefreshGymDataEvent());
      }
      _scheduleMidnightRefresh();
    }
  }

  void _handleOwnerTabChanged(int tab) {
    _ownerTabIndex = tab;
    if (tab != 1 && _headerCollapseCtrl.value > 0.0) {
      _headerCollapseCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
    }
  }

  void _handleMembersHeaderCollapse(double progress) {
    if (_ownerTabIndex != 1) return;
    final clamped = progress.clamp(0.0, 1.0);
    if (_headerCollapseCtrl.value != clamped) {
      _headerCollapseCtrl.value = clamped;
    }
  }

  void _showBranchSwitcherSheet(BuildContext context, SmartGymState state) {
    HapticFeedback.selectionClick();
    final bloc = context.read<SmartGymBloc>();
    const p = AppPalette.light;
    final maxSheetHeight = MediaQuery.of(context).size.height * 0.74;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.bg,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => BlocProvider.value(
        value: bloc,
        child: BlocBuilder<SmartGymBloc, SmartGymState>(
          builder: (sheetCtx, liveState) => Theme(
            data: AppTheme.lightTheme,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxSheetHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: p.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFF4D9), Color(0xFFFDE4B0)],
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: p.gold.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Icon(
                              Icons.storefront_rounded,
                              color: p.gold,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Switch Gym Branch',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                Text(
                                  '${liveState.gyms.length} ${liveState.gyms.length == 1 ? 'location' : 'locations'} linked to your Owner account',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => Navigator.of(sheetCtx).pop(),
                            icon: Icon(
                              Icons.close_rounded,
                              color: p.textMuted,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: liveState.gyms.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (ctx, index) {
                            final g = liveState.gyms[index];
                            final selected =
                                index == liveState.selectedGymIndex;
                            final liveFloor = g.activeCrowdForDate();
                            return Material(
                              color:
                                  selected ? const Color(0xFFFFFBF2) : p.card,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.of(sheetCtx).pop();
                                  if (!selected) {
                                    bloc.add(SelectGymTenantEvent(index));
                                  }
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: selected ? p.gold : p.border,
                                      width: selected ? 1.8 : 1.0,
                                    ),
                                    boxShadow: selected ? p.cardShadow : null,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: 7,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      g.name,
                                                      style: TextStyle(
                                                        color: p.textPrimary,
                                                        fontSize: 15.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                      ),
                                                    ),
                                                    if (selected)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 7,
                                                          vertical: 2.5,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: p.gold,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                        ),
                                                        child: const Text(
                                                          'ACTIVE',
                                                          style: TextStyle(
                                                            color: Colors.white,
                                                            fontSize: 9,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            letterSpacing: 0.6,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                if (g.area
                                                    .trim()
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 3),
                                                  Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .location_on_outlined,
                                                        size: 13.5,
                                                        color: p.gold,
                                                      ),
                                                      const SizedBox(width: 3),
                                                      Expanded(
                                                        child: Text(
                                                          _titleCase(g.area),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color:
                                                                p.textSecondary,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (liveState.gyms.length > 1) ...[
                                            const SizedBox(width: 4),
                                            InkWell(
                                              key: ValueKey(
                                                'switcher_delete_branch_${g.id}',
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              onTap: () =>
                                                  showOwnerDeleteBranchDialog(
                                                sheetCtx,
                                                targetGym: g,
                                                blocOverride: bloc,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(4),
                                                child: Icon(
                                                  Icons.delete_outline_rounded,
                                                  color: p.textMuted,
                                                  size: 18.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(width: 6),
                                          Icon(
                                            selected
                                                ? Icons.check_circle_rounded
                                                : Icons
                                                    .radio_button_unchecked_rounded,
                                            color:
                                                selected ? p.gold : p.textMuted,
                                            size: 21,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 7,
                                        runSpacing: 6,
                                        children: [
                                          _BranchMetaPill(
                                            icon: Icons.sensors_rounded,
                                            label:
                                                '$liveFloor/${g.maxCapacity} Floor',
                                            color: p.accent,
                                            p: p,
                                          ),
                                          _BranchMetaPill(
                                            icon: Icons.people_outline_rounded,
                                            label: g.gymAudience,
                                            color: p.textSecondary,
                                            p: p,
                                          ),
                                          _BranchMetaPill(
                                            icon: Icons.schedule_rounded,
                                            label: g.gymTimings,
                                            color: p.textSecondary,
                                            p: p,
                                          ),
                                          _BranchMetaPill(
                                            icon: Icons.payments_outlined,
                                            label: '₹${g.monthlyFee}/mo',
                                            color: p.textSecondary,
                                            p: p,
                                          ),
                                          _BranchMetaPill(
                                            icon:
                                                Icons.workspace_premium_rounded,
                                            label: g.subscription.isTrial &&
                                                    liveState
                                                        .isGymExpansionVip(g.id)
                                                ? 'VIP ₹8,999/yr'
                                                : g.subscription.planBadgeLabel,
                                            color: g.subscription.isTrial &&
                                                    liveState
                                                        .isGymExpansionVip(g.id)
                                                ? p.accent
                                                : p.gold,
                                            p: p,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      Material(
                        color: const Color(0xFFFFF8EB),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(sheetCtx).pop();
                            showOwnerGymSettingsSheet(
                              context,
                              bloc.state,
                              isCreatingNewBranch: true,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: p.gold.withValues(alpha: 0.45),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: p.gold.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.add_business_rounded,
                                    color: p.gold,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '+ Add New Branch',
                                        style: TextStyle(
                                          color: p.gold,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      Text(
                                        'Manage another studio or locality under one account',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 11.2,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 14,
                                  color: p.gold,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SmartGymBloc, SmartGymState>(
      builder: (context, state) {
        if (state.isAuthChecking) {
          return Theme(
            data: AppTheme.lightTheme,
            child: const Scaffold(
              backgroundColor: AppTheme.lightScaffoldBg,
              body: Center(
                child: CircularProgressIndicator(
                  color: AppTheme.lightOwnerGold,
                ),
              ),
            ),
          );
        }

        if (state.needsOnboarding) {
          return Theme(
            data: AppTheme.lightTheme,
            child: const PartnerOnboardingScreen(),
          );
        }

        if (!state.isPartnerLoggedIn) {
          return Theme(
            data: AppTheme.lightTheme,
            child: const PartnerLoginScreen(),
          );
        }

        final hasFirestore =
            context.read<SmartGymBloc>().firestoreService != null;
        if (hasFirestore && state.authenticatedRole == 'member') {
          const p = AppPalette.light;
          return Theme(
            data: AppTheme.lightTheme,
            child: Scaffold(
              backgroundColor: p.bg,
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: p.gold.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.badge_outlined,
                              color: p.gold,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Member Account Detected',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${state.authenticatedPhone} is registered as a Gym Member.\n\nPlease sign in with your Owner or Trainer mobile number to access the Partner App.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: p.gold,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                context
                                    .read<SmartGymBloc>()
                                    .add(const LogoutPartnerEvent());
                              },
                              child: const Text(
                                'Switch Mobile Number',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final isOwner = state.partnerRole == PartnerRole.owner;
        if (state.gyms.isEmpty) {
          return Theme(
            data: AppTheme.lightTheme,
            child: const Scaffold(
              backgroundColor: AppTheme.lightScaffoldBg,
              body: Center(
                child: CircularProgressIndicator(
                  color: AppTheme.lightOwnerGold,
                ),
              ),
            ),
          );
        }

        const p = AppPalette.light;
        final useUnifiedTrainerFloorHeader = !isOwner && _trainerTabIndex == 0;

        return Theme(
          data: AppTheme.lightTheme,
          child: Scaffold(
            backgroundColor: p.bg,
            drawer: isOwner ? const OwnerDrawer() : null,
            body: SafeArea(
              top: !useUnifiedTrainerFloorHeader,
              child: Column(
                children: [
                  if (!useUnifiedTrainerFloorHeader)
                    AnimatedBuilder(
                    animation: _headerCollapseCtrl,
                    builder: (context, child) {
                      final t = Curves.easeOutCubic.transform(
                        _headerCollapseCtrl.value,
                      );
                      return ClipRect(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          heightFactor: (1.0 - t).clamp(0.0, 1.0),
                          child: Opacity(
                            opacity: (1.0 - (t * 1.2)).clamp(0.0, 1.0),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: Row(
                      children: [
                        if (isOwner) ...[
                          // Golden Brand Crest / Menu Trigger (matches reference header)
                          Builder(
                            builder: (ctx) => GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                Scaffold.of(ctx).openDrawer();
                              },
                              child: Tooltip(
                                message: 'Owner Menu',
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFFFFF4D9),
                                        Color(0xFFFDE4B0),
                                      ],
                                    ),
                                    border: Border.all(
                                      color: p.gold.withValues(alpha: 0.45),
                                      width: 1.2,
                                    ),
                                    boxShadow: p.cardShadow,
                                  ),
                                  child: Icon(
                                    Icons.shield_rounded,
                                    color: p.gold,
                                    size: 21,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 11),
                        ] else ...[
                          Builder(
                            builder: (ctx) {
                              final rawName = state.loggedInTrainerName.trim();
                              final initial = rawName.isNotEmpty
                                  ? rawName[0].toUpperCase()
                                  : '';
                              final isOnDuty =
                                  state.loggedInTrainerProfile?.isOnDuty ??
                                      false;
                              return Tooltip(
                                message: 'My Profile',
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    key: const ValueKey(
                                        'trainer_top_profile_btn'),
                                    customBorder: const CircleBorder(),
                                    onTap: () =>
                                        TrainerProfileScreen.open(context),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: const LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: [
                                                Color(0xFFFFF4D9),
                                                Color(0xFFFDE4B0),
                                              ],
                                            ),
                                            border: Border.all(
                                              color:
                                                  p.gold.withValues(alpha: 0.4),
                                              width: 1.2,
                                            ),
                                            boxShadow: p.cardShadow,
                                          ),
                                          alignment: Alignment.center,
                                          child: initial.isNotEmpty
                                              ? Text(
                                                  initial,
                                                  style: TextStyle(
                                                    color: p.gold,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                )
                                              : Icon(
                                                  Icons.person_rounded,
                                                  color: p.gold,
                                                  size: 20,
                                                ),
                                        ),
                                        Positioned(
                                          right: 0,
                                          bottom: 0,
                                          child: Container(
                                            width: 11,
                                            height: 11,
                                            decoration: BoxDecoration(
                                              color: isOnDuty
                                                  ? p.accent
                                                  : p.textMuted
                                                      .withValues(alpha: 0.55),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: p.bg,
                                                width: 2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 11),
                        ],
                        Expanded(
                          child: isOwner
                              ? Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    key: const ValueKey(
                                      'owner_branch_dropdown',
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        _showBranchSwitcherSheet(context, state),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                        horizontal: 2,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  state.currentGym.name
                                                      .toUpperCase(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 15.5,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 0.4,
                                                    color: p.textPrimary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFFFF3D6),
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                  border: Border.all(
                                                    color: p.gold.withValues(
                                                      alpha: 0.38,
                                                    ),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    if (state.gyms.length >
                                                        1) ...[
                                                      Text(
                                                        '${state.gyms.length}',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: p.gold,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 1),
                                                    ],
                                                    Icon(
                                                      Icons
                                                          .keyboard_arrow_down_rounded,
                                                      color: p.gold,
                                                      size: 15,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.location_on_rounded,
                                                size: 12,
                                                color: p.gold,
                                              ),
                                              const SizedBox(width: 3),
                                              Expanded(
                                                child: Text(
                                                  state.currentGym.area
                                                          .trim()
                                                          .isNotEmpty
                                                      ? 'Stronger Together • ${_titleCase(state.currentGym.area)}'
                                                      : 'Stronger Together',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: p.textSecondary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (state.gyms.length <= 1)
                                      Text(
                                        _titleCase(state.currentGym.name),
                                        key: const ValueKey(
                                            'trainer_static_gym_title'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.4,
                                          height: 1.15,
                                          color: p.textPrimary,
                                        ),
                                      )
                                    else
                                      DropdownButtonHideUnderline(
                                        child: DropdownButton<int>(
                                          value: state.selectedGymIndex,
                                          isDense: true,
                                          isExpanded: true,
                                          dropdownColor: p.card,
                                          icon: Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            color: p.textSecondary,
                                            size: 20,
                                          ),
                                          items: List.generate(
                                              state.gyms.length, (index) {
                                            final g = state.gyms[index];
                                            final areaLabel =
                                                g.area.trim().isNotEmpty
                                                    ? ' · ${_titleCase(g.area)}'
                                                    : '';
                                            return DropdownMenuItem<int>(
                                              value: index,
                                              child: Text(
                                                '${_titleCase(g.name)}$areaLabel',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 16.5,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.3,
                                                  color: p.textPrimary,
                                                ),
                                              ),
                                            );
                                          }),
                                          onChanged: (idx) {
                                            if (idx != null) {
                                              HapticFeedback.selectionClick();
                                              context.read<SmartGymBloc>().add(
                                                  SelectGymTenantEvent(idx));
                                            }
                                          },
                                        ),
                                      ),
                                    if (state.currentGym.area
                                        .trim()
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.location_on_rounded,
                                            size: 12,
                                            color: p.gold,
                                          ),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              _titleCase(state.currentGym.area),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: p.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                        if (isOwner) ...[
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Team & Gym QRs',
                            style: IconButton.styleFrom(
                              fixedSize: const Size(38, 38),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: p.card,
                              foregroundColor: p.gold,
                              side: BorderSide(color: p.border),
                              shape: const CircleBorder(),
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: p.card,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(24),
                                  ),
                                ),
                                builder: (_) => BlocProvider.value(
                                  value: context.read<SmartGymBloc>(),
                                  child: const OwnerTeamQrSheet(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ),
                  Expanded(
                    child: isOwner
                        ? OwnerShellScreen(
                            onTabChanged: _handleOwnerTabChanged,
                            onMembersHeaderCollapseChanged:
                                _handleMembersHeaderCollapse,
                          )
                        : TrainerShellScreen(
                            onTabChanged: (idx) {
                              if (_trainerTabIndex != idx) {
                                setState(() => _trainerTabIndex = idx);
                              }
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BranchMetaPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final AppPalette p;

  const _BranchMetaPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 10.8,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _titleCase(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return trimmed;
  return trimmed
      .split(RegExp(r'\s+'))
      .map(
        (w) => w.isEmpty
            ? w
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}',
      )
      .join(' ');
}
