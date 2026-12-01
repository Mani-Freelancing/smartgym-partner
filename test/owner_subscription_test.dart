import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/owner_shell_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_subscription_screen.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/data/services/razorpay_subscription_service.dart';
import 'package:flutter_demo_application/domain/models/gym_subscription.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';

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
  tearDown(() {
    OwnerSubscriptionScreen.gatewayOverrideForTesting = null;
  });

  test(
      'GymSubscription calculates Monthly + ₹3,999 setup, Yearly ₹11,999, 30-day upgrade credit, and 3-day grace lock',
      () {
    final now = DateTime(2026, 11, 30, 12);
    const trialSub = GymSubscription();

    expect(trialSub.isTrial, isTrue);
    expect(trialSub.monthlyPayableTodayInr, 5298); // 1299 + 3999
    expect(trialSub.yearlyPayableTodayInr(now), 11999);
    expect(GymSubscription.yearlyYearOneSavingsInr, 7588);
    expect(GymSubscription.monthlySixMonthTotalInr, 11793);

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

  testWidgets(
      'Razorpay automatic checkout activates Monthly (₹5,298), applies 30-day Upgrade Credit (₹6,701) to Yearly VIP, and rejects cancelled payments',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeGateway = _FakeRazorpayGateway(shouldSucceed: false);
    OwnerSubscriptionScreen.gatewayOverrideForTesting = () => fakeGateway;

    final bloc = SmartGymBloc(repository: GymRepository());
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

    // 2. Select Monthly Plan (₹1,299 + ₹3,999 setup = ₹5,298)
    final monthlyTitle = find.text('Monthly Partner Plan');
    await tester.scrollUntilVisible(
      monthlyTitle,
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(monthlyTitle);
    await tester.pumpAndSettle();
    expect(find.text('₹5,298'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('sub_proceed_pay_btn')));
    await tester.pumpAndSettle();

    // No manual UTR input box exists
    expect(find.byKey(const ValueKey('sub_payment_ref_input')), findsNothing);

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
    await tester.scrollUntilVisible(
      yearlyTitle,
      -160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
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
    await tester.ensureVisible(enrollBtn);
    await tester.tap(enrollBtn);
    await tester.pumpAndSettle();

    expect(find.text('Subscription & Billing'), findsOneWidget);
  });
}
