import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/services/razorpay_subscription_service.dart';
import '../../../../domain/models/gym_subscription.dart';
import '../../../../domain/models/gym_tenant.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../owner_delete_branch_dialog.dart';
import '../owner_gym_settings_sheet.dart';

class _ComputedBranchQuote {
  final GymTenant gym;
  final String selectedPlan; // 'none' | 'monthly' | 'yearly'
  final bool isExtraBranchDiscounted;
  final bool flagshipIsYearly;
  final int yearlyPriceInr;
  final int monthlyPriceInr;
  final int monthlyBaseInr;
  final int setupFeeInr;
  final int upgradeCreditInr;

  const _ComputedBranchQuote({
    required this.gym,
    required this.selectedPlan,
    required this.isExtraBranchDiscounted,
    required this.flagshipIsYearly,
    required this.yearlyPriceInr,
    required this.monthlyPriceInr,
    required this.monthlyBaseInr,
    required this.setupFeeInr,
    required this.upgradeCreditInr,
  });

  int get selectedPayableInr {
    if (selectedPlan == 'yearly') return yearlyPriceInr;
    if (selectedPlan == 'monthly') return monthlyPriceInr;
    return 0;
  }
}

class OwnerSubscriptionScreen extends StatefulWidget {
  final String? initialPlan;
  final SubscriptionPaymentGateway? paymentGateway;

  @visibleForTesting
  static SubscriptionPaymentGateway Function()? gatewayOverrideForTesting;

  const OwnerSubscriptionScreen({
    super.key,
    this.initialPlan,
    this.paymentGateway,
  });

  static Future<void> open(
    BuildContext context, {
    String? initialPlan,
  }) {
    HapticFeedback.selectionClick();
    final bloc = context.read<SmartGymBloc>();
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: OwnerSubscriptionScreen(initialPlan: initialPlan),
        ),
      ),
    );
  }

  /// Checks whether write operations (adding/converting/renewing/importing)
  /// are allowed under the gym's current subscription.
  static bool guardWriteAccess(
    BuildContext context,
    SmartGymState state, {
    String actionLabel = 'add or update records',
  }) {
    final sub = state.currentGym.subscription;
    if (!sub.isReadOnlyLocked()) return true;

    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTheme.lightDanger,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Subscription expired (Read-Only Mode). Renew to $actionLabel.',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    open(context);
    return false;
  }

  @override
  State<OwnerSubscriptionScreen> createState() =>
      _OwnerSubscriptionScreenState();
}

class _OwnerSubscriptionScreenState extends State<OwnerSubscriptionScreen> {
  /// Single-branch plan choice (`'yearly'` | `'monthly'`).
  late String _singleBranchPlan;

  /// Multi-branch flexible choices: `gymId -> 'none' | 'monthly' | 'yearly'`.
  final Map<String, String> _multiPlanByGymId = {};

  /// Remembers the last chosen plan (`'yearly'` | `'monthly'`) when a branch
  /// checkbox is unchecked and re-checked.
  final Map<String, String> _lastPlanByGymId = {};

  late final SubscriptionPaymentGateway _gateway;
  late final bool _ownsGateway;

  @override
  void initState() {
    super.initState();
    _singleBranchPlan = widget.initialPlan == 'monthly' ? 'monthly' : 'yearly';
    if (widget.paymentGateway != null) {
      _gateway = widget.paymentGateway!;
      _ownsGateway = false;
    } else if (OwnerSubscriptionScreen.gatewayOverrideForTesting != null) {
      _gateway = OwnerSubscriptionScreen.gatewayOverrideForTesting!();
      _ownsGateway = true;
    } else {
      _gateway = RazorpaySubscriptionService();
      _ownsGateway = true;
    }

    final initialState = context.read<SmartGymBloc>().state;
    _syncDefaultMultiChoices(initialState);
  }

