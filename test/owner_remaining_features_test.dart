import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_audit_log_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/partner_app_root.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/data/services/owner_report_export_service.dart';
import 'package:flutter_demo_application/domain/models/gym_member.dart';
import 'package:flutter_demo_application/domain/models/partner_role.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('OwnerReportExportService builds valid CSV and A4 PDF bytes', () async {
    final repo = GymRepository();
    final gym = repo.getInitialGyms().first;
    final members = repo.getInitialMembers();

    final csv = OwnerReportExportService.buildCsvContent(
      gym: gym,
      members: members,
      filterLabel: 'All',
    );
    expect(csv, contains('Member Name,Gender,Phone,Plan,Status'));
    expect(csv, contains('SUMMARY (${gym.name} - All)'));
    expect(csv, contains(members.first.name));

    final pdfBytes = await OwnerReportExportService.buildPdfBytes(
      gym: gym,
      members: members,
      filterLabel: 'All',
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(ascii.decode(pdfBytes.take(5).toList()), '%PDF-');
  });

  testWidgets(
      'Owner can Edit Member Details (name, phone, PT trainer) from Member card 3-dot menu and sees Export button',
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
          id: 'm_edit_1',
          name: 'Arjun Nair',
          gender: 'Male',
          phone: '+919849011122',
          planTitle: 'Monthly Plan',
          feePaid: 2000,
          joinedDate: '28 Nov 2026, 10:00 AM',
          expiryDate: '28 Dec 2026',
          daysLeft: 27,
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
    await tester.pumpAndSettle();

    // Export button is visible in Members header controls
    expect(find.byKey(const ValueKey('audit_log_export_btn')), findsOneWidget);

    // Open 3-dot menu and tap Edit Details
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Details'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Member Details'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('edit_member_name_input')),
      'rahul sharma',
    );
    await tester.enterText(
      find.byKey(const ValueKey('edit_member_phone_input')),
      '9811122233',
    );
    await tester.tap(find.byKey(const ValueKey('edit_member_save_btn')));
    await tester.pumpAndSettle();

    final updated = bloc.state.members.first;
    expect(updated.name, 'Rahul Sharma');
    expect(updated.phone, '+919811122233');
    expect(find.text('Mr. Rahul Sharma'), findsOneWidget);
    expect(find.text('+919811122233'), findsOneWidget);
  });

  testWidgets(
      'Owner can create and switch to a new gym branch from the top dropdown (+ Add New Branch)',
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

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const PartnerAppRoot(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialBranchCount = bloc.state.gyms.length;

    await tester.tap(find.byKey(const ValueKey('owner_branch_dropdown')));
    await tester.pumpAndSettle();
    expect(find.text('Switch Gym Branch'), findsOneWidget);

    // Switch to 2nd branch card via the Swiggy/Zomato-style sheet
    await tester.tap(find.text('GymPoint Fitness Studio'));
    await tester.pumpAndSettle();
    expect(find.text('GYMPOINT FITNESS STUDIO'), findsOneWidget);

    // Re-open switcher sheet and tap + Add New Branch
    await tester.tap(find.byKey(const ValueKey('owner_branch_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Add New Branch'));
    await tester.pumpAndSettle();

    expect(find.text('Add New Gym Branch'), findsOneWidget);
    expect(find.text('MEMBERSHIP PLANS & FEE STRUCTURE'), findsOneWidget);
    expect(
      find.text('INSIDE-GYM CHECK-IN LOCK (GPS OR MAPS LINK)'),
      findsOneWidget,
    );
    expect(find.text('OPTION 1 • WHEN AT GYM'), findsOneWidget);
    expect(find.text('OR'), findsOneWidget);
    expect(find.text('OPTION 2 • FROM GOOGLE MAPS'), findsOneWidget);
    expect(find.text('Use Current Location'), findsOneWidget);
    expect(find.text('Choose on Map'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('add_branch_name_input')),
      'IMFIT Kondapur',
    );
    await tester.enterText(
      find.byKey(const ValueKey('add_branch_area_input')),
      'Kondapur Main Rd',
    );
    final createBtn = find.byKey(const ValueKey('add_branch_submit_btn'));
    await tester.ensureVisible(createBtn);
    await tester.pumpAndSettle();
    await tester.tap(createBtn);
    await tester.pumpAndSettle();

    // Missing GPS pin keeps the sheet open with inline validation error
    expect(find.byKey(const ValueKey('settings_form_error')), findsOneWidget);
    expect(
      find.text(
        'Use Current Location or paste a Google Maps link first, or turn OFF "Require GPS Inside Gym".',
      ),
      findsOneWidget,
    );
    expect(find.text('Add New Gym Branch'), findsOneWidget);
    expect(bloc.state.gyms.length, initialBranchCount);

    // Pasting a Google Maps link pins coordinates & collapses to "Gym Location Added"
    final mapsInput = find.byKey(const ValueKey('settings_maps_link_input'));
    await tester.ensureVisible(mapsInput);
    await tester.pumpAndSettle();
    await tester.enterText(
      mapsInput,
      'https://www.google.com/maps/@17.4589,78.3724,17z',
    );
    await tester.pumpAndSettle();
    expect(find.text('Gym Location Added'), findsOneWidget);
    expect(find.text('Locked via Google Maps Link'), findsOneWidget);
    expect(find.text('OPTION 1 • WHEN AT GYM'), findsNothing);

    await tester.ensureVisible(createBtn);
    await tester.pumpAndSettle();
    await tester.tap(createBtn);
    await tester.pumpAndSettle();

    expect(bloc.state.gyms.length, initialBranchCount + 1);
    expect(bloc.state.currentGym.name, 'IMFIT Kondapur');
    expect(bloc.state.currentGym.requireGpsCheckIn, isTrue);
    expect(bloc.state.currentGym.latitude, closeTo(17.4589, 0.0001));
    expect(bloc.state.currentGym.longitude, closeTo(78.3724, 0.0001));
    expect(find.text('IMFIT KONDAPUR'), findsOneWidget);
  });
}
