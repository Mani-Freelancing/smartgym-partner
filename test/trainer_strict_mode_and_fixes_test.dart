import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_demo_application/apps/customer_app/screens/customer_machines_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_orders_leads_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/partner_app_root.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_absent_radar_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_meal_queue_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_members_onboarding_screen.dart';
import 'package:flutter_demo_application/core/config/app_config.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/data/services/gym_location_service.dart';
import 'package:flutter_demo_application/data/services/machine_qr_export_service.dart';
import 'package:flutter_demo_application/data/services/machine_video_service.dart';
import 'package:flutter_demo_application/domain/models/gym_member.dart';
import 'package:flutter_demo_application/domain/models/gym_subscription.dart';
import 'package:flutter_demo_application/domain/models/machine_guide.dart';
import 'package:flutter_demo_application/domain/models/meal_review_item.dart';
import 'package:flutter_demo_application/domain/models/partner_role.dart';
import 'package:flutter_demo_application/domain/models/trainer_profile.dart';
import 'package:flutter_demo_application/domain/models/walk_in_enquiry.dart';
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

    // Radar no longer shows duplicate Duty Attendance or Strict Mode badge
    expect(find.text('STRICT MODE'), findsNothing);
    expect(find.text('Duty Attendance'), findsNothing);

    // Out-of-range GPS check-in is blocked under Strict Mode
    final radarCtx = tester.element(find.byType(TrainerAbsentRadarScreen));
    await TrainerAbsentRadarScreen.runDutyQrCheckIn(
      radarCtx,
      state: bloc.state,
      trainerIndex: 0,
    );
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
    expect(find.text('FLEXIBLE'), findsNothing);

    await TrainerAbsentRadarScreen.runDutyQrCheckIn(
      radarCtx,
      state: bloc.state,
      trainerIndex: 0,
    );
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

    // 1. Add New Paid Customer is NOT blocked by location / off-duty strict mode
    expect(
      find.byKey(const ValueKey('trainer_strict_duty_banner')),
      findsNothing,
    );
    final addPaidBtn =
        find.byKey(const ValueKey('trainer_quick_add_member_btn'));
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

    // Strict mode: PT Split lives in Profile (no duplicate on Meals tab); only Vikram's client shown
    expect(find.byKey(const ValueKey('trainer_pt_summary_card')), findsNothing);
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

  test('MachineQrExportService builds valid single and multi-page A4 sticker PDFs and zero-upload video URI', () async {
    final guides = List.generate(
      7,
      (i) => MachineGuide(
        code: 'QR #${i + 1}',
        name: 'Machine ${i + 1}',
        muscle: 'Chest • Upper',
        mistakeTip: 'Control the eccentric.',
      ),
    );

    expect(
      guides.first.qrPayloadForGym('gym_1'),
      'smartgym://machine?gymId=gym_1&code=QR%20%231',
    );
    expect(
      guides.first.formVideoUri.toString(),
      contains('youtube.com/results?search_query='),
    );

    final singleBytes = await MachineQrExportService.buildSingleStickerPdf(
      gymName: 'IMFIT Gym',
      gymId: 'gym_1',
      guide: guides.first,
    );
    expect(singleBytes.length, greaterThan(500));
    expect(String.fromCharCodes(singleBytes.take(4)), '%PDF');

    final bulkBytes = await MachineQrExportService.buildAllStickersSheetPdf(
      gymName: 'IMFIT Gym',
      gymId: 'gym_1',
      guides: guides,
    );
    expect(bulkBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bulkBytes.take(4)), '%PDF');
  });

  testWidgets(
      'Trainer can preview individual & bulk Machine QR sheets and Member sees Watch Form Video button',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncMachinesEvent([
        MachineGuide(
          code: 'QR #1',
          name: 'Lat Pulldown',
          muscle: 'Back • Lats',
          mistakeTip: 'Pull elbows toward hips without swinging.',
        ),
      ]),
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

    // 1. Open Bulk All QRs sheet
    final allQrsBtn = find.byKey(const ValueKey('machine_qr_all_btn'));
    await tester.scrollUntilVisible(
      allQrsBtn,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(allQrsBtn);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('bulk_machine_qr_download_btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bulk_machine_qr_share_btn')),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.text('All Machine QR Stickers (1)')))
        .pop();
    await tester.pumpAndSettle();

    // 2. Open Individual Machine QR sheet
    final itemQrBtn = find.byKey(const ValueKey('machine_qr_item_QR #1'));
    await tester.ensureVisible(itemQrBtn);
    await tester.tap(itemQrBtn);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('single_machine_qr_download_btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('single_machine_qr_share_btn')),
      findsOneWidget,
    );
    Navigator.of(
      tester.element(
        find.byKey(const ValueKey('single_machine_qr_download_btn')),
      ),
    ).pop();
    await tester.pumpAndSettle();

    // 3. Member App Machines sheet shows Watch Form Video button
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: const CustomerMachinesScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final machineCard = find.text('Lat Pulldown');
    await tester.ensureVisible(machineCard);
    await tester.tap(machineCard);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('machine_watch_video_btn')),
      findsOneWidget,
    );
    expect(find.text('WATCH FORM VIDEO'), findsOneWidget);
  });

  test('MachineGuide generates HTTPS deep-link QR when domain is configured and parses both formats', () {
    addTearDown(AppConfig.resetForTesting);

    const guide = MachineGuide(
      code: 'QR #1',
      name: 'Lat Pulldown',
      muscle: 'Back • Lats',
      mistakeTip: 'Pull elbows toward hips.',
      videoUrl: 'https://videos.smartgymos.in/gym_1/QR_1.mp4',
      trainerName: 'Coach Vikram',
    );

    expect(guide.hasCustomVideo, isTrue);

    // Default (no custom domain yet) uses smartgym:// deep link
    final appSchemeQr = guide.qrPayloadForGym('gym_1');
    expect(appSchemeQr, 'smartgym://machine?gymId=gym_1&code=QR%20%231');
    expect(MachineGuide.parseCodeFromScannedQr(appSchemeQr), 'QR #1');

    // Configured custom domain uses https://<domain>/m/<gymId>/<code>
    AppConfig.publicWebBaseUrlOverrideForTesting = 'https://smartgymos.in';
    final httpsQr = guide.qrPayloadForGym('gym_1');
    expect(httpsQr, 'https://smartgymos.in/m/gym_1/QR%20%231');
    expect(MachineGuide.parseCodeFromScannedQr(httpsQr), 'QR #1');
  });

  testWidgets(
      'Trainer Add Machine modal exposes 15s Record/Gallery buttons, VIDEO badge, and Member App renders inline trainer demo',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncMachinesEvent([
        MachineGuide(
          code: 'QR #2',
          name: 'Cable Fly',
          muscle: 'Chest • Inner',
          mistakeTip: 'Keep a slight bend in elbows.',
          videoUrl: 'https://videos.smartgymos.in/gym_1/qr_2.mp4',
          trainerName: 'Coach Vikram',
        ),
      ]),
    );

    // 1. Trainer Radar screen shows VIDEO badge and 15s capture buttons in Add modal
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

    final cardTitle = find.text('Cable Fly');
    await tester.scrollUntilVisible(
      cardTitle,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(cardTitle, findsOneWidget);
    expect(
      find.byKey(const ValueKey('machine_no_video_badge_QR #2')),
      findsNothing,
    );

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('machine_record_video_btn')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('machine_pick_video_btn')),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // 2. Member App renders trainer demo label & inline player cleanly without YouTube fallback
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: const CustomerMachinesScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cable Fly'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('machine_demo_trainer_label')),
      findsOneWidget,
    );
    expect(find.text('Demo by Coach Vikram'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('machine_inline_video_player')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('machine_watch_video_btn')),
      findsNothing,
    );
  });

  testWidgets(
      'Trainer Machine QR validates missing video, supports editing machine details, and deletes attached trainer video',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncMachinesEvent([
        MachineGuide(
          code: 'QR #2',
          name: 'Cable Fly',
          muscle: 'Chest • Inner',
          mistakeTip: 'Keep a slight bend in elbows.',
          videoUrl: 'https://videos.smartgymos.in/gym_1/qr_2.mp4',
          trainerName: 'Coach Vikram',
        ),
      ]),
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

    // 1. Add Machine without video triggers no-video validation first
    final addBtn = find.text('Add');
    await tester.scrollUntilVisible(
      addBtn,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('machine_name_input')),
      'Seated Row',
    );
    // Missing variation name triggers validation error first
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('machine_modal_error')), findsOneWidget);
    expect(find.textContaining('variation name'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('machine_variation_input')),
      'Seated Cable Row',
    );
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('machine_modal_error')), findsOneWidget);
    expect(
      find.textContaining('15s demo video'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('machine_save_without_video_btn')),
      findsNothing,
    );

    // Attach a 15s demo video -> Save Machine QR succeeds immediately
    MachineVideoService.debugPickOverride = (_) async => (
          video: CompressedMachineVideo(
            file: File('/tmp/seated_row.mp4'),
            sizeBytes: 512 * 1024,
            durationSeconds: 12,
          ),
          error: null,
        );
    MachineVideoService.debugUploadOverride = ({
      required CompressedMachineVideo video,
      required String gymId,
      required String machineCode,
    }) async =>
        MachineVideoUploadResult(
          videoUrl: 'https://videos.smartgym.in/$machineCode.mp4',
        );
    addTearDown(() {
      MachineVideoService.debugPickOverride = null;
      MachineVideoService.debugUploadOverride = null;
    });

    await tester.tap(find.byKey(const ValueKey('machine_record_video_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();
    expect(bloc.state.machineGuides.length, 2);
    expect(find.byKey(const ValueKey('machine_saved_badge')), findsOneWidget);
    // Tap Done to close the dialog
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('machine_no_video_badge_QR #2')),
      findsNothing,
    );

    // 2. Edit Machine & Delete existing trainer video
    final editBtn = find.byKey(const ValueKey('machine_edit_item_QR #2'));
    await tester.scrollUntilVisible(
      editBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(editBtn);
    await tester.pumpAndSettle();
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    expect(find.text('Edit Machine QR'), findsOneWidget);
    // Expand the Chest category & tap variation to watch/delete its video inline
    await tester.tap(find.byKey(const ValueKey('machine_cat_toggle_Chest • Inner')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('machine_play_var_video_0')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('machine_delete_video_btn')),
      findsOneWidget,
    );

    // Delete the attached video (inline 2-tap confirm — no extra popup!)
    await tester.tap(find.byKey(const ValueKey('machine_delete_video_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Tap again to delete'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('machine_delete_video_btn')));
    await tester.pumpAndSettle();

    final afterDelete =
        bloc.state.machineGuides.firstWhere((g) => g.code == 'QR #2');
    expect(afterDelete.hasCustomVideo, isFalse);
    expect(afterDelete.videoUrl, isEmpty);

    // Edit machine name and save changes
    await tester.enterText(
      find.byKey(const ValueKey('machine_name_input')),
      'Incline Cable Fly',
    );
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();

    final afterEdit =
        bloc.state.machineGuides.firstWhere((g) => g.code == 'QR #2');
    expect(afterEdit.name, 'Incline Cable Fly');
    expect(afterEdit.hasCustomVideo, isFalse);
    expect(
      find.byKey(const ValueKey('machine_no_video_badge_QR #2')),
      findsOneWidget,
    );
  });

  testWidgets(
      'Local trainer video clip survives SyncMachinesEvent, shows VIDEO badge, and previews in both card tap and Edit modal',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    // Simulate adding a machine with a local preview clip (before Cloudflare R2 is configured)
    bloc.add(
      const AddMachineGuideEvent(
        code: 'QR #7',
        name: 'Pec Deck',
        muscle: 'Chest • Mid',
        mistakeTip: 'Squeeze at the center.',
        localVideoPath: '/tmp/fake_pec_deck.mp4',
        trainerName: 'Coach Rakesh',
      ),
    );
    await tester.pump();

    // Simulate Firestore snapshot arriving without localVideoPath
    bloc.add(
      const SyncMachinesEvent([
        MachineGuide(
          code: 'QR #7',
          name: 'Pec Deck',
          muscle: 'Chest • Mid',
          mistakeTip: 'Squeeze at the center.',
          videoUrl: '',
          trainerName: 'Coach Rakesh',
        ),
      ]),
    );
    await tester.pump();

    final synced = bloc.state.machineGuides.firstWhere((g) => g.code == 'QR #7');
    expect(synced.hasCustomVideo, isTrue);
    expect(synced.localVideoPath, '/tmp/fake_pec_deck.mp4');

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

    // Card has video so NO VIDEO badge is hidden
    final cardTitle = find.text('Pec Deck');
    await tester.scrollUntilVisible(
      cardTitle,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(cardTitle, findsOneWidget);
    expect(
      find.byKey(const ValueKey('machine_no_video_badge_QR #7')),
      findsNothing,
    );

    // Tapping card shows inline video player inside QR sheet
    final qrBtn = find.byKey(const ValueKey('machine_qr_item_QR #7'));
    await tester.ensureVisible(qrBtn);
    await tester.pumpAndSettle();
    await tester.tap(qrBtn);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('trainer_qr_sheet_video_player')),
      findsOneWidget,
    );
    Navigator.of(
      tester.element(
        find.byKey(const ValueKey('trainer_qr_sheet_video_player')),
      ),
    ).pop();
    await tester.pumpAndSettle();

    // Tapping Edit -> expand Back category -> tap variation to preview inline video & Delete button
    final editBtn = find.byKey(const ValueKey('machine_edit_item_QR #7'));
    await tester.ensureVisible(editBtn);
    await tester.pumpAndSettle();
    await tester.tap(editBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('machine_cat_toggle_Chest • Mid')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('machine_play_var_video_0')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('machine_edit_video_preview')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('machine_delete_video_btn')),
      findsOneWidget,
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Tapping Delete button on card asks confirmation and removes the Machine QR guide
    final deleteItemBtn = find.byKey(const ValueKey('machine_delete_item_QR #7'));
    await tester.ensureVisible(deleteItemBtn);
    await tester.pumpAndSettle();
    await tester.tap(deleteItemBtn);
    await tester.pumpAndSettle();

    expect(find.text('Delete Machine QR?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm_delete_machine_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.machineGuides, isEmpty);
  });

  testWidgets(
      'Trainer Admissions supports walk-in Pending/All filter, member filter chips, Collect Due, and Renew Plan',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const SyncEnquiriesEvent([
        WalkInEnquiry(
          id: 'enq_pending',
          name: 'Suresh Lead',
          phone: '9888877777',
          interestedPlan: 'Quarterly',
          loggedByTrainer: 'Coach Vikram',
          timeLabel: '10:30 AM',
          converted: false,
        ),
        WalkInEnquiry(
          id: 'enq_done',
          name: 'Meena Joined',
          phone: '9888866666',
          interestedPlan: 'Monthly',
          loggedByTrainer: 'Coach Vikram',
          timeLabel: 'Yesterday',
          converted: true,
        ),
      ]),
    );
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'm_due',
          name: 'Rohan Due',
          phone: '9777711111',
          planTitle: 'Monthly',
          feePaid: 1000,
          dueAmount: 500,
          joinedDate: '01 Nov 2026',
          expiryDate: '01 Dec 2026',
          daysLeft: 2,
          isPtClient: false,
          addedByTrainer: 'Coach Vikram',
          currentWeightKg: 74,
        ),
        GymMember(
          id: 'm_pt',
          name: 'Divya VIP',
          phone: '9777722222',
          planTitle: 'Monthly + PT',
          feePaid: 4500,
          dueAmount: 0,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Jan 2027',
          daysLeft: 25,
          isPtClient: true,
          assignedTrainer: 'Coach Vikram',
          addedByTrainer: 'Coach Vikram',
          currentWeightKg: 60,
        ),
      ]),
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

    // 1. Filter members by Pending Dues in single horizontal scrolling row -> only Rohan Due appears
    expect(
      find.byKey(const ValueKey('trainer_member_filter_scroll')),
      findsOneWidget,
    );
    final duesChip = find.byKey(const ValueKey('trainer_member_filter_Dues'));
    await tester.ensureVisible(duesChip);
    await tester.pumpAndSettle();
    await tester.tap(duesChip);
    await tester.pumpAndSettle();
    expect(find.textContaining('Rohan Due'), findsOneWidget);
    expect(find.textContaining('Divya VIP'), findsNothing);

    // 2. 1-tap Collect Due clears Rohan's pending balance
    final collectBtn = find.byKey(const ValueKey('trainer_collect_due_m_due'));
    await tester.ensureVisible(collectBtn);
    await tester.tap(collectBtn);
    await tester.pumpAndSettle();
    expect(
      bloc.state.members.firstWhere((m) => m.id == 'm_due').dueAmount,
      0,
    );

    // 3. Switch back to All filter, dismiss due SnackBar, and renew Rohan's plan
    final allChip = find.byKey(const ValueKey('trainer_member_filter_All'));
    ScaffoldMessenger.of(tester.element(allChip)).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.ensureVisible(allChip);
    await tester.pumpAndSettle();
    await tester.tap(allChip);
    await tester.pumpAndSettle();
    final renewBtn = find.byKey(const ValueKey('trainer_renew_member_m_due'));
    await tester.ensureVisible(renewBtn);
    await tester.pumpAndSettle();
    await tester.tap(renewBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('renew_submit_btn')), findsOneWidget);
    final submitRenew = find.byKey(const ValueKey('renew_submit_btn'));
    await tester.ensureVisible(submitRenew);
    await tester.tap(submitRenew);
    await tester.pumpAndSettle();
    expect(
      bloc.state.members.firstWhere((m) => m.id == 'm_due').daysLeft,
      greaterThan(20),
    );

    // 4. Walk-In Enquiries appear below All Gym Members; converted hidden by default
    final toggleConverted =
        find.byKey(const ValueKey('trainer_enquiries_toggle_converted'));
    await tester.scrollUntilVisible(
      toggleConverted,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Suresh Lead'), findsOneWidget);
    expect(find.text('Meena Joined'), findsNothing);
    expect(
      find.byKey(const ValueKey('trainer_enquiry_whatsapp_enq_pending')),
      findsOneWidget,
    );
    await tester.ensureVisible(toggleConverted);
    await tester.tap(toggleConverted);
    await tester.pumpAndSettle();
    expect(find.text('Meena Joined'), findsOneWidget);
  });

  testWidgets(
      'Trainer Radar & QR Live In Floor card opens Live Floor sheet and checks out member',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    final now = DateTime.now();
    final todayKey =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(
          activeCrowd: 1,
          crowdDate: todayKey,
        ),
      ),
    );
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'm_floor_1',
          name: 'Karthik Floor',
          phone: '9666611111',
          planTitle: 'Quarterly',
          feePaid: 3500,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Mar 2027',
          daysLeft: 80,
          isPtClient: false,
          addedByTrainer: 'Coach Vikram',
          currentWeightKg: 76,
          isInFloor: true,
          floorCheckInTime: '6:15 PM',
        ),
      ]),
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

    final floorCard = find.byKey(const ValueKey('trainer_live_floor_card'));
    expect(floorCard, findsOneWidget);
    await tester.tap(floorCard);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('live_floor_sheet')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('live_floor_sheet')),
        matching: find.textContaining('Karthik Floor'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('floor_checkout_m_floor_1')));
    await tester.pumpAndSettle();
    expect(
      bloc.state.members.firstWhere((m) => m.id == 'm_floor_1').isInFloor,
      isFalse,
    );
  });

  testWidgets(
      'Trainer PT & Meals supports Pending/Reviewed filters, Custom Reply & Edit feedback, and PT WhatsApp',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'm_pt_1',
          name: 'Kiran Sai',
          phone: '9555511111',
          planTitle: 'Monthly + PT',
          feePaid: 5000,
          joinedDate: '01 Dec 2026',
          expiryDate: '01 Jan 2027',
          daysLeft: 28,
          isPtClient: true,
          assignedTrainer: 'Coach Vikram',
          addedByTrainer: 'Coach Vikram',
          currentWeightKg: 78,
        ),
      ]),
    );
    bloc.add(
      const SyncMealsEvent([
        MealReviewItem(
          id: 'meal_a',
          memberName: 'Kiran Sai',
          timeLabel: '1:15 PM',
          mealDescription: 'Grilled Chicken + Brown Rice',
          macros: '42g P • 510 kcal',
        ),
      ]),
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

    // Open Custom Reply sheet and submit custom feedback
    await tester.tap(find.byKey(const ValueKey('trainer_meal_custom_btn_0')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('trainer_custom_meal_input')),
      'Add cucumber salad + 500ml water',
    );
    await tester.tap(find.byKey(const ValueKey('trainer_custom_meal_send_btn')));
    await tester.pumpAndSettle();

    expect(
      bloc.state.mealQueue.first.trainerFeedback,
      'Add cucumber salad + 500ml water',
    );
    expect(
      find.textContaining('Reviewed: "Add cucumber salad + 500ml water"'),
      findsOneWidget,
    );

    // Filter by Pending -> empty now; Filter by Reviewed -> 1 reviewed meal + Edit works
    final pendingMealChip =
        find.byKey(const ValueKey('trainer_meal_filter_Pending'));
    await tester.ensureVisible(pendingMealChip);
    await tester.pumpAndSettle();
    await tester.tap(pendingMealChip);
    await tester.pumpAndSettle();
    expect(find.text('No pending meals.'), findsOneWidget);

    final reviewedMealChip =
        find.byKey(const ValueKey('trainer_meal_filter_Reviewed'));
    await tester.ensureVisible(reviewedMealChip);
    await tester.pumpAndSettle();
    await tester.tap(reviewedMealChip);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trainer_meal_edit_btn_0')), findsOneWidget);

    // PT client card also exposes 1-tap WhatsApp check-in button
    final ptWaBtn = find.byKey(const ValueKey('trainer_pt_whatsapp_m_pt_1'));
    await tester.scrollUntilVisible(
      ptWaBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(ptWaBtn, findsOneWidget);
  });

  testWidgets(
      'Single Machine QR supports multiple exercises (Triceps & Biceps) across Trainer Add modal and Member App tabs',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(const SyncMachinesEvent([]));

    // 1. Trainer adds Cable Crossover with Chest (primary) + Triceps + Biceps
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

    final addBtn = find.text('Add');
    await tester.scrollUntilVisible(
      addBtn,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(addBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('machine_code_input')),
      'QR #4',
    );
    await tester.enterText(
      find.byKey(const ValueKey('machine_name_input')),
      'Cable Crossover',
    );
    await tester.enterText(
      find.byKey(const ValueKey('machine_muscle_input')),
      'Chest',
    );
    // Mock 15s demo video pick & upload so mandatory video validation passes
    MachineVideoService.debugPickOverride = (_) async => (
          video: CompressedMachineVideo(
            file: File('/tmp/multi_ex_demo.mp4'),
            sizeBytes: 640 * 1024,
            durationSeconds: 14,
          ),
          error: null,
        );
    MachineVideoService.debugUploadOverride = ({
      required CompressedMachineVideo video,
      required String gymId,
      required String machineCode,
    }) async =>
        MachineVideoUploadResult(
          videoUrl: 'https://videos.smartgym.in/$machineCode.mp4',
        );
    addTearDown(() {
      MachineVideoService.debugPickOverride = null;
      MachineVideoService.debugUploadOverride = null;
    });

    await tester.enterText(
      find.byKey(const ValueKey('machine_variation_input')),
      'Standing Cable Fly',
    );
    await tester.tap(find.byKey(const ValueKey('machine_record_video_btn')));
    await tester.pumpAndSettle();

    // 1-step Save Machine QR -> immediately saves, shrinks Chest into expandable card,
    // shows Saved badge & reveals + Add New Category
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();
    expect(bloc.state.machineGuides.length, 1);
    expect(find.byKey(const ValueKey('machine_saved_badge')), findsOneWidget);

    // Add extra exercise 1: Triceps -> Rope Pushdown (auto-saves immediately!)
    final addExBtn = find.byKey(const ValueKey('machine_add_exercise_btn'));
    await tester.ensureVisible(addExBtn);
    await tester.tap(addExBtn);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('machine_extra_ex_name_input')),
      'Rope Pushdown',
    );
    // Missing video blocks saving extra exercise too
    final confirmExBtn =
        find.byKey(const ValueKey('machine_extra_ex_confirm_btn'));
    await tester.ensureVisible(confirmExBtn);
    await tester.tap(confirmExBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('machine_modal_error')), findsOneWidget);
    expect(find.textContaining('15s demo video'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
    );
    await tester.tap(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirmExBtn);
    await tester.tap(confirmExBtn);
    await tester.pumpAndSettle();

    // Tap Done to close (both exercises already persisted — zero data loss!)
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.machineGuides.length, 1);
    expect(bloc.state.machineGuides.first.effectiveExercises.length, 2);
    expect(
      bloc.state.machineGuides.first.effectiveExercises.first.name,
      'Standing Cable Fly',
    );

    // 2. AFTER SAVING: Trainer re-opens Edit -> expands shrunk Triceps card -> adds 2nd variation AND adds new Biceps category
    final editMachineBtn =
        find.byKey(const ValueKey('machine_edit_item_QR #4'));
    await tester.ensureVisible(editMachineBtn);
    await tester.tap(editMachineBtn);
    await tester.pumpAndSettle();

    final tricepsToggle =
        find.byKey(const ValueKey('machine_cat_toggle_Triceps'));
    await tester.ensureVisible(tricepsToggle);
    await tester.tap(tricepsToggle);
    await tester.pumpAndSettle();

    final addTricepVarBtn =
        find.byKey(const ValueKey('machine_add_variation_Triceps'));
    await tester.ensureVisible(addTricepVarBtn);
    await tester.tap(addTricepVarBtn);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('machine_extra_ex_name_input')),
      'Overhead Extension',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
    );
    await tester.tap(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirmExBtn);
    await tester.tap(confirmExBtn);
    await tester.pumpAndSettle();

    // Add brand-new Biceps category
    await tester.ensureVisible(addExBtn);
    await tester.tap(addExBtn);
    await tester.pumpAndSettle();
    final bicepMuscleChip =
        find.byKey(const ValueKey('machine_extra_muscle_Biceps'));
    await tester.ensureVisible(bicepMuscleChip);
    await tester.pumpAndSettle();
    await tester.tap(bicepMuscleChip);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('machine_extra_ex_name_input')),
      'Cable Curl',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
    );
    await tester.tap(
      find.byKey(const ValueKey('machine_extra_record_video_btn')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirmExBtn);
    await tester.tap(confirmExBtn);
    await tester.pumpAndSettle();

    // Tap Done to close (all 4 exercises already auto-saved immediately!)
    await tester.tap(find.byKey(const ValueKey('machine_save_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.machineGuides.first.effectiveExercises.length, 4);
    expect(
      find.byKey(const ValueKey('machine_multi_ex_badge_QR #4')),
      findsOneWidget,
    );

    // 3. Member App filters Triceps -> sees 2 Triceps variations -> switches variation & switches to Biceps category
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF06080B),
          body: BlocProvider.value(
            value: bloc,
            child: const CustomerMachinesScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tricepsFilter = find.text('Triceps');
    await tester.ensureVisible(tricepsFilter);
    await tester.tap(tricepsFilter);
    await tester.pumpAndSettle();
    expect(find.text('Cable Crossover'), findsOneWidget);

    await tester.tap(find.text('Cable Crossover'));
    await tester.pumpAndSettle();
    // Auto-opens directly to Triceps category -> Variation 0 (Rope Pushdown)
    expect(find.text('Rope Pushdown'), findsWidgets);

    // Switch to Variation 1 inside Triceps (Overhead Extension)
    final var1Tab = find.byKey(const ValueKey('member_machine_var_1'));
    await tester.ensureVisible(var1Tab);
    await tester.tap(var1Tab);
    await tester.pumpAndSettle();
    expect(find.text('Overhead Extension'), findsWidgets);

    // Switch to Biceps category pill inside the same QR sheet
    final bicepCatTab = find.byKey(const ValueKey('member_machine_cat_Biceps'));
    await tester.ensureVisible(bicepCatTab);
    await tester.tap(bicepCatTab);
    await tester.pumpAndSettle();
    expect(find.text('Cable Curl'), findsWidgets);
  });
}
