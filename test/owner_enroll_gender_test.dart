import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_demo_application/apps/customer_app/screens/customer_pass_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/auth/partner_onboarding_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/shared/gym_timings_selector.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/analytics/owner_analytics_engine.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/owner_add_member_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/owner_qr_poster_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/owner_shell_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_audit_log_screen.dart';
import 'package:flutter_demo_application/core/theme/app_theme.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/data/services/onboarding_draft_service.dart';
import 'package:flutter_demo_application/domain/models/gym_member.dart';
import 'package:flutter_demo_application/domain/models/gym_tenant.dart';
import 'package:flutter_demo_application/domain/models/trainer_profile.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('MemberGender and GymMember.respectfulName apply respectful titles', () {
    const maleMember = GymMember(
      id: 'm1',
      name: 'Rahul Sharma',
      gender: 'Male',
      phone: '+919849012345',
      planTitle: '1 Month Regular',
      feePaid: 1500,
      joinedDate: '24 Nov 2026',
      expiryDate: '24 Dec 2026',
      daysLeft: 30,
      isPtClient: false,
      addedByTrainer: 'Owner',
    );
    expect(maleMember.genderLabel, 'Male');
    expect(maleMember.honorific, 'Mr.');
    expect(maleMember.respectfulName, 'Mr. Rahul Sharma');

    const femaleMember = GymMember(
      id: 'm2',
      name: 'Sneha Reddy',
      gender: 'Female',
      phone: '+919849012346',
      planTitle: '1 Month Regular',
      feePaid: 1500,
      joinedDate: '24 Nov 2026',
      expiryDate: '24 Dec 2026',
      daysLeft: 30,
      isPtClient: false,
      addedByTrainer: 'Owner',
    );
    expect(femaleMember.genderLabel, 'Female');
    expect(femaleMember.honorific, 'Ms.');
    expect(femaleMember.respectfulName, 'Ms. Sneha Reddy');

    const transMember = GymMember(
      id: 'm3',
      name: 'Sam Nair',
      gender: 'trans',
      phone: '+919849012347',
      planTitle: '1 Month Regular',
      feePaid: 1500,
      joinedDate: '24 Nov 2026',
      expiryDate: '24 Dec 2026',
      daysLeft: 30,
      isPtClient: false,
      addedByTrainer: 'Owner',
    );
    expect(transMember.genderLabel, 'Transgender');
    expect(transMember.honorific, 'Mx.');
    expect(transMember.respectfulName, 'Mx. Sam Nair');

    const alreadyPrefixed = GymMember(
      id: 'm4',
      name: 'Mx. Sam Nair',
      gender: 'Transgender',
      phone: '+919849012348',
      planTitle: '1 Month Regular',
      feePaid: 1500,
      joinedDate: '24 Nov 2026',
      expiryDate: '24 Dec 2026',
      daysLeft: 30,
      isPtClient: false,
      addedByTrainer: 'Owner',
    );
    expect(alreadyPrefixed.respectfulName, 'Mx. Sam Nair');

    const legacyMember = GymMember(
      id: 'm5',
      name: 'Arjun',
      phone: '+919849012349',
      planTitle: '1 Month Regular',
      feePaid: 1500,
      joinedDate: '24 Nov 2026',
      expiryDate: '24 Dec 2026',
      daysLeft: 30,
      isPtClient: false,
      addedByTrainer: 'Owner',
    );
    expect(legacyMember.genderLabel, '');
    expect(legacyMember.respectfulName, 'Arjun');
  });

  testWidgets(
      'OwnerAddMemberScreen requires gender and enrolls Transgender member with Mx. title',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(const SyncMembersEvent([]));

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAddMemberScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Enroll Paid Member'), findsOneWidget);
    expect(find.text('Gender'), findsOneWidget);
    expect(find.text('Male (Mr.)'), findsOneWidget);
    expect(find.text('Female (Ms.)'), findsOneWidget);
    expect(find.text('Transgender (Mx.)'), findsOneWidget);

    // Default 1 Month Regular plan chip is selected on open, and no duplicate duration row exists.
    final defaultPlanContainer = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const ValueKey('fee_plan_chip_plan_1m')),
        matching: find.byType(Container),
      ),
    );
    final defaultPlanBox = defaultPlanContainer.decoration! as BoxDecoration;
    expect(defaultPlanBox.border?.top.color, AppTheme.lightOwnerGold);
    expect(find.text('1 Mo'), findsNothing);
    expect(find.text('3 Mos'), findsNothing);
    expect(find.text('6 Mos'), findsNothing);
    expect(find.text('12 Mos'), findsNothing);

    // Tapping 3 Months Quarterly selects that package and updates duration.
    final qPlanChip = find.byKey(const ValueKey('fee_plan_chip_plan_3m'));
    await tester.ensureVisible(qPlanChip);
    await tester.pump();
    await tester.tap(qPlanChip);
    await tester.pump();
    final qPlanContainer = tester.widget<Container>(
      find.descendant(
        of: qPlanChip,
        matching: find.byType(Container),
      ),
    );
    final qPlan = bloc.state.currentGym.effectiveFeePlans
        .firstWhere((p) => p.id == 'plan_3m');
    final qPlanBox = qPlanContainer.decoration! as BoxDecoration;
    expect(qPlanBox.border?.top.color, AppTheme.lightOwnerGold);
    expect(find.text('₹${qPlan.price}'), findsOneWidget);
    expect(find.textContaining('3 Months'), findsWidgets);

    // Switch back to 1 Month Regular for enrollment.
    final oneMonthChip = find.byKey(const ValueKey('fee_plan_chip_plan_1m'));
    await tester.ensureVisible(oneMonthChip);
    await tester.pump();
    await tester.tap(oneMonthChip);
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('enroll_name_input')),
      'Sam Nair',
    );
    await tester.enterText(
      find.byKey(const ValueKey('enroll_phone_input')),
      '9849012345',
    );
    await tester.pump();

    final submitBtn = find.byKey(const ValueKey('enroll_submit_btn'));
    await tester.ensureVisible(submitBtn);
    await tester.pump();
    await tester.tap(submitBtn);
    await tester.pump();

    expect(find.text('Please select member gender.'), findsOneWidget);
    expect(bloc.state.members, isEmpty);

    final transChip = find.byKey(const ValueKey('gender_chip_transgender'));
    await tester.ensureVisible(transChip);
    await tester.pump();
    await tester.tap(transChip);
    await tester.pump();

    expect(find.text('TRANSGENDER'), findsOneWidget);
    expect(find.text('Mx. Sam Nair'), findsOneWidget);

    await tester.ensureVisible(submitBtn);
    await tester.pump();
    await tester.tap(submitBtn);
    await tester.pump();

    expect(bloc.state.members.length, 1);
    final saved = bloc.state.members.first;
    expect(saved.name, 'Sam Nair');
    expect(saved.gender, 'Transgender');
    expect(saved.respectfulName, 'Mx. Sam Nair');
    expect(saved.planTitle, '1 Month Regular');

    expect(find.text('Member Enrolled!'), findsOneWidget);
    expect(find.text('Gender: Transgender'), findsOneWidget);
    expect(find.textContaining('Mx. Sam Nair'), findsWidgets);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  });

  testWidgets('OwnerAuditLogScreen renders respectful titles and gender tags',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'g1',
          name: 'Arjun Rao',
          gender: 'Male',
          phone: '+919800011111',
          planTitle: 'Monthly Plan',
          feePaid: 1500,
          joinedDate: '24 Nov 2026',
          expiryDate: '24 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
        ),
        GymMember(
          id: 'g2',
          name: 'Priya Das',
          gender: 'Female',
          phone: '+919800022222',
          planTitle: 'Monthly Plan',
          feePaid: 1500,
          joinedDate: '24 Nov 2026',
          expiryDate: '24 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
        ),
        GymMember(
          id: 'g3',
          name: 'Sam Nair',
          gender: 'Transgender',
          phone: '+919800033333',
          planTitle: 'Monthly Plan',
          feePaid: 1500,
          joinedDate: '24 Nov 2026',
          expiryDate: '24 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
        ),
      ]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAuditLogScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mr. Arjun Rao'), findsOneWidget);
    expect(find.text('Ms. Priya Das'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);
    expect(find.text('Female'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Mx. Sam Nair'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Mx. Sam Nair'), findsOneWidget);
    expect(find.text('Transgender'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('audit_log_search_input')),
      'Transgender',
    );
    await tester.pump();
    expect(find.text('Mx. Sam Nair'), findsOneWidget);
    expect(find.text('Mr. Arjun Rao'), findsNothing);
    expect(find.text('Ms. Priya Das'), findsNothing);
  });

  testWidgets(
      'OwnerAddMemberScreen Personal Training shows dynamic trainer % split and base-fee rule',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncGymTenantEvent(
        GymTenant(
          id: 'gym_pt_test',
          name: 'Apex Iron',
          area: 'Hitech',
          headTrainer: 'Owner',
          brandColor: Color(0xFFE5C158),
          activeCrowd: 2,
          maxCapacity: 60,
          monthlyFee: 1500,
          ptFee: 5000,
          ptSplitExcludesBaseFee: false,
        ),
      ),
    );
    bloc.add(
      const SyncTrainersEvent([
        TrainerProfile(
          id: 'tr_dev',
          name: 'Coach Dev',
          phone: '+919800088899',
          specialty: 'Freelance PT',
          isOnDuty: true,
          morningCheckInTime: '06:00 AM',
          commissionPercent: 100,
        ),
      ]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAddMemberScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('50/50'), findsNothing);

    final ptSwitch = find.byKey(const ValueKey('enroll_pt_switch'));
    await tester.ensureVisible(ptSwitch);
    await tester.pump();
    expect(
      find.text('Assign a coach (100% split) & unlock meal tracking'),
      findsOneWidget,
    );

    await tester.tap(ptSwitch);
    await tester.pump();

    expect(
      find.text('Coach gets 100% • Owner gets 0% & meal tracking'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('enroll_pt_trainer_dropdown')),
      findsOneWidget,
    );
    expect(find.text('Coach Dev (100% PT)'), findsOneWidget);

    final preview = find.byKey(const ValueKey('enroll_pt_split_preview'));
    await tester.ensureVisible(preview);
    await tester.pump();
    expect(
      find.text('Split Preview: Owner ₹0  |  Coach Dev ₹5000'),
      findsOneWidget,
    );

    // Enable Base Gym Fee 100% Owner rule and verify live PT preview updates.
    bloc.add(
      const UpdateGymSettingsEvent(
        name: 'Apex Iron',
        area: 'Hitech',
        monthlyFee: 1500,
        ptFee: 5000,
        maxCapacity: 60,
        ptSplitExcludesBaseFee: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('Base ₹1500 Owner • 100% split on PT add-on'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Split Preview: Owner ₹1500 (incl. ₹1500 base)  |  Coach Dev ₹3500',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'Active Members & Members directory show PT VIP only dynamically when PT members exist',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'reg_1',
          name: 'Kiran Kumar',
          gender: 'Male',
          phone: '+919800011223',
          planTitle: '1 Month Regular',
          feePaid: 1500,
          joinedDate: '25 Nov 2026',
          expiryDate: '25 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
          paymentMode: 'Cash',
        ),
      ]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerShellScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Home KPI tile should NOT show PT VIP when only regular members exist
    expect(find.textContaining('PT VIP'), findsNothing);

    // Open Active Members sheet -> should NOT show PT VIP anywhere
    await tester.tap(find.byKey(const ValueKey('home_metric_active')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('active_members_sheet')), findsOneWidget);
    expect(find.text('1 Regular'), findsOneWidget);
    expect(find.textContaining('PT VIP'), findsNothing);

    // Tap View All -> Members directory filter chips should NOT show PT VIP, Dues, Expiring, or Online
    await tester.tap(find.byKey(const ValueKey('active_sheet_view_all_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('PT VIP'), findsNothing);
    expect(find.text('Dues'), findsNothing);

    // Dynamically add a PT member -> PT VIP filter & badges appear automatically
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'reg_1',
          name: 'Kiran Kumar',
          gender: 'Male',
          phone: '+919800011223',
          planTitle: '1 Month Regular',
          feePaid: 1500,
          joinedDate: '25 Nov 2026',
          expiryDate: '25 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
          paymentMode: 'Cash',
        ),
        GymMember(
          id: 'pt_1',
          name: 'Meera Nair',
          gender: 'Female',
          phone: '+919800044556',
          planTitle: 'Personal Training VIP',
          feePaid: 6000,
          joinedDate: '26 Nov 2026',
          expiryDate: '26 Dec 2026',
          daysLeft: 30,
          isPtClient: true,
          assignedTrainer: 'Coach Arjun',
          addedByTrainer: 'Owner',
          paymentMode: 'Online',
        ),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('PT VIP'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
  });

  test(
      'Adding enquiry and converting to paid member records actual date & clock time instead of Just Now',
      () async {
    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const AddWalkInEnquiryEvent(
        name: 'Ananya Sharma',
        phone: '+919849055566',
        interestedPlan: '1 Month Regular (₹2000)',
        loggedByTrainer: 'Owner',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final addedEnq = bloc.state.enquiries.first;
    expect(addedEnq.name, 'Ananya Sharma');
    expect(addedEnq.timeLabel, isNot('Just Now'));
    expect(
      RegExp(r'^\d{2}\s+[A-Za-z]{3}\s+\d{4},\s+\d{2}:\d{2}\s+(AM|PM)$')
          .hasMatch(addedEnq.timeLabel),
      isTrue,
    );

    bloc.add(const ConvertEnquiryToMemberEvent(0));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final converted = bloc.state.members.first;
    expect(converted.name, 'Ananya Sharma');
    expect(converted.joinedDate, isNot('Just Now'));
    expect(converted.joinedDate, isNot('Converted Today'));
    expect(converted.expiryDate.contains('from today'), isFalse);
    expect(
      RegExp(r'^\d{2}\s+[A-Za-z]{3}\s+\d{4},\s+\d{2}:\d{2}\s+(AM|PM)$')
          .hasMatch(converted.joinedDate),
      isTrue,
    );
    expect(
      RegExp(r'^\d{2}\s+[A-Za-z]{3}\s+\d{4}$').hasMatch(converted.expiryDate),
      isTrue,
    );
    expect(converted.isPtClient, isFalse);
    expect(converted.assignedTrainer, isNull);

    final parsedJoined = OwnerAnalyticsEngine.parseDate(
      converted.joinedDate,
      now: DateTime.now(),
    );
    expect(parsedJoined, isNotNull);
  });

  testWidgets(
      'OwnerAuditLogScreen supports Expired, Expiring Soon, Regular, live counts, and sort options',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'm_active_pt',
          name: 'Zoya Khan',
          gender: 'Female',
          phone: '+919800010101',
          planTitle: 'Personal Training VIP',
          feePaid: 6000,
          dueAmount: 0,
          joinedDate: '28 Nov 2026, 09:15 AM',
          expiryDate: '28 Dec 2026',
          daysLeft: 30,
          isPtClient: true,
          assignedTrainer: 'Coach Arjun',
          addedByTrainer: 'Owner',
          paymentMode: 'Online',
        ),
        GymMember(
          id: 'm_exp_soon',
          name: 'Bala Krishna',
          gender: 'Male',
          phone: '+919800020202',
          planTitle: '1 Month Regular',
          feePaid: 1500,
          dueAmount: 500,
          joinedDate: '01 Nov 2026, 06:30 PM',
          expiryDate: '01 Dec 2026',
          daysLeft: 3,
          isPtClient: false,
          addedByTrainer: 'Owner',
          paymentMode: 'Cash',
        ),
        GymMember(
          id: 'm_expired',
          name: 'Anil Kumar',
          gender: 'Male',
          phone: '+919800030303',
          planTitle: '1 Month Regular',
          feePaid: 2000,
          dueAmount: 0,
          joinedDate: '15 Oct 2026, 07:00 AM',
          expiryDate: '15 Nov 2026',
          daysLeft: -5,
          isPtClient: false,
          addedByTrainer: 'Owner',
          paymentMode: 'Cash',
        ),
      ]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAuditLogScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Verify category-wise rows are visible (Paid Date, Pending Due, Expiry Date)
    expect(find.text('28 Nov 2026, 09:15 AM'), findsOneWidget);
    expect(find.text('₹500 Due'), findsOneWidget);
    expect(find.text('₹0'), findsWidgets);

    // Filter by Expired -> shows only Anil Kumar
    await tester.ensureVisible(find.text('Expired').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expired').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Mr. Anil Kumar'), findsOneWidget);
    expect(find.text('Ms. Zoya Khan'), findsNothing);
    expect(find.text('Mr. Bala Krishna'), findsNothing);

    // Filter by Expiring Soon (horizontally scrollable chip row) -> shows only Bala Krishna (3d left)
    await tester.ensureVisible(find.text('Expiring Soon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expiring Soon'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Mr. Bala Krishna'), findsOneWidget);
    expect(find.text('Mr. Anil Kumar'), findsNothing);

    // Reset to All and sort by Name A–Z
    await tester.ensureVisible(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('audit_log_sort_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name A–Z'));
    await tester.pumpAndSettle();
    expect(find.text('Name A–Z'), findsOneWidget);

    // Scrolling down with 3 cards (> 2) smoothly collapses top title header while keeping Search & Filters pinned
    expect(tester.getSize(find.byType(ClipRect).first).height, greaterThan(0));
    await tester.drag(find.byType(ListView).first, const Offset(0, -140));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ClipRect).first).height, 0);
    expect(find.byKey(const ValueKey('audit_log_search_input')), findsOneWidget);
    expect(find.text('All'), findsOneWidget);

    // Filtering down to <= 2 cards (Regular has 2 cards) automatically restores header and disables collapse
    await tester.ensureVisible(find.text('Regular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Regular'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ClipRect).first).height, greaterThan(0));
    await tester.drag(find.byType(ListView).first, const Offset(0, -140));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ClipRect).first).height, greaterThan(0));
  });

  test(
      'GymMember.computeDynamicDaysLeft reduces daysLeft automatically as calendar days pass since paid date',
      () {
    // Member paid on 28 Nov 2026 for a 30-day plan (expiry 28 Dec 2026, stored daysLeft: 30)
    const joined = '28 Nov 2026, 11:39 AM';
    const expiry = '28 Dec 2026';

    // Same day (28 Nov 2026) -> 30d left
    expect(
      GymMember.computeDynamicDaysLeft(
        expiryDate: expiry,
        joinedDate: joined,
        storedDaysLeft: 30,
        now: DateTime(2026, 11, 28, 18, 0),
      ),
      30,
    );

    // Next day (29 Nov 2026) -> automatically reduces to 29d left
    expect(
      GymMember.computeDynamicDaysLeft(
        expiryDate: expiry,
        joinedDate: joined,
        storedDaysLeft: 30,
        now: DateTime(2026, 11, 29, 9, 30),
      ),
      29,
    );

    // 10 days later (08 Dec 2026) -> 20d left
    expect(
      GymMember.computeDynamicDaysLeft(
        expiryDate: expiry,
        joinedDate: joined,
        storedDaysLeft: 30,
        now: DateTime(2026, 12, 8, 12, 0),
      ),
      20,
    );

    // On expiry day (28 Dec 2026) -> 0d left (Expired)
    expect(
      GymMember.computeDynamicDaysLeft(
        expiryDate: expiry,
        joinedDate: joined,
        storedDaysLeft: 30,
        now: DateTime(2026, 12, 28, 10, 0),
      ),
      0,
    );

    // Legacy fallback without calendar expiryDate reduces from joinedDate
    expect(
      GymMember.computeDynamicDaysLeft(
        expiryDate: '30d left',
        joinedDate: joined,
        storedDaysLeft: 30,
        now: DateTime(2026, 12, 3, 10, 0),
      ),
      25,
    );
  });

  test(
      'Lowercase member and walk-in names automatically capitalize first letter everywhere',
      () async {
    expect(GymMember.capitalizeName('rahul sharma'), 'Rahul Sharma');
    expect(GymMember.capitalizeName('  mani  '), 'Mani');

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    bloc.add(
      const AddNewGymMemberEvent(
        name: 'kiran kumar',
        gender: 'Male',
        phone: '+919849011223',
        planTitle: '1 Month Regular',
        feePaid: 1500,
        daysValid: 30,
        isPtClient: false,
        addedByTrainer: 'Owner',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bloc.state.members.first.name, 'Kiran Kumar');
    expect(bloc.state.members.first.displayName, 'Kiran Kumar');
    expect(bloc.state.members.first.respectfulName, 'Mr. Kiran Kumar');

    bloc.add(
      const AddWalkInEnquiryEvent(
        name: 'priya reddy',
        phone: '+919849033445',
        interestedPlan: '1 Month Regular',
        loggedByTrainer: 'Owner',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(bloc.state.enquiries.first.name, 'Priya Reddy');
  });

  testWidgets(
      'Recent Joined sort orders members newest-first by exact joined date and clock time',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    // Deliberately supply members out of chronological order
    bloc.add(
      const SyncMembersEvent([
        GymMember(
          id: 'mem_1',
          name: 'Oldest Morning',
          phone: '+919800000001',
          planTitle: '1 Month Regular',
          feePaid: 1500,
          joinedDate: '28 Nov 2026, 09:15 AM',
          expiryDate: '28 Dec 2026',
          daysLeft: 28,
          isPtClient: false,
          addedByTrainer: 'Owner',
        ),
        GymMember(
          id: 'mem_2',
          name: 'Newest Afternoon',
          phone: '+919800000002',
          planTitle: '1 Month Regular',
          feePaid: 1500,
          joinedDate: '30 Nov 2026, 02:45 PM',
          expiryDate: '30 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
        ),
        GymMember(
          id: 'mem_3',
          name: 'Same Day Morning',
          phone: '+919800000003',
          planTitle: '1 Month Regular',
          feePaid: 1500,
          joinedDate: '30 Nov 2026, 08:10 AM',
          expiryDate: '30 Dec 2026',
          daysLeft: 30,
          isPtClient: false,
          addedByTrainer: 'Owner',
        ),
      ]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAuditLogScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final sorted = GymMember.sortNewestJoinedFirst(bloc.state.members);
    expect(
      sorted.map((m) => m.name).toList(),
      ['Newest Afternoon', 'Same Day Morning', 'Oldest Morning'],
    );

    // Verify top-to-bottom Y positions on screen put Newest Afternoon first
    final newestY = tester.getTopLeft(find.text('Newest Afternoon')).dy;
    final morningY = tester.getTopLeft(find.text('Same Day Morning')).dy;
    expect(newestY, lessThan(morningY));
  });

  testWidgets(
      'Tapping Convert on Home Walk-In Leads opens pre-filled verification screen instead of unverified instant join',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    bloc.add(const SyncMembersEvent([]));
    bloc.add(const SyncEnquiriesEvent([]));
    bloc.add(
      const AddWalkInEnquiryEvent(
        name: 'harish rao',
        phone: '+919849077788',
        interestedPlan: '1 Month Regular (₹2000)',
        loggedByTrainer: 'Owner',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerShellScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Open Walk-In Leads sheet on Home and tap Convert
    await tester.tap(find.byKey(const ValueKey('home_metric_walkins')));
    await tester.pumpAndSettle();
    expect(find.text('Harish Rao'), findsOneWidget);

    await tester.tap(find.text('Convert'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Must NOT mark joined yet — opens Convert Walk-In Lead verification screen
    expect(bloc.state.members, isEmpty);
    expect(bloc.state.enquiries.first.converted, isFalse);
    expect(find.text('Convert Walk-In Lead'), findsOneWidget);
    expect(find.text('VERIFY & CONVERT TO MEMBER'), findsOneWidget);

    // Select gender and complete verified Cash enrollment
    final maleChip = find.byKey(const ValueKey('gender_chip_male'));
    await tester.ensureVisible(maleChip);
    await tester.pump();
    await tester.tap(maleChip);
    await tester.pump();

    final submitBtn = find.text('VERIFY & CONVERT TO MEMBER');
    await tester.ensureVisible(submitBtn);
    await tester.pump();
    await tester.tap(submitBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Enquiry is now marked converted AND member is enrolled with verified details
    expect(bloc.state.enquiries.first.converted, isTrue);
    expect(bloc.state.members.length, 1);
    expect(bloc.state.members.first.name, 'Harish Rao');
    expect(bloc.state.members.first.gender, 'Male');
    expect(bloc.state.members.first.feePaid, greaterThan(0));
  });

  testWidgets(
      'Gym Audience persists in onboarding draft and smartly pre-selects gender in OwnerAddMemberScreen',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        needsOnboarding: true,
        isPartnerLoggedIn: false,
        authenticatedPhone: '+919849099900',
      ),
    );

    // 1. Selecting 'Women Only' in Onboarding Step 1 persists in draft
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const PartnerOnboardingScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Gym Audience'), findsOneWidget);
    final womenChip =
        find.byKey(const ValueKey('onboarding_audience_Women Only'));
    await tester.ensureVisible(womenChip);
    await tester.tap(womenChip);
    await tester.pump(const Duration(milliseconds: 100));

    final draft = await OnboardingDraftService.loadDraft('+919849099900');
    expect(draft?.gymAudience, 'Women Only');

    // 2. OwnerAddMemberScreen on a 'Women Only' gym pre-selects Female
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(gymAudience: 'Women Only'),
      ),
    );
    bloc.add(const SyncMembersEvent([]));
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAddMemberScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(
      find.byKey(const ValueKey('enroll_name_input')),
      'Sneha Reddy',
    );
    await tester.enterText(
      find.byKey(const ValueKey('enroll_phone_input')),
      '9849012346',
    );
    final submitBtn = find.byKey(const ValueKey('enroll_submit_btn'));
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();
    expect(bloc.state.members.length, 1);
    expect(bloc.state.members.first.gender, 'Female');

    // 3. OwnerAddMemberScreen on a 'Men Only' gym pre-selects Male
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(gymAudience: 'Men Only'),
      ),
    );
    bloc.add(const SyncMembersEvent([]));
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('men_only_enroll'),
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAddMemberScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(
      find.byKey(const ValueKey('enroll_name_input')),
      'Arjun Verma',
    );
    await tester.enterText(
      find.byKey(const ValueKey('enroll_phone_input')),
      '9849012347',
    );
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();
    expect(bloc.state.members.length, 1);
    expect(bloc.state.members.first.gender, 'Male');

    // 4. 'Unisex' leaves gender unselected
    bloc.add(
      SyncGymTenantEvent(
        bloc.state.currentGym.copyWith(gymAudience: 'Unisex'),
      ),
    );
    bloc.add(const SyncMembersEvent([]));
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('unisex_enroll'),
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAddMemberScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(
      find.byKey(const ValueKey('enroll_name_input')),
      'Kiran Kumar',
    );
    await tester.enterText(
      find.byKey(const ValueKey('enroll_phone_input')),
      '9849012348',
    );
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();
    expect(find.text('Please select member gender.'), findsOneWidget);
    expect(bloc.state.members, isEmpty);
  });

  testWidgets(
      'Dynamic Weekday + Sunday Gym Timings slots persist in draft, round-trip parse cleanly, and render on Member Pass',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        needsOnboarding: true,
        isPartnerLoggedIn: false,
        authenticatedPhone: '+919849088811',
      ),
    );

    // 1. Adding a 2nd Weekday slot + toggling Sunday Open/Closed in Onboarding Step 1
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const PartnerOnboardingScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Gym Timings'), findsOneWidget);
    final addWeekdaySlot =
        find.byKey(const ValueKey('onboarding_timings_weekday_add_slot'));
    await tester.ensureVisible(addWeekdaySlot);
    await tester.tap(addWeekdaySlot);
    await tester.pump(const Duration(milliseconds: 100));

    var draft = await OnboardingDraftService.loadDraft('+919849088811');
    expect(
      draft?.gymTimings,
      'Mon–Sat: 5:30 AM–10:00 PM, 4:00 PM–10:00 PM • Sun: 6:00 AM–12:00 PM',
    );

    final sundayClosed =
        find.byKey(const ValueKey('onboarding_timings_sunday_closed'));
    await tester.ensureVisible(sundayClosed);
    await tester.tap(sundayClosed);
    await tester.pump(const Duration(milliseconds: 100));

    draft = await OnboardingDraftService.loadDraft('+919849088811');
    expect(
      draft?.gymTimings,
      'Mon–Sat: 5:30 AM–10:00 PM, 4:00 PM–10:00 PM • Sun: Closed',
    );

    final sundayOpen =
        find.byKey(const ValueKey('onboarding_timings_sunday_open'));
    await tester.ensureVisible(sundayOpen);
    await tester.tap(sundayOpen);
    await tester.pump(const Duration(milliseconds: 100));

    final addSundaySlot =
        find.byKey(const ValueKey('onboarding_timings_sunday_add_slot'));
    await tester.ensureVisible(addSundaySlot);
    await tester.tap(addSundaySlot);
    await tester.pump(const Duration(milliseconds: 100));

    const expectedTwoSundaySchedule =
        'Mon–Sat: 5:30 AM–10:00 PM, 4:00 PM–10:00 PM • Sun: 6:00 AM–12:00 PM, 5:00 PM–9:00 PM';
    draft = await OnboardingDraftService.loadDraft('+919849088811');
    expect(draft?.gymTimings, expectedTwoSundaySchedule);

    // 2. Round-trip parseSchedule restores both weekday & Sunday slot portions
    final parsed = GymTimingsSelector.parseSchedule(expectedTwoSundaySchedule);
    expect(parsed.weekdaySlots.length, 2);
    expect(parsed.sundayOpen, isTrue);
    expect(parsed.sundaySlots.length, 2);

    // 3. UpdateGymSettingsEvent updates gymTimings and CustomerPassScreen renders cleanly
    bloc.add(
      UpdateGymSettingsEvent(
        name: bloc.state.currentGym.name,
        area: bloc.state.currentGym.area,
        gymAudience: 'Women Only',
        gymTimings: expectedTwoSundaySchedule,
        monthlyFee: bloc.state.currentGym.monthlyFee,
        ptFee: bloc.state.currentGym.ptFee,
        maxCapacity: bloc.state.currentGym.maxCapacity,
      ),
    );
    await tester.pump();
    expect(bloc.state.currentGym.gymTimings, expectedTwoSundaySchedule);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: BlocProvider.value(
          value: bloc,
          child: const Scaffold(
            backgroundColor: AppTheme.scaffoldBg,
            body: CustomerPassScreen(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.text('$expectedTwoSundaySchedule • Women Only'),
      findsOneWidget,
    );

    // 4. Printable QR Wall Poster also renders gym audience & timings
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerQrPosterScreen(type: QrPosterType.duty),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('qr_poster_audience')), findsOneWidget);
    expect(find.text('WOMEN ONLY'), findsOneWidget);
    expect(find.byKey(const ValueKey('qr_poster_timings')), findsOneWidget);
    expect(find.text(expectedTwoSundaySchedule), findsOneWidget);
  });

  testWidgets(
      'Tapping timing slot pill opens clean scroll-wheel AM/PM sheet and updates slot',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        needsOnboarding: true,
        isPartnerLoggedIn: false,
        authenticatedPhone: '+919849088822',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const PartnerOnboardingScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final startPill =
        find.byKey(const ValueKey('onboarding_timings_weekday_0_start'));
    await tester.ensureVisible(startPill);
    await tester.tap(startPill);
    await tester.pumpAndSettle();

    expect(find.text('Opening Time'), findsOneWidget);
    expect(find.byType(TimePickerDialog), findsNothing);
    expect(find.byKey(const ValueKey('time_picker_am')), findsOneWidget);
    expect(find.byKey(const ValueKey('time_picker_pm')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('time_picker_pm')));
    await tester.pump(const Duration(milliseconds: 150));

    await tester.tap(find.byKey(const ValueKey('time_picker_set_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Opening Time'), findsNothing);
    expect(find.text('5:30 PM'), findsOneWidget);

    var draft = await OnboardingDraftService.loadDraft('+919849088822');
    expect(
      draft?.gymTimings,
      'Mon–Sat: 5:30 PM–10:00 PM • Sun: 6:00 AM–12:00 PM',
    );

    // 1. Closing time cannot be set at or earlier than opening time (5:30 PM)
    final endPill =
        find.byKey(const ValueKey('onboarding_timings_weekday_0_end'));
    await tester.ensureVisible(endPill);
    await tester.tap(endPill);
    await tester.pumpAndSettle();

    expect(find.text('Closing Time'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('time_picker_am')));
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byKey(const ValueKey('time_picker_error')), findsOneWidget);
    expect(find.text('Closing time must be after 5:30 PM'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('time_picker_set_btn')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Closing Time'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('time_picker_pm')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const ValueKey('time_picker_error')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('time_picker_set_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Closing Time'), findsNothing);

    // 2. Pushing opening time past closing time auto-bumps closing time by +1 hr
    final sundayStartPill =
        find.byKey(const ValueKey('onboarding_timings_sunday_0_start'));
    await tester.ensureVisible(sundayStartPill);
    await tester.tap(sundayStartPill);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('time_picker_pm')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.byKey(const ValueKey('time_picker_set_btn')));
    await tester.pumpAndSettle();

    draft = await OnboardingDraftService.loadDraft('+919849088822');
    expect(
      draft?.gymTimings,
      'Mon–Sat: 5:30 PM–10:00 PM • Sun: 6:00 PM–7:00 PM',
    );
  });
}
