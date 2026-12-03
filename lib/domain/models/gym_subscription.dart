import 'package:equatable/equatable.dart';
import 'gym_member.dart';

enum SubscriptionPhase {
  trial,
  active,
  expiringSoon,
  gracePeriod,
  lockedReadOnly,
}

/// SaaS subscription & billing state for a Gym Owner tenant.
///
/// Pricing structure:
/// - **Monthly Plan**: ₹1,299/month + ₹3,999 one-time setup fee (₹5,298 Day 1,
///   then ₹1,299/month; setup fee is never charged twice once [setupFeePaid]).
/// - **Yearly Plan**: ₹11,999/year (MRP ₹14,999) + ₹0 setup fee (₹999/month
///   effective, saving ₹7,588 in Year 1 vs Monthly).
/// - **30-Day Upgrade Bridge**: Monthly subscribers who upgrade to Yearly
///   within [upgradeCreditWindowDays] (30 days) get 100% credit of their Day-1
///   payment (₹5,298), paying only the remaining ₹6,701 for the full year.
class GymSubscription extends Equatable {
  static const int monthlyFeeInr = 1299;
  static const int setupFeeInr = 3999;
  static const int yearlyFeeInr = 11999;
  static const int yearlyMrpInr = 14999;

  /// Multi-Branch Expansion VIP rates (unlocked on 2nd+ branches once the
  /// owner has an active paid flagship branch).
  static const int expansionMonthlyFeeInr = 999;
  static const int expansionSetupFeeInr = 1999;
  static const int expansionYearlyFeeInr = 8999;
  static const int expansionYearlyEffectiveMonthlyInr = 749;
  static const int expansionYearlySavingsVsFlagshipInr =
      yearlyFeeInr - expansionYearlyFeeInr; // ₹3,000

  static const int trialDurationDays = 7;
  static const int graceDurationDays = 3;
  static const int upgradeCreditWindowDays = 30;

  /// Total Year 1 cost if staying on Monthly (`₹3,999 + 12 × ₹1,299 = ₹19,587`).
  static const int monthlyYearOneTotalInr = setupFeeInr + (monthlyFeeInr * 12);

  /// Total 6-month cost on Monthly (`₹3,999 + 6 × ₹1,299 = ₹11,793`).
  static const int monthlySixMonthTotalInr = setupFeeInr + (monthlyFeeInr * 6);

  /// Total Year 1 savings on Yearly vs Monthly (`₹19,587 - ₹11,999 = ₹7,588`).
  static const int yearlyYearOneSavingsInr =
      monthlyYearOneTotalInr - yearlyFeeInr;

  /// Effective monthly rate on Yearly (`₹11,999 / 12 ≈ ₹999`).
  static const int yearlyEffectiveMonthlyInr = 999;

  /// `'trial'` | `'monthly'` | `'yearly'`
  final String plan;
  final int startedAtMs;
  final int expiresAtMs;
  final bool setupFeePaid;
  final int lastPaidAmountInr;
  final String lastPaymentRef;
  final String lastPaymentMode;
  final String gstNumber;

  const GymSubscription({
    this.plan = 'trial',
    this.startedAtMs = 0,
    this.expiresAtMs = 0,
    this.setupFeePaid = false,
    this.lastPaidAmountInr = 0,
    this.lastPaymentRef = '',
    this.lastPaymentMode = '',
    this.gstNumber = '',
  });

  bool get isTrial => plan == 'trial';
  bool get isMonthly => plan == 'monthly';
  bool get isYearly => plan == 'yearly';

  DateTime effectiveStartDate([DateTime? now]) {
    if (startedAtMs > 0) {
      return DateTime.fromMillisecondsSinceEpoch(startedAtMs);
    }
    return now ?? DateTime.now();
  }

  DateTime effectiveExpiryDate([DateTime? now]) {
    if (expiresAtMs > 0) {
      return DateTime.fromMillisecondsSinceEpoch(expiresAtMs);
    }
    final base = effectiveStartDate(now);
    final defaultDays = isYearly
        ? 365
        : isMonthly
            ? 30
            : trialDurationDays;
    return base.add(Duration(days: defaultDays));
  }

