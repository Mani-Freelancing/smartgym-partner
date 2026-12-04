import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_orders_leads_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/partner_app_root.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_absent_radar_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_meal_queue_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_members_onboarding_screen.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/data/services/gym_location_service.dart';
import 'package:flutter_demo_application/domain/models/gym_member.dart';
import 'package:flutter_demo_application/domain/models/gym_subscription.dart';
import 'package:flutter_demo_application/domain/models/meal_review_item.dart';
import 'package:flutter_demo_application/domain/models/partner_role.dart';
import 'package:flutter_demo_application/domain/models/trainer_profile.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';

void main() {
  testWidgets(
      'Owner can toggle Strict Trainer Mode ON/OFF and it persists in gym state',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const LoginPartnerEvent(
        role: PartnerRole.owner,
        phone: '+919849012345',
      ),
    );

    expect(bloc.state.currentGym.strictTrainerMode, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const Scaffold(
            body: OwnerOrdersLeadsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('trainers_strict_mode_switch'));
    expect(toggle, findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(bloc.state.currentGym.strictTrainerMode, isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(bloc.state.currentGym.strictTrainerMode, isTrue);
  });

  testWidgets(
      'Trainer Duty QR prevents buddy punching and enforces GPS lock when Strict Mode is ON',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      () => TrainerAbsentRadarScreen.proximityVerifierForTesting = null,
    );

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const SyncTrainersEvent([
        TrainerProfile(
          id: 'tr_a',
          name: 'Coach Vikram',
          phone: '+919111111111',
          specialty: 'Strength',
          morningCheckInTime: 'Not Checked In',
          isOnDuty: false,
          commissionPercent: 40,
        ),
        TrainerProfile(
          id: 'tr_b',
          name: 'Coach Sameer',
          phone: '+919222222222',
          specialty: 'Mobility',
          morningCheckInTime: 'Not Checked In',
          isOnDuty: false,
          commissionPercent: 30,
        ),
      ]),
    );
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(
          latitude: 17.4485,
          longitude: 78.3908,
          requireGpsCheckIn: true,
          strictTrainerMode: true,
        ),
      ),
    );
    bloc.add(
      const LoginPartnerEvent(
        role: PartnerRole.trainer,
        phone: '+919111111111',
        trainerName: 'Coach Vikram',
      ),
    );

    TrainerAbsentRadarScreen.proximityVerifierForTesting = ({
      required double gymLat,
      required double gymLng,
      required int radiusMeters,
      required String gymName,
    }) async =>
        const GymProximityResult(
          allowed: false,
          distanceMeters: 850,
          message: 'You are 850m away from the gym.',
        );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: const TrainerAbsentRadarScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('STRICT MODE'), findsOneWidget);
    // Anti-buddy-punching: Scan button shown only for signed-in Coach Vikram
    expect(
      find.byKey(const ValueKey('trainer_scan_duty_btn_tr_a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('trainer_scan_duty_btn_tr_b')),
      findsNothing,
    );

    // Out-of-range GPS check-in is blocked under Strict Mode
    await tester.tap(find.byKey(const ValueKey('trainer_scan_duty_btn_tr_a')));
    await tester.pumpAndSettle();
    expect(find.text('You are 850m away from the gym.'), findsOneWidget);
    expect(bloc.state.trainers[0].isOnDuty, isFalse);

    // Switching to Flexible mode lifts GPS check-in block
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(strictTrainerMode: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('FLEXIBLE'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('trainer_scan_duty_btn_tr_a')));
    await tester.pumpAndSettle();
    expect(bloc.state.trainers[0].isOnDuty, isTrue);
  });

  testWidgets(
      'Trainer Admissions enforces Strict Mode on-duty check, Read-Only Subscription lock, Gender selection, and Search',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const SyncTrainersEvent([
        TrainerProfile(
          id: 'tr_a',
          name: 'Coach Vikram',
          phone: '+919111111111',
          specialty: 'Strength',
          morningCheckInTime: 'Not Checked In',
          isOnDuty: false,
          commissionPercent: 40,
        ),
      ]),
    );
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'm1',
          name: 'Aarav Mehta',
          gender: 'Male',
          phone: '+919000011111',
          planTitle: '1-Month Regular',
          feePaid: 1500,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Jan 2027',
          daysLeft: 29,
          isPtClient: false,
          addedByTrainer: 'Coach Vikram',
        ),
        GymMember(
          id: 'm2',
          name: 'Diya Nair',
          gender: 'Female',
          phone: '+919000022222',
          planTitle: '1-Month Regular',
          feePaid: 1500,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Jan 2027',
          daysLeft: 29,
          isPtClient: false,
          addedByTrainer: 'Coach Vikram',
        ),
      ]),
    );
    bloc.add(
      const LoginPartnerEvent(
        role: PartnerRole.trainer,
        phone: '+919111111111',
        trainerName: 'Coach Vikram',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: const TrainerMembersOnboardingScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Strict mode off-duty blocks + ADD NEW PAID CUSTOMER
    expect(
      find.byKey(const ValueKey('trainer_strict_duty_banner')),
      findsOneWidget,
    );
    await tester.tap(find.text('+ ADD NEW PAID CUSTOMER'));
    await tester.pumpAndSettle();
    expect(find.text('Enroll Paid Customer'), findsNothing);
    expect(
      find.text(
        'Strict Mode: Scan Duty QR inside the gym first before enrolling paid customers.',
      ),
      findsOneWidget,
    );

    // 2. Check in trainer -> unlocks enrollment with Gender selector
    bloc.add(const MarkTrainerDutyCheckInEvent(0));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('trainer_strict_duty_banner')),
      findsNothing,
    );

    final addPaidBtn = find.text('+ ADD NEW PAID CUSTOMER');
    await tester.ensureVisible(addPaidBtn);
    await tester.tap(addPaidBtn);
    await tester.pumpAndSettle();
    expect(find.text('Enroll Paid Customer'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('trainer_enroll_gender_Female')),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.text('Enroll Paid Customer'))).pop();
    await tester.pumpAndSettle();

    // 3. Member Search filters list cleanly
    final searchField =
        find.byKey(const ValueKey('trainer_member_search_input'));
    await tester.ensureVisible(searchField);
    await tester.enterText(searchField, 'Diya');
    await tester.pumpAndSettle();
    expect(find.textContaining('Diya Nair'), findsOneWidget);
    expect(find.textContaining('Aarav Mehta'), findsNothing);

    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();

    // 4. Read-Only Subscription lock blocks adding members
    final now = DateTime.now();
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(
          subscription: GymSubscription(
            plan: 'monthly',
            startedAtMs:
                now.subtract(const Duration(days: 40)).millisecondsSinceEpoch,
            expiresAtMs:
                now.subtract(const Duration(days: 5)).millisecondsSinceEpoch,
            setupFeePaid: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('trainer_readonly_sub_banner')),
      findsOneWidget,
    );
  });

  testWidgets(
      'TrainerMealQueueScreen shows My PT Split card, isolates clients in Strict Mode, and validates weight input',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const SyncTrainersEvent([
        TrainerProfile(
          id: 'tr_a',
          name: 'Coach Vikram',
          phone: '+919111111111',
          specialty: 'Strength',
          morningCheckInTime: '2026-12-03 • 06:00 AM',
          isOnDuty: true,
          commissionPercent: 40,
        ),
        TrainerProfile(
          id: 'tr_b',
          name: 'Coach Sameer',
          phone: '+919222222222',
          specialty: 'HIIT',
          morningCheckInTime: '2026-12-03 • 06:15 AM',
          isOnDuty: true,
          commissionPercent: 30,
        ),
      ]),
    );
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'pt_1',
          name: 'Kiran Sai',
          gender: 'Male',
          phone: '+919888811111',
          planTitle: 'PT VIP',
          feePaid: 6500,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Jan 2027',
          daysLeft: 29,
          isPtClient: true,
          assignedTrainer: 'Coach Vikram',
          addedByTrainer: 'Coach Vikram',
          currentWeightKg: 82.0,
        ),
        GymMember(
          id: 'pt_2',
          name: 'Neha Rao',
          gender: 'Female',
          phone: '+919888822222',
          planTitle: 'PT VIP',
          feePaid: 6500,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Jan 2027',
          daysLeft: 29,
          isPtClient: true,
          assignedTrainer: 'Coach Sameer',
          addedByTrainer: 'Coach Sameer',
          currentWeightKg: 64.0,
        ),
      ]),
    );
    bloc.add(
      const SyncMealsEvent([
        MealReviewItem(
          id: 'meal_1',
          memberName: 'Kiran Sai',
          timeLabel: '9:00 AM',
          mealDescription: '4 Eggs + Oats',
          macros: '32g P • 400 kcal',
        ),
        MealReviewItem(
          id: 'meal_2',
          memberName: 'Neha Rao',
          timeLabel: '9:15 AM',
          mealDescription: 'Paneer Bowl',
          macros: '28g P • 380 kcal',
        ),
      ]),
    );
    bloc.add(
      const LoginPartnerEvent(
        role: PartnerRole.trainer,
        phone: '+919111111111',
        trainerName: 'Coach Vikram',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: const TrainerMealQueueScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Strict mode shows PT summary + only Vikram's client (Kiran Sai)
    expect(find.byKey(const ValueKey('trainer_pt_summary_card')), findsOneWidget);
    expect(find.textContaining('1 Clients • 40% PT Split'), findsOneWidget);
    expect(find.byKey(const ValueKey('trainer_pt_strict_badge')), findsOneWidget);
    expect(find.textContaining('Kiran Sai'), findsWidgets);
    expect(find.textContaining('Neha Rao'), findsNothing);

    // Weight validation rejects invalid numbers (e.g. 5 kg)
    await tester.tap(find.text('Log Weight').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('trainer_weight_input')),
      '5',
    );
    await tester.tap(find.byKey(const ValueKey('trainer_save_weight_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trainer_weight_error')), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Flexible mode enables My PT vs All PT filter chips
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(strictTrainerMode: false),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trainer_pt_filter_all')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Neha Rao'), findsWidgets);
  });

  testWidgets(
      'Trainer header hides gym dropdown when assigned to a single gym',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        gyms: [bloc.state.currentGym],
        selectedGymIndex: 0,
      ),
    );
    bloc.add(
      const LoginPartnerEvent(
        role: PartnerRole.trainer,
        phone: '+919111111111',
        trainerName: 'Coach Vikram',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const PartnerAppRoot(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.byKey(const ValueKey('trainer_static_gym_title')),
      findsOneWidget,
    );
    expect(find.byType(DropdownButton<int>), findsNothing);
  });
}