  void _syncDefaultMultiChoices(SmartGymState state) {
    final now = DateTime.now();
    for (var i = 0; i < state.gyms.length; i++) {
      final g = state.gyms[i];
      if (_multiPlanByGymId.containsKey(g.id)) continue;
      final sub = g.subscription;
      final alreadyActivePaid =
          !sub.isTrial && !sub.isReadOnlyLocked(now) && !sub.canClaimUpgradeCredit(now);
      if (alreadyActivePaid) {
        _multiPlanByGymId[g.id] = 'none';
      } else if (i == state.selectedGymIndex) {
        _multiPlanByGymId[g.id] = _singleBranchPlan;
      } else {
        _multiPlanByGymId[g.id] = 'none';
      }
    }
  }

  @override
  void dispose() {
    if (_ownsGateway) {
      _gateway.dispose();
    }
    super.dispose();
  }

  static String _inr(int amount) {
    final s = amount.abs().toString();
    if (s.length <= 3) return '₹$s';
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    return '₹${groups.join(',')},$last3';
  }

  /// Computes exact live quotes for every branch in [state.gyms].
  ///
  /// - If the owner already has an active paid branch, that branch is the
  ///   Flagship (`₹11,999/yr` or `₹1,299/mo`), and **all other branches** get
  ///   the Extra-Branch Discount (`₹8,999/yr` or `₹999/mo`).
  /// - If NO branch is paid yet, whichever branch is the **first selected**
  ///   branch in the cart acts as the 1st Branch (`₹11,999/yr` or `₹5,298`),
  ///   and any **2nd+ branch selected right alongside it** immediately gets
  ///   the Extra-Branch Discount (`₹8,999/yr` or `₹999/mo`) in the same order!
  List<_ComputedBranchQuote> _computeBranchQuotes(
    SmartGymState state,
    DateTime now,
  ) {
    _syncDefaultMultiChoices(state);
    final isSingle = state.gyms.length == 1;

    // Determine who the Flagship (1st) branch is:
    final existingPaidFlagship = state.flagshipPaidBranch(now);
    String? effectiveFlagshipId = existingPaidFlagship?.id;
    bool flagshipIsYearly = existingPaidFlagship?.subscription.isYearly ?? false;

    if (effectiveFlagshipId == null) {
      for (final g in state.gyms) {
        final choice =
            isSingle ? _singleBranchPlan : (_multiPlanByGymId[g.id] ?? 'none');
        if (choice == 'yearly' || choice == 'monthly') {
          effectiveFlagshipId = g.id;
          flagshipIsYearly = choice == 'yearly';
          break;
        }
      }
      // If user skipped all branches right now, treat index 0 as 1st branch
      effectiveFlagshipId ??= state.gyms.first.id;
    }

    final hasActiveOrSelectedPrimary = existingPaidFlagship != null ||
        state.gyms.any((g) {
          final c = isSingle
              ? _singleBranchPlan
              : (_multiPlanByGymId[g.id] ?? 'none');
          return g.id == effectiveFlagshipId && (c == 'yearly' || c == 'monthly');
        });

    return state.gyms.map((g) {
      final sub = g.subscription;
      final choice =
          isSingle ? _singleBranchPlan : (_multiPlanByGymId[g.id] ?? 'none');
      final isExtraDiscounted =
          hasActiveOrSelectedPrimary && g.id != effectiveFlagshipId;

      final credit = sub.upgradeCreditInr(now, isExtraDiscounted);
      final yearlyPrice = sub.yearlyPayableTodayFor(
        now: now,
        isExpansionBranch: isExtraDiscounted,
      );
      final monthlyBase = sub.effectiveMonthlyBaseInr(
        isExpansionBranch: isExtraDiscounted,
      );
      final setupFee = sub.effectiveSetupFeeInr(
        isExpansionBranch: isExtraDiscounted,
        flagshipIsYearly: flagshipIsYearly,
      );
      final monthlyPrice = monthlyBase + setupFee;

      return _ComputedBranchQuote(
        gym: g,
        selectedPlan: choice,
        isExtraBranchDiscounted: isExtraDiscounted,
        flagshipIsYearly: flagshipIsYearly,
        yearlyPriceInr: yearlyPrice,
        monthlyPriceInr: monthlyPrice,
        monthlyBaseInr: monthlyBase,
        setupFeeInr: setupFee,
        upgradeCreditInr: credit,
      );
    }).toList();
  }