  /// Dynamic calendar days remaining (`0` = expires today, negative = overdue).
  int daysRemaining([DateTime? now]) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final exp = effectiveExpiryDate(ref);
    final expDay = DateTime(exp.year, exp.month, exp.day);
    return expDay.difference(today).inDays;
  }

  ///Grace days left before Read-Only Lock (`1..3` during grace period, else `0`).
  int graceDaysRemaining([DateTime? now]) {
    final rem = daysRemaining(now);
    if (rem >= 0) return graceDurationDays;
    final left = graceDurationDays + rem;
    return left < 0 ? 0 : left;
  }

  SubscriptionPhase phase([DateTime? now]) {
    final rem = daysRemaining(now);
    if (rem < -graceDurationDays) {
      return SubscriptionPhase.lockedReadOnly;
    }
    if (rem < 0) {
      return SubscriptionPhase.gracePeriod;
    }
    if (isTrial) {
      return SubscriptionPhase.trial;
    }
    if (rem <= 5) {
      return SubscriptionPhase.expiringSoon;
    }
    return SubscriptionPhase.active;
  }

  bool isReadOnlyLocked([DateTime? now]) =>
      phase(now) == SubscriptionPhase.lockedReadOnly;

  /// Days elapsed since [startedAtMs].
  int daysSinceStart([DateTime? now]) {
    if (startedAtMs <= 0) return 0;
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final start = DateTime.fromMillisecondsSinceEpoch(startedAtMs);
    final startDay = DateTime(start.year, start.month, start.day);
    final diff = today.difference(startDay).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Whether a Monthly subscriber is within the 30-day upgrade credit window
  /// to credit their Day-1 payment (`₹5,298`) toward the Yearly plan (`₹11,999`).
  bool canClaimUpgradeCredit([DateTime? now]) {
    if (!isMonthly || !setupFeePaid || lastPaidAmountInr <= 0) return false;
    return daysSinceStart(now) <= upgradeCreditWindowDays &&
        daysRemaining(now) >= -graceDurationDays;
  }

  int upgradeCreditDaysLeft([DateTime? now]) {
    if (!canClaimUpgradeCredit(now)) return 0;
    return (upgradeCreditWindowDays - daysSinceStart(now))
        .clamp(0, upgradeCreditWindowDays);
  }

  int upgradeCreditInr([DateTime? now, bool isExpansionBranch = false]) {
    if (!canClaimUpgradeCredit(now)) return 0;
    final cap = effectiveYearlyBaseInr(isExpansionBranch: isExpansionBranch);
    return lastPaidAmountInr.clamp(0, cap);
  }

  int effectiveYearlyBaseInr({bool isExpansionBranch = false}) =>
      isExpansionBranch ? expansionYearlyFeeInr : yearlyFeeInr;

  int effectiveMonthlyBaseInr({bool isExpansionBranch = false}) =>
      isExpansionBranch ? expansionMonthlyFeeInr : monthlyFeeInr;

  int effectiveSetupFeeInr({
    bool isExpansionBranch = false,
    bool flagshipIsYearly = false,
  }) {
    if (setupFeePaid) return 0;
    if (isExpansionBranch && flagshipIsYearly) return 0;
    return isExpansionBranch ? expansionSetupFeeInr : setupFeeInr;
  }

  int monthlyPayableTodayFor({
    bool isExpansionBranch = false,
    bool flagshipIsYearly = false,
  }) =>
      effectiveMonthlyBaseInr(isExpansionBranch: isExpansionBranch) +
      effectiveSetupFeeInr(
        isExpansionBranch: isExpansionBranch,
        flagshipIsYearly: flagshipIsYearly,
      );

  int yearlyPayableTodayFor({
    DateTime? now,
    bool isExpansionBranch = false,
  }) {
    final base = effectiveYearlyBaseInr(isExpansionBranch: isExpansionBranch);
    final credit = upgradeCreditInr(now, isExpansionBranch);
    return (base - credit).clamp(0, base);
  }

  /// Amount payable today if selecting the Monthly plan (`₹5,298` first time,
  /// `₹1,299` once one-time setup fee is already paid).
  int get monthlyPayableTodayInr => monthlyPayableTodayFor();

  /// Amount payable today if selecting the Yearly plan (`₹11,999`, or `₹6,701`
  /// when upgrading from Monthly within 30 days).
  int yearlyPayableTodayInr([DateTime? now]) =>
      yearlyPayableTodayFor(now: now);

  String get planBadgeLabel {
    switch (plan) {
      case 'yearly':
        return 'ANNUAL VIP';
      case 'monthly':
        return 'MONTHLY PRO';
      default:
        return 'FREE TRIAL';
    }
  }

  String formattedExpiryLabel([DateTime? now]) =>
      GymMember.formatDateLabel(effectiveExpiryDate(now));

  String statusSummary([DateTime? now]) {
    final p = phase(now);
    final rem = daysRemaining(now);
    switch (p) {
      case SubscriptionPhase.trial:
        return rem == 0
            ? 'Trial ends today'
            : '$rem day${rem == 1 ? '' : 's'} left in Free Trial';
      case SubscriptionPhase.active:
      case SubscriptionPhase.expiringSoon:
        return rem == 0
            ? 'Renews today • ${formattedExpiryLabel(now)}'
            : '${rem}d left • Valid till ${formattedExpiryLabel(now)}';
      case SubscriptionPhase.gracePeriod:
        final g = graceDaysRemaining(now);
        return 'Overdue • ${g}d grace left before Read-Only Lock';
      case SubscriptionPhase.lockedReadOnly:
        return 'Expired • Read-Only Mode (Renew to unlock actions)';
    }
  }

  GymSubscription copyWith({
    String? plan,
    int? startedAtMs,
    int? expiresAtMs,
    bool? setupFeePaid,
    int? lastPaidAmountInr,
    String? lastPaymentRef,
    String? lastPaymentMode,
    String? gstNumber,
  }) {
    return GymSubscription(
      plan: plan ?? this.plan,
      startedAtMs: startedAtMs ?? this.startedAtMs,
      expiresAtMs: expiresAtMs ?? this.expiresAtMs,
      setupFeePaid: setupFeePaid ?? this.setupFeePaid,
      lastPaidAmountInr: lastPaidAmountInr ?? this.lastPaidAmountInr,
      lastPaymentRef: lastPaymentRef ?? this.lastPaymentRef,
      lastPaymentMode: lastPaymentMode ?? this.lastPaymentMode,
      gstNumber: gstNumber ?? this.gstNumber,
    );
  }

  @override
  List<Object?> get props => [
        plan,
        startedAtMs,
        expiresAtMs,
        setupFeePaid,
        lastPaidAmountInr,
        lastPaymentRef,
        lastPaymentMode,
        gstNumber,
      ];
}
