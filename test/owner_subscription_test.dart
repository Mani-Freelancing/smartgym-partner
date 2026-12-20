import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/owner_delete_branch_dialog.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/owner_shell_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_subscription_screen.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/data/services/razorpay_subscription_service.dart';
import 'package:flutter_demo_application/domain/models/gym_subscription.dart';
import 'package:flutter_demo_application/domain/models/gym_tenant.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SingleBranchGymRepository extends GymRepository {
  @override
  List<GymTenant> getInitialGyms() => [super.getInitialGyms().first];
}

class _FakeRazorpayGateway implements SubscriptionPaymentGateway {
  bool shouldSucceed;
  int callCount = 0;

  _FakeRazorpayGateway({this.shouldSucceed = true});

  @override
  Future<SubscriptionCheckoutOutcome> startCheckout({
    required String plan,
    required int amountInr,
    required String gymId,
    required String gymName,
    required String ownerPhone,
  }) async {
    callCount++;
    if (!shouldSucceed) {
      return const SubscriptionCheckoutOutcome.failure('Payment cancelled.');
    }
    return SubscriptionCheckoutOutcome.success(
      paymentId: 'pay_${plan}_$amountInr',
      paymentModeLabel: 'Razorpay',
    );
  }

  @override
  void dispose() {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    OwnerSubscriptionScreen.gatewayOverrideForTesting = null;
  });

  test(
      'GymSubscription calculates single & extra-branch rates, 30-day upgrade credit, and 3-day grace lock',
      () {
    final now = DateTime(2026, 11, 30, 12);
    const trialSub = GymSubscription();

    expect(trialSub.isTrial, isTrue);
    expect(trialSub.monthlyPayableTodayInr, 5298); // 1299 + 3999
    expect(trialSub.yearlyPayableTodayInr(now), 11999);
    expect(GymSubscription.yearlyYearOneSavingsInr, 7588);
    expect(GymSubscription.monthlySixMonthTotalInr, 11793);

    // Extra branch rates: ₹8,999/yr, ₹999/mo (+₹0 setup if flagship is yearly, +₹1,999 if monthly)
    expect(
      trialSub.yearlyPayableTodayFor(now: now, isExpansionBranch: true),
      8999,
    );
    expect(
      trialSub.monthlyPayableTodayFor(
        isExpansionBranch: true,
        flagshipIsYearly: true,
      ),
      999,
    );
    expect(
      trialSub.monthlyPayableTodayFor(
        isExpansionBranch: true,
        flagshipIsYearly: false,
      ),
      2998,
    );

    // Monthly subscriber on Day 10 gets full ₹5,298 credit -> pays ₹6,701 for Yearly
    final start = DateTime(2026, 11, 20, 10);
    final monthlyActive = GymSubscription(
      plan: 'monthly',
      startedAtMs: start.millisecondsSinceEpoch,
      expiresAtMs: start.add(const Duration(days: 30)).millisecondsSinceEpoch,
      setupFeePaid: true,
      lastPaidAmountInr: 5298,
    );
    expect(monthlyActive.canClaimUpgradeCredit(now), isTrue);
    expect(monthlyActive.yearlyPayableTodayInr(now), 6701);
    expect(
      monthlyActive.monthlyPayableTodayInr,
      1299,
    ); // setup never charged twice

    // 2 days overdue -> Grace Period (not locked yet)
    final graceSub = GymSubscription(
      plan: 'monthly',
      startedAtMs:
          now.subtract(const Duration(days: 32)).millisecondsSinceEpoch,
      expiresAtMs: now.subtract(const Duration(days: 2)).millisecondsSinceEpoch,
      setupFeePaid: true,
    );
    expect(graceSub.phase(now), SubscriptionPhase.gracePeriod);
    expect(graceSub.isReadOnlyLocked(now), isFalse);

    // 4 days overdue -> Read-Only Locked
    final expiredSub = GymSubscription(
      plan: 'monthly',
      startedAtMs:
          now.subtract(const Duration(days: 34)).millisecondsSinceEpoch,
      expiresAtMs: now.subtract(const Duration(days: 4)).millisecondsSinceEpoch,
      setupFeePaid: true,
    );
    expect(expiredSub.phase(now), SubscriptionPhase.lockedReadOnly);
    expect(expiredSub.isReadOnlyLocked(now), isTrue);
  });

  test(
      'Dynamic trial countdown reduces daily and RefreshGymDataEvent updates calendarDateKey with 0 members',
      () async {
    final day0 = DateTime(2026, 12, 1, 10, 30);
    final day0Trial = GymSubscription(
      plan: 'trial',
      startedAtMs: day0.millisecondsSinceEpoch,
      expiresAtMs: day0
          .add(const Duration(days: GymSubscription.trialDurationDays))
          .millisecondsSinceEpoch,
    );

    expect(day0Trial.daysRemaining(day0), 7);
    expect(day0Trial.phase(day0), SubscriptionPhase.trial);

    final day1 = day0.add(const Duration(days: 1));
    expect(day0Trial.daysRemaining(day1), 6);
    expect(day0Trial.phase(day1), SubscriptionPhase.trial);

    final day6 = day0.add(const Duration(days: 6));
    expect(day0Trial.daysRemaining(day6), 1);
    expect(day0Trial.phase(day6), SubscriptionPhase.trial);

    final day7 = day0.add(const Duration(days: 7));
    expect(day0Trial.daysRemaining(day7), 0);
    expect(day0Trial.phase(day7), SubscriptionPhase.trial);

    final day8 = day0.add(const Duration(days: 8));
    expect(day0Trial.daysRemaining(day8), -1);
    expect(day0Trial.phase(day8), SubscriptionPhase.gracePeriod);
    expect(day0Trial.isReadOnlyLocked(day8), isFalse);

    final day11 = day0.add(const Duration(days: 11));
    expect(day0Trial.daysRemaining(day11), -4);
    expect(day0Trial.phase(day11), SubscriptionPhase.lockedReadOnly);
    expect(day0Trial.isReadOnlyLocked(day11), isTrue);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(const SyncMembersEvent([]));
    bloc.add(const RefreshGymDataEvent());
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(bloc.state.members, isEmpty);
    expect(bloc.state.calendarDateKey, GymTenant.dateKeyFor());
  });

  testWidgets(
      'Single-Branch Owner sees clean 2-card view, activates Monthly (₹5,298), and upgrades with 30-day credit (₹6,701)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeGateway = _FakeRazorpayGateway(shouldSucceed: false);
    OwnerSubscriptionScreen.gatewayOverrideForTesting = () => fakeGateway;

    final bloc = SmartGymBloc(repository: _SingleBranchGymRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Free Trial banner is visible on Home
    final banner = find.byKey(const ValueKey('home_subscription_banner'));
    expect(banner, findsOneWidget);
    await tester.tap(banner);
    await tester.pumpAndSettle();

    expect(find.text('Subscription & Billing'), findsOneWidget);
    expect(find.text('FREE TRIAL'), findsOneWidget);
    expect(find.textContaining('Valid till '), findsOneWidget);
    expect(find.textContaining('left in Free Trial'), findsNothing);
    expect(find.text('Yearly Partner VIP'), findsOneWidget);
    expect(find.text('Monthly Partner Plan'), findsOneWidget);

    // 2. Select Monthly Plan (₹1,299 + ₹3,999 setup = ₹5,298)
    final monthlyTitle = find.text('Monthly Partner Plan');
    await tester.ensureVisible(monthlyTitle);
    await tester.tap(monthlyTitle);
    await tester.pumpAndSettle();
    expect(find.text('PROCEED • ₹5,298'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sub_proceed_pay_btn')));
    await tester.pumpAndSettle();

    // Cancelled Razorpay checkout does NOT activate subscription
    await tester.tap(find.byKey(const ValueKey('sub_confirm_payment_btn')));
    await tester.pumpAndSettle();
    expect(bloc.state.currentGym.subscription.plan, 'trial');
    expect(find.text('Payment cancelled.'), findsOneWidget);

    // Successful Razorpay checkout activates Monthly automatically with paymentId
    fakeGateway.shouldSucceed = true;
    await tester.tap(find.byKey(const ValueKey('sub_confirm_payment_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.currentGym.subscription.plan, 'monthly');
    expect(bloc.state.currentGym.subscription.setupFeePaid, isTrue);
    expect(bloc.state.currentGym.subscription.lastPaidAmountInr, 5298);
    expect(
      bloc.state.currentGym.subscription.lastPaymentRef,
      'pay_monthly_5298',
    );
    expect(bloc.state.currentGym.subscription.lastPaymentMode, 'Razorpay');

    // 3. Switch to Yearly Plan and verify 30-Day Upgrade Credit -> ₹6,701
    final yearlyTitle = find.text('Yearly Partner VIP');
    await tester.ensureVisible(yearlyTitle);
    await tester.tap(yearlyTitle);
    await tester.pumpAndSettle();
    expect(find.text('UPGRADE • ₹6,701'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sub_proceed_pay_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sub_confirm_payment_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.currentGym.subscription.plan, 'yearly');
    expect(bloc.state.currentGym.subscription.lastPaidAmountInr, 6701);
    expect(
      bloc.state.currentGym.subscription.lastPaymentRef,
      'pay_yearly_6701',
    );

    // 4. Return to Home -> Active Yearly hides the Home subscription banner cleanly
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home_subscription_banner')), findsNothing);
  });

  testWidgets(
      'Read-Only Lock allows viewing dashboard/members when expired past grace period, but redirects Enroll Member to Subscription screen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    final now = DateTime.now();
    final expiredGym = bloc.state.currentGym.copyWith(
      subscription: GymSubscription(
        plan: 'monthly',
        startedAtMs:
            now.subtract(const Duration(days: 40)).millisecondsSinceEpoch,
        expiresAtMs:
            now.subtract(const Duration(days: 5)).millisecondsSinceEpoch,
        setupFeePaid: true,
      ),
    );
    bloc.add(SyncGymTenantEvent(expiredGym));

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('READ-ONLY MODE'), findsOneWidget);

    // Tapping Enroll Member opens Subscription & Billing instead of OwnerAddMemberScreen
    final enrollBtn = find.byKey(const ValueKey('home_enroll_member_btn'));
    await tester.drag(find.byType(ListView).first, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tap(enrollBtn);
    await tester.pumpAndSettle();

    expect(find.text('Subscription & Billing'), findsOneWidget);
  });

  testWidgets(
      'Flexible Multi-Branch uses branch checkboxes + [Monthly | Yearly] (no Pay Later) for single or mixed checkout',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeGateway = _FakeRazorpayGateway(shouldSucceed: true);
    OwnerSubscriptionScreen.gatewayOverrideForTesting = () => fakeGateway;

    // Default GymRepository has 3 unpaid Free Trial branches
    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    final b0 = bloc.state.gyms[0];
    final b1 = bloc.state.gyms[1];
    final b2 = bloc.state.gyms[2];

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home_subscription_banner')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Flexible Multi-Branch Selection'),
      findsOneWidget,
    );
    expect(find.text('Pay Later'), findsNothing);

    // 1. Unchecking Branch 1 leaves 0 branches selected (no forced payment)
    await tester.tap(find.byKey(ValueKey('branch_${b0.id}_checkbox')));
    await tester.pumpAndSettle();
    expect(find.text('SELECT A PLAN'), findsOneWidget);

    // 2. Mix & Match: Branch 1 = Yearly (₹11,999) + Branch 2 = Monthly (₹999, setup waived!) + Branch 3 = Unchecked
    await tester.tap(find.byKey(ValueKey('branch_${b0.id}_opt_yearly')));
    await tester.pumpAndSettle();

    final b1MonthlyOpt = find.byKey(ValueKey('branch_${b1.id}_opt_monthly'));
    await tester.ensureVisible(b1MonthlyOpt);
    await tester.tap(b1MonthlyOpt);
    await tester.pumpAndSettle();

    expect(find.text('PROCEED • ₹12,998'), findsOneWidget);

    // Complete single combined Razorpay payment for ₹12,998
    await tester.tap(find.byKey(const ValueKey('sub_proceed_pay_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sub_confirm_payment_btn')));
    await tester.pumpAndSettle();

    // Branch 0 -> Yearly (₹11,999), Branch 1 -> Monthly (₹999), Branch 2 -> still Free Trial!
    expect(bloc.state.gyms[0].subscription.plan, 'yearly');
    expect(bloc.state.gyms[0].subscription.lastPaidAmountInr, 11999);
    expect(bloc.state.gyms[1].subscription.plan, 'monthly');
    expect(bloc.state.gyms[1].subscription.lastPaidAmountInr, 999);
    expect(bloc.state.gyms[2].id, b2.id);
    expect(bloc.state.gyms[2].subscription.plan, 'trial');
  });

  testWidgets(
      'Multi-Branch Extra-Branch rate unlocks ₹8,999/yr on Branch 2 when Branch 1 is already active',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeGateway = _FakeRazorpayGateway(shouldSucceed: true);
    OwnerSubscriptionScreen.gatewayOverrideForTesting = () => fakeGateway;

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    // 1. Activate Yearly VIP on Branch 0 (Flagship = ₹11,999)
    bloc.add(
      const ActivateGymSubscriptionEvent(
        plan: 'yearly',
        paymentMode: 'Razorpay',
        paymentReference: 'pay_flagship_11999',
      ),
    );

    // 2. Switch to Branch 1 (on Free Trial) -> qualifies for ₹8,999 Extra-Branch rate
    bloc.add(const SelectGymTenantEvent(1));

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(bloc.state.isCurrentGymExpansionVip(), isTrue);
    expect(find.textContaining('Free Trial'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('home_subscription_banner')));
    await tester.pumpAndSettle();

    // Branch 0 is Keep Active (₹0 today), Branch 1 is selected as Yearly at ₹8,999!
    expect(find.text('EXTRA BRANCH OFF'), findsWidgets);
    expect(find.text('PROCEED • ₹8,999'), findsOneWidget);

    // Pay via Razorpay on Branch 2 -> charges ₹8,999 (not ₹11,999)
    await tester.tap(find.byKey(const ValueKey('sub_proceed_pay_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sub_confirm_payment_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.currentGym.subscription.plan, 'yearly');
    expect(bloc.state.currentGym.subscription.lastPaidAmountInr, 8999);
    expect(
      bloc.state.currentGym.subscription.lastPaymentRef,
      'pay_yearly_8999',
    );

    // Flagship Branch 0 still remains the primary non-discounted branch
    expect(bloc.state.isGymExpansionVip(bloc.state.gyms.first.id), isFalse);
  });

  testWidgets(
      'Safe Branch Deletion enforces all 4 rules: blocks paid branch, 1-tap deletes empty trial branch, requires typing DELETE when members exist, and protects last remaining branch',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    // Activate Paid Yearly on Branch 2 (`primezone_ayyappa`) to test Rule 4 protection
    bloc.add(
      ActivateMultiBranchSubscriptionsEvent(
        planByGymId: {bloc.state.gyms[2].id: 'yearly'},
        amountByGymId: {bloc.state.gyms[2].id: 11999},
        paymentMode: 'Razorpay',
        paymentReference: 'pay_paid_branch',
      ),
    );

    late BuildContext hostContext;
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: Builder(
            builder: (ctx) {
              hostContext = ctx;
              return const OwnerSubscriptionScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final b0 = bloc.state.gyms[0]; // Current unpaid branch WITH seeded members
    final b1 = bloc.state.gyms[1]; // Extra unpaid branch WITH 0 loaded members
    final b2 = bloc.state.gyms[2]; // Active PAID branch

    // Rule 4: Active Paid Branch has NO delete button in Billing & dialog blocks deletion
    expect(find.byKey(ValueKey('billing_delete_branch_${b2.id}')), findsNothing);
    showOwnerDeleteBranchDialog(hostContext, targetGym: b2);
    await tester.pumpAndSettle();
    expect(find.text('Active Paid Plan Protected'), findsOneWidget);
    await tester.tap(find.text('GOT IT'));
    await tester.pumpAndSettle();
    expect(bloc.state.gyms.length, 3);

    // Rule 2: Empty unpaid extra branch (`b1`) deletes cleanly in 1 tap
    final b1DeleteBtn = find.byKey(ValueKey('billing_delete_branch_${b1.id}'));
    await tester.ensureVisible(b1DeleteBtn);
    await tester.tap(b1DeleteBtn);
    await tester.pumpAndSettle();
    expect(find.text('Delete ${b1.name}?'), findsOneWidget);
    expect(find.byKey(const ValueKey('delete_branch_confirm_input')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('confirm_delete_branch_btn')));
    await tester.pumpAndSettle();
    expect(bloc.state.gyms.length, 2);
    expect(bloc.state.gyms.any((g) => g.id == b1.id), isFalse);

    // Rule 3: Current unpaid branch (`b0`) WITH members requires typing DELETE
    final b0DeleteBtn = find.byKey(ValueKey('billing_delete_branch_${b0.id}'));
    await tester.drag(find.byType(ListView).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.tap(b0DeleteBtn);
    await tester.pumpAndSettle();

    final confirmBtnFinder =
        find.byKey(const ValueKey('confirm_delete_branch_btn'));
    expect(tester.widget<ElevatedButton>(confirmBtnFinder).onPressed, isNull);

    await tester.enterText(
      find.byKey(const ValueKey('delete_branch_confirm_input')),
      'DELETE',
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ElevatedButton>(confirmBtnFinder).onPressed,
      isNotNull,
    );

    await tester.tap(confirmBtnFinder);
    await tester.pumpAndSettle();
    expect(bloc.state.gyms.length, 1);
    expect(bloc.state.gyms.single.id, b2.id);

    // Rule 1: Only 1 branch left -> screen switches to Single-Branch view & DeleteGymBranchEvent is ignored
    bloc.add(DeleteGymBranchEvent(gymId: b2.id));
    await tester.pumpAndSettle();
    expect(bloc.state.gyms.length, 1);
  });
}