  void _openCheckoutSheet(
    BuildContext context,
    SmartGymState state,
    List<_ComputedBranchQuote> selectedQuotes,
  ) {
    if (selectedQuotes.isEmpty) return;
    HapticFeedback.mediumImpact();
    const p = AppPalette.light;
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final ownerPhone = state.authenticatedPhone;
    final totalPayable = selectedQuotes.fold<int>(
      0,
      (sum, q) => sum + q.selectedPayableInr,
    );

    bool isProcessing = false;
    String? gatewayError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetCtx) => Theme(
        data: AppTheme.lightTheme,
        child: StatefulBuilder(
          builder: (sheetCtx, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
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
                          color: p.gold.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.verified_user_rounded,
                          color: p.gold,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              selectedQuotes.length == 1
                                  ? 'Confirm ${selectedQuotes.first.gym.name} Plan'
                                  : 'Confirm ${selectedQuotes.length} Gym Branches',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              'Instant activation after Razorpay payment',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < selectedQuotes.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _CheckoutSummaryRow(
                            label:
                                '${selectedQuotes[i].gym.name} • ${selectedQuotes[i].selectedPlan == 'yearly' ? 'Yearly (365d)' : 'Monthly (30d)'}'
                                '${selectedQuotes[i].isExtraBranchDiscounted ? ' [Extra Branch Off]' : ''}',
                            value: _inr(selectedQuotes[i].selectedPayableInr),
                            p: p,
                          ),
                        ],
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Divider(color: p.border, height: 1),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Total Payable Today',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _inr(totalPayable),
                              style: TextStyle(
                                color: p.gold,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.shield_rounded, color: p.accent, size: 18),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Secured by Razorpay • Google Pay, PhonePe, Paytm, Card or NetBanking.',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 11.5,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (gatewayError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: p.danger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: p.danger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        gatewayError!,
                        style: TextStyle(
                          color: p.danger,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      key: const ValueKey('sub_confirm_payment_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.goldButton,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: isProcessing
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              setSheetState(() {
                                isProcessing = true;
                                gatewayError = null;
                              });
                              final planSummary = selectedQuotes.length == 1
                                  ? selectedQuotes.first.selectedPlan
                                  : 'multi_${selectedQuotes.length}_branches';
                              final outcome = await _gateway.startCheckout(
                                plan: planSummary,
                                amountInr: totalPayable,
                                gymId: selectedQuotes.first.gym.id,
                                gymName: selectedQuotes
                                    .map((q) => q.gym.name)
                                    .join(', '),
                                ownerPhone: ownerPhone,
                              );
                              if (!sheetCtx.mounted) return;
                              if (!outcome.isSuccess) {
                                setSheetState(() {
                                  isProcessing = false;
                                  gatewayError = outcome.errorMessage ??
                                      'Payment was not completed.';
                                });
                                return;
                              }

                              if (selectedQuotes.length == 1 &&
                                  selectedQuotes.first.gym.id ==
                                      state.currentGym.id) {
                                bloc.add(
                                  ActivateGymSubscriptionEvent(
                                    plan: selectedQuotes.first.selectedPlan,
                                    paymentMode: outcome.paymentModeLabel,
                                    paymentReference: outcome.paymentId,
                                  ),
                                );
                              } else {
                                bloc.add(
                                  ActivateMultiBranchSubscriptionsEvent(
                                    planByGymId: {
                                      for (final q in selectedQuotes)
                                        q.gym.id: q.selectedPlan,
                                    },
                                    amountByGymId: {
                                      for (final q in selectedQuotes)
                                        q.gym.id: q.selectedPayableInr,
                                    },
                                    paymentMode: outcome.paymentModeLabel,
                                    paymentReference: outcome.paymentId,
                                  ),
                                );
                              }

                              Navigator.of(sheetCtx).pop();
                              messenger.showSnackBar(
                                SnackBar(
                                  backgroundColor: p.accent,
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    selectedQuotes.length == 1
                                        ? '${selectedQuotes.first.gym.name} activated (${_inr(totalPayable)})!'
                                        : '${selectedQuotes.length} branches activated (${_inr(totalPayable)})!',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              );
                            },
                      icon: isProcessing
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.lock_open_rounded, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isProcessing
                              ? 'OPENING RAZORPAY...'
                              : 'PAY ${_inr(totalPayable)} VIA RAZORPAY',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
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
              final now = DateTime.now();
              final isMultiBranch = state.gyms.length > 1;
              final quotes = _computeBranchQuotes(state, now);
              final selectedQuotes = quotes
                  .where(
                    (q) =>
                        q.selectedPlan == 'yearly' ||
                        q.selectedPlan == 'monthly',
                  )
                  .toList();
              final totalPayable = selectedQuotes.fold<int>(
                0,
                (sum, q) => sum + q.selectedPayableInr,
              );

              final currentQuote = quotes[state.selectedGymIndex.clamp(
                0,
                quotes.length - 1,
              )];
              final sub = state.currentGym.subscription;
              final phase = sub.phase(now);

              return Scaffold(
                backgroundColor: p.bg,
                appBar: AppBar(
                  backgroundColor: p.bg,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Subscription & Billing',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 17.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        isMultiBranch
                            ? '${state.gyms.length} Gym Branches • Flexible Billing'
                            : state.currentGym.name,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                body: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    if (phase == SubscriptionPhase.lockedReadOnly) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_clock_rounded,
                              color: p.danger,
                              size: 19,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Read-Only Mode: Viewing members is open. Renew below to unlock adding or updating records.',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (!isMultiBranch) ...[
                      // ================= SINGLE GYM VIEW (Super Clean 2 Cards) =================
                      _CurrentSubscriptionHero(
                        gymName: state.currentGym.name,
                        sub: sub,
                        phase: phase,
                        daysLeft: sub.daysRemaining(now),
                        formatInr: _inr,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'SELECT YOUR PLAN',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _SingleBranchYearlyCard(
                        key: const ValueKey('sub_plan_card_yearly'),
                        selected: _singleBranchPlan == 'yearly',
                        quote: currentQuote,
                        upgradeDaysLeft: sub.upgradeCreditDaysLeft(now),
                        formatInr: _inr,
                        p: p,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _singleBranchPlan = 'yearly');
                        },
                      ),
                      const SizedBox(height: 12),
                      _SingleBranchMonthlyCard(
                        key: const ValueKey('sub_plan_card_monthly'),
                        selected: _singleBranchPlan == 'monthly',
                        quote: currentQuote,
                        setupFeeAlreadyPaid: sub.setupFeePaid,
                        formatInr: _inr,
                        p: p,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _singleBranchPlan = 'monthly');
                        },
                      ),
                      const SizedBox(height: 14),
                      _AddAnotherBranchStrip(
                        p: p,
                        onTap: () => showOwnerGymSettingsSheet(
                          context,
                          state,
                          isCreatingNewBranch: true,
                        ),
                      ),
                    ] else ...[
                      // ================= MULTI-BRANCH FLEXIBLE VIEW =================
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8EB),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              color: p.gold,
                              size: 18,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Flexible Multi-Branch Selection',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _BulletPointRow(
                                    text:
                                        'Tick only the branches you want to activate today (1 or multiple).',
                                    p: p,
                                  ),
                                  const SizedBox(height: 4),
                                  _BulletPointRow(
                                    text:
                                        '1st Branch: ₹11,999/yr (₹0 setup) or ₹1,299/mo + ₹3,999 setup.',
                                    p: p,
                                  ),
                                  const SizedBox(height: 4),
                                  _BulletPointRow(
                                    text:
                                        'Every Extra Branch: ₹8,999/yr (Save ₹3,000) or ₹999/mo!',
                                    p: p,
                                    highlight: true,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      for (var i = 0; i < quotes.length; i++) ...[
                        _MultiBranchPlanSelectorCard(
                          key: ValueKey('branch_plan_card_${quotes[i].gym.id}'),
                          index: i,
                          quote: quotes[i],
                          formatInr: _inr,
                          p: p,
                          onToggleChecked: () {
                            HapticFeedback.selectionClick();
                            final gId = quotes[i].gym.id;
                            final cur = _multiPlanByGymId[gId] ?? 'none';
                            setState(() {
                              if (cur == 'yearly' || cur == 'monthly') {
                                _lastPlanByGymId[gId] = cur;
                                _multiPlanByGymId[gId] = 'none';
                              } else {
                                _multiPlanByGymId[gId] =
                                    _lastPlanByGymId[gId] ?? 'yearly';
                              }
                            });
                          },
                          onSelectPlan: (nextPlan) {
                            HapticFeedback.selectionClick();
                            final gId = quotes[i].gym.id;
                            setState(() {
                              _lastPlanByGymId[gId] = nextPlan;
                              _multiPlanByGymId[gId] = nextPlan;
                            });
                          },
                      
                          onDeleteBranch: quotes.length > 1 &&
                                  (quotes[i].gym.subscription.isTrial ||
                                      quotes[i]
                                              .gym
                                              .subscription
                                              .daysRemaining() <
                                          0)
                              ? () async {
                                  final target = quotes[i].gym;
                                  final deleted =
                                      await showOwnerDeleteBranchDialog(
                                    context,
                                    targetGym: target,
                                  );
                                  if (deleted && mounted) {
                                    setState(() {
                                      _multiPlanByGymId.remove(target.id);
                                      _lastPlanByGymId.remove(target.id);
                                    });
                                  }
                                }
                              : null,
                        ),
                        const SizedBox(height: 12),
                      ],

                      _AddAnotherBranchStrip(
                        p: p,
                        onTap: () => showOwnerGymSettingsSheet(
                          context,
                          state,
                          isCreatingNewBranch: true,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Live Bill Summary Card
                      Container(
                        key: const ValueKey('multi_branch_bill_summary'),
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: p.border),
                          boxShadow: p.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SELECTED BILL SUMMARY',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (selectedQuotes.isEmpty)
                              Text(
                                'No branch selected for payment today. All branches stay on their current Trial / Active status (₹0 today).',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else ...[
                              for (var i = 0;
                                  i < selectedQuotes.length;
                                  i++) ...[
                                if (i > 0) const SizedBox(height: 7),
                                _CheckoutSummaryRow(
                                  label:
                                      '${selectedQuotes[i].gym.name} (${selectedQuotes[i].selectedPlan == 'yearly' ? 'Yearly' : 'Monthly'}${selectedQuotes[i].isExtraBranchDiscounted ? ' • Extra Branch Rate' : ''})',
                                  value: _inr(
                                    selectedQuotes[i].selectedPayableInr,
                                  ),
                                  valueColor:
                                      selectedQuotes[i].isExtraBranchDiscounted
                                          ? p.accent
                                          : p.textPrimary,
                                  p: p,
                                ),
                              ],
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Divider(color: p.border, height: 1),
                              ),
                              _CheckoutSummaryRow(
                                label:
                                    'Total (${selectedQuotes.length} ${selectedQuotes.length == 1 ? 'Branch' : 'Branches'})',
                                value: _inr(totalPayable),
                                valueColor: p.gold,
                                p: p,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                bottomNavigationBar: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  decoration: BoxDecoration(
                    color: p.card,
                    border: Border(top: BorderSide(color: p.border)),
                    boxShadow: p.cardShadow,
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _inr(totalPayable),
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              Text(
                                selectedQuotes.isEmpty
                                    ? 'Select a plan on any branch above'
                                    : selectedQuotes.length == 1
                                        ? '${selectedQuotes.first.gym.name} • ${selectedQuotes.first.selectedPlan == 'yearly' ? 'Yearly' : 'Monthly'}'
                                        : '${selectedQuotes.length} Branches Selected',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          key: const ValueKey('sub_proceed_pay_btn'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: p.goldButton,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: selectedQuotes.isEmpty
                              ? null
                              : () => _openCheckoutSheet(
                                    context,
                                    state,
                                    selectedQuotes,
                                  ),
                          child: Text(
                            selectedQuotes.isEmpty
                                ? 'SELECT A PLAN'
                                : (!isMultiBranch &&
                                        currentQuote.upgradeCreditInr > 0 &&
                                        _singleBranchPlan == 'yearly')
                                    ? 'UPGRADE • ${_inr(totalPayable)}'
                                    : 'PROCEED • ${_inr(totalPayable)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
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
}

/// Clean per-branch card shown when the Owner has 2+ branches:
/// Checkbox `[✓]` to include/exclude from today's bill + 2 clean buttons `[ Monthly | Yearly ]`.
class _MultiBranchPlanSelectorCard extends StatelessWidget {
  final int index;
  final _ComputedBranchQuote quote;
  final String Function(int) formatInr;
  final AppPalette p;
  final VoidCallback onToggleChecked;
  final ValueChanged<String> onSelectPlan;
  final VoidCallback? onDeleteBranch;

  const _MultiBranchPlanSelectorCard({
    super.key,
    required this.index,
    required this.quote,
    required this.formatInr,
    required this.p,
    required this.onToggleChecked,
    required this.onSelectPlan,
    this.onDeleteBranch,
  });

  @override
  Widget build(BuildContext context) {
    final g = quote.gym;
    final sub = g.subscription;
    final daysLeft = sub.daysRemaining();
    final isPaidActive = !sub.isTrial && daysLeft >= 0;
    final hasSelection =
        quote.selectedPlan == 'yearly' || quote.selectedPlan == 'monthly';

    final statusColor = isPaidActive
        ? p.accent
        : daysLeft < 0
            ? p.danger
            : p.gold;
    final statusText = isPaidActive
        ? '${sub.planBadgeLabel} • ${daysLeft}d left'
        : daysLeft >= 0
            ? 'Free Trial • ${daysLeft}d left'
            : 'Expired';

    String footnote;
    if (quote.selectedPlan == 'yearly') {
      footnote = quote.upgradeCreditInr > 0
          ? '365 days • Includes ${formatInr(quote.upgradeCreditInr)} 30-day upgrade credit!'
          : quote.isExtraBranchDiscounted
              ? '365 days • Extra-Branch Discount (₹3,000 Off + ₹0 Setup)'
              : '365 days • ₹0 Setup Fee (₹3,999 Waived)';
    } else if (quote.selectedPlan == 'monthly') {
      footnote = quote.setupFeeInr == 0
          ? '30 days • ${formatInr(quote.monthlyBaseInr)}/mo • ₹0 Setup Fee'
          : '30 days • ${formatInr(quote.monthlyBaseInr)}/mo + ${formatInr(quote.setupFeeInr)} one-time setup';
    } else {
      footnote = isPaidActive
          ? 'Active till ${sub.formattedExpiryLabel()} — tick above only to renew early'
          : 'Unchecked — not included in today\'s payment';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasSelection ? const Color(0xFFFFFBF2) : p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasSelection ? p.gold : p.border,
          width: hasSelection ? 1.7 : 1.0,
        ),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  key: ValueKey('branch_${g.id}_checkbox'),
                  onTap: onToggleChecked,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          margin: const EdgeInsets.only(top: 1),
                          decoration: BoxDecoration(
                            color: hasSelection ? p.gold : p.bg,
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: hasSelection ? p.gold : p.border,
                              width: 1.6,
                            ),
                          ),
                          child: hasSelection
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${index + 1}. ${g.name}',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  if (quote.isExtraBranchDiscounted)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6.5,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.accent.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'EXTRA BRANCH OFF',
                                        style: TextStyle(
                                          color: p.accent,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (g.area.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  g.area,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (onDeleteBranch != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  key: ValueKey('billing_delete_branch_${g.id}'),
                  onTap: onDeleteBranch,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 17.5,
                      color: p.textMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // 2 Clean Option Buttons: [ Monthly ]  [ Yearly ]
          Row(
            children: [
              Expanded(
                child: _BranchOptionTile(
                  key: ValueKey('branch_${g.id}_opt_monthly'),
                  title: 'Monthly',
                  priceLabel: formatInr(quote.monthlyPriceInr),
                  subLabel: quote.setupFeeInr > 0
                      ? '${formatInr(quote.monthlyBaseInr)}/mo + setup'
                      : '${formatInr(quote.monthlyBaseInr)}/mo • ₹0 setup',
                  selected: quote.selectedPlan == 'monthly',
                  isHighlight: false,
                  p: p,
                  onTap: () => onSelectPlan('monthly'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _BranchOptionTile(
                  key: ValueKey('branch_${g.id}_opt_yearly'),
                  title: 'Yearly',
                  priceLabel: formatInr(quote.yearlyPriceInr),
                  subLabel: quote.isExtraBranchDiscounted
                      ? 'Save ₹3,000 • ₹0 setup'
                      : '₹0 setup • Best Value',
                  selected: quote.selectedPlan == 'yearly',
                  isHighlight: true,
                  p: p,
                  onTap: () => onSelectPlan('yearly'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            footnote,
            style: TextStyle(
              color: quote.isExtraBranchDiscounted && hasSelection
                  ? p.accent
                  : p.textSecondary,
              fontSize: 11.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BranchOptionTile extends StatelessWidget {
  final String title;
  final String priceLabel;
  final String? subLabel;
  final bool selected;
  final bool isHighlight;
  final AppPalette p;
  final VoidCallback onTap;

  const _BranchOptionTile({
    super.key,
    required this.title,
    required this.priceLabel,
    this.subLabel,
    required this.selected,
    required this.isHighlight,
    required this.p,
    required this.onTap,
  });

  static const Color _charcoalBorder = Color(0xFF374151);
  static const Color _slateFill = Color(0xFFF3F4F6);
  static const Color _champagneFill = Color(0xFFFFF6E5);

  @override
  Widget build(BuildContext context) {
    final activeBorderColor = isHighlight ? p.gold : _charcoalBorder;
    final selectedBg = isHighlight ? _champagneFill : _slateFill;
    final titleColor =
        selected ? (isHighlight ? p.gold : _charcoalBorder) : p.textSecondary;

    return Material(
      color: selected ? selectedBg : p.bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? activeBorderColor : p.border,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: TextStyle(
                          color: titleColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 4),
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: activeBorderColor,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  priceLabel,
                  maxLines: 1,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (subLabel != null) ...[
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    subLabel!,
                    maxLines: 1,
                    style: TextStyle(
                      color: selected ? p.textSecondary : p.textMuted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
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
}

class _CurrentSubscriptionHero extends StatelessWidget {
  final String gymName;
  final GymSubscription sub;
  final SubscriptionPhase phase;
  final int daysLeft;
  final String Function(int) formatInr;

  const _CurrentSubscriptionHero({
    required this.gymName,
    required this.sub,
    required this.phase,
    required this.daysLeft,
    required this.formatInr,
  });

  @override
  Widget build(BuildContext context) {
    final isAlert = phase == SubscriptionPhase.gracePeriod ||
        phase == SubscriptionPhase.lockedReadOnly;
    final badgeColor = isAlert
        ? const Color(0xFFFF6B6B)
        : phase == SubscriptionPhase.active
            ? const Color(0xFF34D399)
            : AppTheme.heroChampagneGold;

    final countLabel = daysLeft > 0
        ? '${daysLeft}d left'
        : daysLeft == 0
            ? (phase == SubscriptionPhase.trial ? 'Ends today' : 'Renews today')
            : '${daysLeft.abs()}d overdue';

    final String headline;
    switch (phase) {
      case SubscriptionPhase.trial:
      case SubscriptionPhase.active:
      case SubscriptionPhase.expiringSoon:
        headline = 'Valid till ${sub.formattedExpiryLabel()}';
      case SubscriptionPhase.gracePeriod:
        headline =
            '${sub.graceDaysRemaining()}d grace left before Read-Only Lock';
      case SubscriptionPhase.lockedReadOnly:
        headline = 'Read-Only Mode • Renew below to unlock actions';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.heroObsidianStart,
            AppTheme.heroObsidianMid,
            AppTheme.heroObsidianEnd,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  sub.planBadgeLabel,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  countLabel,
                  style: TextStyle(
                    color: isAlert ? const Color(0xFFFF8A8A) : Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            headline,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (phase == SubscriptionPhase.trial) ...[
            const SizedBox(height: 4),
            Text(
              'Full access unlocked • Pick a plan below anytime',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.74),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (sub.lastPaidAmountInr > 0) ...[
            const SizedBox(height: 9),
            Text(
              'Last Paid: ${formatInr(sub.lastPaidAmountInr)}'
              '${sub.lastPaymentRef.isNotEmpty ? ' • #${sub.lastPaymentRef}' : ''}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SingleBranchYearlyCard extends StatelessWidget {
  final bool selected;
  final _ComputedBranchQuote quote;
  final int upgradeDaysLeft;
  final String Function(int) formatInr;
  final AppPalette p;
  final VoidCallback onTap;

  const _SingleBranchYearlyCard({
    super.key,
    required this.selected,
    required this.quote,
    required this.upgradeDaysLeft,
    required this.formatInr,
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF6E5) : p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? p.gold : p.border,
            width: selected ? 2.0 : 1.1,
          ),
          boxShadow: p.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: p.gold,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Text(
                    'RECOMMENDED • ₹0 SETUP FEE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? p.gold : p.textMuted,
                  size: 22,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Yearly Partner VIP',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  '₹11,999',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '/ year  (₹999/mo • Save ₹7,588)',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (quote.upgradeCreditInr > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '30-Day Upgrade Credit (${upgradeDaysLeft}d left): ${formatInr(quote.upgradeCreditInr)} deducted → Pay just ${formatInr(quote.yearlyPriceInr)} today!',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SingleBranchMonthlyCard extends StatelessWidget {
  final bool selected;
  final _ComputedBranchQuote quote;
  final bool setupFeeAlreadyPaid;
  final String Function(int) formatInr;
  final AppPalette p;
  final VoidCallback onTap;

  const _SingleBranchMonthlyCard({
    super.key,
    required this.selected,
    required this.quote,
    required this.setupFeeAlreadyPaid,
    required this.formatInr,
    required this.p,
    required this.onTap,
  });

  static const Color _charcoalBorder = Color(0xFF374151);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF3F4F6) : p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? _charcoalBorder : p.border,
            width: selected ? 2.0 : 1.1,
          ),
          boxShadow: p.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Monthly Partner Plan',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? _charcoalBorder : p.textMuted,
                  size: 22,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  '₹1,299',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    setupFeeAlreadyPaid
                        ? '/ month'
                        : '/ month + ₹3,999 one-time setup (₹5,298 Day 1)',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (!setupFeeAlreadyPaid) ...[
              const SizedBox(height: 8),
              Text(
                '30-Day Upgrade Guarantee: Switch to Yearly within 30 days & adjust your full ₹5,298.',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddAnotherBranchStrip extends StatelessWidget {
  final AppPalette p;
  final VoidCallback onTap;

  const _AddAnotherBranchStrip({
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: p.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Icon(Icons.add_business_rounded, color: p.gold, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '+ Add Another Gym Branch',
                      style: TextStyle(
                        color: p.gold,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'Extra branches get ₹8,999/yr (Save ₹3,000) or ₹999/mo',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.textMuted, size: 19),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutSummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final AppPalette p;

  const _CheckoutSummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? p.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _BulletPointRow extends StatelessWidget {
  final String text;
  final AppPalette p;
  final bool highlight;

  const _BulletPointRow({
    required this.text,
    required this.p,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5.5),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: highlight ? p.accent : p.gold,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: highlight ? p.accent : p.textSecondary,
              fontSize: 11.4,
              height: 1.35,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
