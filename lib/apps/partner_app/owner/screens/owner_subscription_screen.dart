import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/services/razorpay_subscription_service.dart';
import '../../../../domain/models/gym_subscription.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';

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
  ///
  /// Viewing existing members, analytics, and pending dues is always allowed
  /// even when expired (Read-Only Mode). When locked past the 3-day grace
  /// period, this prompts the owner and opens [OwnerSubscriptionScreen].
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
  late String _selectedPlan;
  late final SubscriptionPaymentGateway _gateway;
  late final bool _ownsGateway;

  @override
  void initState() {
    super.initState();
    _selectedPlan = widget.initialPlan == 'monthly' ? 'monthly' : 'yearly';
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

  void _openCheckoutSheet(BuildContext context, GymSubscription sub) {
    HapticFeedback.mediumImpact();
    final p = AppPalette.light;
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final gym = bloc.state.currentGym;
    final ownerPhone = bloc.state.authenticatedPhone;
    final isYearly = _selectedPlan == 'yearly';
    final now = DateTime.now();

    final upgradeCredit = isYearly ? sub.upgradeCreditInr(now) : 0;
    final setupFeeApplied =
        (!isYearly && !sub.setupFeePaid) ? GymSubscription.setupFeeInr : 0;
    final totalPayable = isYearly
        ? sub.yearlyPayableTodayInr(now)
        : sub.monthlyPayableTodayInr;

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
                              isYearly
                                  ? 'Activate Yearly VIP Plan'
                                  : 'Activate Monthly Pro Plan',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              isYearly
                                  ? '365 days full access • ₹0 setup fee'
                                  : '30 days access • Auto-renews at ₹1,299/mo',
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
                        _CheckoutSummaryRow(
                          label: isYearly
                              ? 'Annual Partner Subscription (12 Months)'
                              : 'Monthly Partner Subscription (Month 1)',
                          value: _inr(
                            isYearly
                                ? GymSubscription.yearlyFeeInr
                                : GymSubscription.monthlyFeeInr,
                          ),
                          p: p,
                        ),
                        const SizedBox(height: 8),
                        _CheckoutSummaryRow(
                          label: 'One-Time Setup & Migration Fee',
                          value: isYearly
                              ? 'FREE (₹3,999 Waived)'
                              : setupFeeApplied > 0
                                  ? '+ ${_inr(setupFeeApplied)}'
                                  : '₹0 (Already Paid)',
                          valueColor:
                              isYearly || setupFeeApplied == 0 ? p.accent : null,
                          p: p,
                        ),
                        if (upgradeCredit > 0) ...[
                          const SizedBox(height: 8),
                          _CheckoutSummaryRow(
                            label: '30-Day Monthly Upgrade Credit',
                            value: '- ${_inr(upgradeCredit)}',
                            valueColor: p.accent,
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
                        Icon(
                          Icons.shield_rounded,
                          color: p.accent,
                          size: 18,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Secured by Razorpay • Pay via Google Pay, PhonePe, Paytm, Card or NetBanking for instant automatic activation.',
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
                              final outcome = await _gateway.startCheckout(
                                plan: _selectedPlan,
                                amountInr: totalPayable,
                                gymId: gym.id,
                                gymName: gym.name,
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
                              bloc.add(
                                ActivateGymSubscriptionEvent(
                                  plan: _selectedPlan,
                                  paymentMode: outcome.paymentModeLabel,
                                  paymentReference: outcome.paymentId,
                                ),
                              );
                              Navigator.of(sheetCtx).pop();
                              messenger.showSnackBar(
                                SnackBar(
                                  backgroundColor: p.accent,
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    isYearly
                                        ? 'Yearly VIP activated (${_inr(totalPayable)}) • Valid for 365 days!'
                                        : 'Monthly Pro activated (${_inr(totalPayable)}) • Valid for 30 days!',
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
              final gym = state.currentGym;
              final sub = gym.subscription;
              final now = DateTime.now();
              final phase = sub.phase(now);
              final daysLeft = sub.daysRemaining(now);
              final hasUpgradeCredit = sub.canClaimUpgradeCredit(now);
              final upgradeCreditInr = sub.upgradeCreditInr(now);
              final yearlyToday = sub.yearlyPayableTodayInr(now);
              final monthlyToday = sub.monthlyPayableTodayInr;
              final selectedTotal =
                  _selectedPlan == 'yearly' ? yearlyToday : monthlyToday;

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
                        gym.name,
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
                    // 1. Current Subscription Status Hero Card
                    _CurrentSubscriptionHero(
                      gymName: gym.name,
                      sub: sub,
                      phase: phase,
                      daysLeft: daysLeft,
                      formatInr: _inr,
                    ),
                    const SizedBox(height: 18),

                    if (phase == SubscriptionPhase.lockedReadOnly) ...[
                      Container(
                        padding: const EdgeInsets.all(13),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.lock_clock_rounded,
                              color: p.danger,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Read-Only Mode Active: Your member directory & pending dues are 100% safe to view. Renew below to unlock adding members, converting leads & renewals.',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12,
                                  height: 1.35,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    Text(
                      'CHOOSE YOUR PARTNER PLAN',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. YEARLY VIP CARD (Recommended Anchor)
                    _YearlyPlanCard(
                      key: const ValueKey('sub_plan_card_yearly'),
                      selected: _selectedPlan == 'yearly',
                      hasUpgradeCredit: hasUpgradeCredit,
                      upgradeCreditInr: upgradeCreditInr,
                      upgradeDaysLeft: sub.upgradeCreditDaysLeft(now),
                      payableTodayInr: yearlyToday,
                      formatInr: _inr,
                      p: p,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedPlan = 'yearly');
                      },
                    ),
                    const SizedBox(height: 12),

                    // 3. MONTHLY PRO CARD (₹1,299/mo + ₹3,999 One-Time Setup)
                    _MonthlyPlanCard(
                      key: const ValueKey('sub_plan_card_monthly'),
                      selected: _selectedPlan == 'monthly',
                      setupFeeAlreadyPaid: sub.setupFeePaid,
                      payableTodayInr: monthlyToday,
                      formatInr: _inr,
                      p: p,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedPlan = 'monthly');
                      },
                    ),
                    const SizedBox(height: 20),

                    // 4. What's Included in Setup & Partner OS
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: p.border),
                        boxShadow: p.cardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.workspace_premium_rounded,
                                color: p.gold,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Included in Setup & Partner OS',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _IncludedFeatureRow(
                            icon: Icons.document_scanner_rounded,
                            title: 'Register & Excel Data Migration',
                            subtitle:
                                'AI photo scan & CSV import of existing members',
                            p: p,
                          ),
                          _IncludedFeatureRow(
                            icon: Icons.qr_code_scanner_rounded,
                            title: 'Door Check-In QR & GPS Geo-Fence',
                            subtitle:
                                'Printable desk QR poster & live floor crowd tracking',
                            p: p,
                          ),
                          _IncludedFeatureRow(
                            icon: Icons.verified_rounded,
                            title: 'UPI Screenshot OCR Verification',
                            subtitle:
                                'Verified walk-in lead conversions, renewals & pending dues',
                            p: p,
                          ),
                          _IncludedFeatureRow(
                            icon: Icons.badge_rounded,
                            title: 'Unlimited Trainer Logins & PT Splits',
                            subtitle:
                                'Dedicated Trainer App, shift attendance & commission tracking',
                            isLast: true,
                            p: p,
                          ),
                        ],
                      ),
                    ),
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
                                _inr(selectedTotal),
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              Text(
                                _selectedPlan == 'yearly'
                                    ? (hasUpgradeCredit
                                        ? 'After ₹5,298 credit • Full Year VIP'
                                        : 'Yearly VIP • ₹0 Setup Fee')
                                    : (sub.setupFeePaid
                                        ? 'Monthly Renewal • 30 Days'
                                        : '₹1,299/mo + ₹3,999 Setup'),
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
                          onPressed: () => _openCheckoutSheet(context, sub),
                          child: Text(
                            _selectedPlan == 'yearly'
                                ? (hasUpgradeCredit
                                    ? 'UPGRADE • ${_inr(yearlyToday)}'
                                    : 'GET YEARLY VIP →')
                                : 'START MONTHLY →',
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

    final countLabel = daysLeft >= 0
        ? '${daysLeft}d left'
        : '${daysLeft.abs()}d overdue';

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
            alignment: WrapAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: badgeColor.withValues(alpha: 0.45),
                  ),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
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
          const SizedBox(height: 12),
          Text(
            sub.statusSummary(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub.isYearly
                ? 'One-Time Setup Fee: Waived (₹0)'
                : sub.setupFeePaid
                    ? 'One-Time Setup Fee: Paid • Auto-renews at ₹1,299/mo'
                    : 'Setup Fee ₹3,999 waived when you pick Yearly VIP',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.74),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (sub.lastPaidAmountInr > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    color: AppTheme.heroChampagneGold,
                    size: 15,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Last Paid: ${formatInr(sub.lastPaidAmountInr)}'
                      '${sub.lastPaymentMode.isNotEmpty ? ' • ${sub.lastPaymentMode}' : ''}'
                      '${sub.lastPaymentRef.isNotEmpty ? ' • #${sub.lastPaymentRef}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _YearlyPlanCard extends StatelessWidget {
  final bool selected;
  final bool hasUpgradeCredit;
  final int upgradeCreditInr;
  final int upgradeDaysLeft;
  final int payableTodayInr;
  final String Function(int) formatInr;
  final AppPalette p;
  final VoidCallback onTap;

  const _YearlyPlanCard({
    super.key,
    required this.selected,
    required this.hasUpgradeCredit,
    required this.upgradeCreditInr,
    required this.upgradeDaysLeft,
    required this.payableTodayInr,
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
          color: selected ? const Color(0xFFFFFBF2) : p.card,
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
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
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
                    'BEST VALUE • SAVE ₹7,588',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '₹0 SETUP FEE',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Yearly Partner VIP',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Just ₹999/month (₹33/day) • Full 12 Months',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? p.gold : p.textMuted,
                  size: 22,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  '₹14,999',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                Text(
                  '₹11,999',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '/ year',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: p.border),
              ),
              child: Column(
                children: [
                  _PlanDetailRow(
                    label: 'One-Time Setup & Migration',
                    value: 'FREE (₹3,999 Waived)',
                    valueColor: p.accent,
                    p: p,
                  ),
                  const SizedBox(height: 5),
                  _PlanDetailRow(
                    label: 'vs Monthly Year 1 (₹19,587)',
                    value: 'You Save ₹7,588 (39%)',
                    valueColor: p.gold,
                    p: p,
                  ),
                ],
              ),
            ),
            if (hasUpgradeCredit) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.accent.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: p.accent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '30-Day Upgrade Credit (${upgradeDaysLeft}d left): Your ${formatInr(upgradeCreditInr)} Monthly payment is deducted — pay just ${formatInr(payableTodayInr)} today!',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MonthlyPlanCard extends StatelessWidget {
  final bool selected;
  final bool setupFeeAlreadyPaid;
  final int payableTodayInr;
  final String Function(int) formatInr;
  final AppPalette p;
  final VoidCallback onTap;

  const _MonthlyPlanCard({
    super.key,
    required this.selected,
    required this.setupFeeAlreadyPaid,
    required this.payableTodayInr,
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
          color: selected ? const Color(0xFFFFFBF2) : p.card,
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Monthly Partner Plan',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        setupFeeAlreadyPaid
                            ? 'Flexible 30-day cycle • Setup fee already paid'
                            : '₹1,299/mo + ₹3,999 one-time gym setup fee',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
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
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  '₹1,299',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    setupFeeAlreadyPaid
                        ? '/ month'
                        : '/ month  + ₹3,999 one-time setup',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: p.bg,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: p.border),
              ),
              child: Column(
                children: [
                  _PlanDetailRow(
                    label: setupFeeAlreadyPaid
                        ? 'Payable Today (30 Days)'
                        : 'Day 1 Total (Month 1 + Setup)',
                    value: formatInr(payableTodayInr),
                    p: p,
                  ),
                  const SizedBox(height: 5),
                  _PlanDetailRow(
                    label: 'Month 2 Onwards',
                    value: '₹1,299 / month',
                    p: p,
                  ),
                  if (!setupFeeAlreadyPaid) ...[
                    const SizedBox(height: 5),
                    _PlanDetailRow(
                      label: '6-Month Cost on Monthly',
                      value: '₹11,793 (≈ Yearly ₹11,999)',
                      valueColor: p.amber,
                      p: p,
                    ),
                  ],
                ],
              ),
            ),
            if (!setupFeeAlreadyPaid) ...[
              const SizedBox(height: 9),
              Row(
                children: [
                  Icon(
                    Icons.autorenew_rounded,
                    size: 15,
                    color: p.gold,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '30-Day Upgrade Guarantee: Switch to Yearly within 30 days & adjust 100% of ₹5,298.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final AppPalette p;

  const _PlanDetailRow({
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
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? p.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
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

class _IncludedFeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isLast;
  final AppPalette p;

  const _IncludedFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.isLast = false,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: p.gold.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: p.gold, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
