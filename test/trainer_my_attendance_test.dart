import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/partner_app/partner_app_root.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/domain/models/partner_role.dart';
import 'package:flutter_demo_application/domain/models/trainer_attendance_log.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Trainer Radar removes My History & Strict Mode, and Trainer Profile section opens My Attendance History',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    final now = DateTime.now();
    final twoDaysAgo = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 2))
        .add(const Duration(hours: 6, minutes: 10));

    // Seed past attendance logs for two different trainers
    bloc.add(
      SyncTrainerAttendanceLogsEvent([
        TrainerAttendanceLog.fromDateTime(
          idOverride: 'karthik_past',
          trainerId: 'tr_1',
          trainerName: 'Coach Karthik Reddy',
          trainerPhone: '+919111111111',
          eventType: 'duty_checkin',
          at: twoDaysAgo,
        ),
        TrainerAttendanceLog.fromDateTime(
          idOverride: 'sameer_past',
          trainerId: 'tr_3',
          trainerName: 'Coach Sameer Khan',
          trainerPhone: '+919333333333',
          eventType: 'duty_checkin',
          at: twoDaysAgo,
        ),
      ]),
    );

    bloc.add(
      const LoginPartnerEvent(
        role: PartnerRole.trainer,
        phone: '+919111111111',
        trainerName: 'Coach Karthik Reddy',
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

    // 1. Tap top bar My Attendance History icon button
    final topBtn = find.byKey(const ValueKey('trainer_top_attendance_btn'));
    expect(topBtn, findsOneWidget);
    await tester.tap(topBtn);
    await tester.pumpAndSettle();

    expect(find.text('My Attendance History'), findsOneWidget);
    expect(find.text('Days Present'), findsOneWidget);
    expect(find.text('Duty QR Scans'), findsOneWidget);
    expect(find.text('App Logins'), findsOneWidget);

    // Must NOT show multi-trainer filter or other trainers' logs
    expect(find.text('TRAINER FILTER'), findsNothing);
    expect(find.text('Coach Karthik Reddy'), findsWidgets);
    expect(find.text('Coach Sameer Khan'), findsNothing);
    expect(find.text('Coach Arjun Varma'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 2. Radar & QR tab no longer shows My History or Strict Mode badge
    await tester.tap(find.byKey(const ValueKey('trainer_nav_radar')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('trainer_radar_history_btn')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('trainer_radar_policy_badge')),
      findsNothing,
    );

    // 3. Switch to Profile tab (or top avatar) and open My Attendance History
    await tester.tap(find.byKey(const ValueKey('trainer_nav_profile')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('trainer_profile_hero_card')),
      findsOneWidget,
    );
    expect(find.text('Coach Karthik Reddy'), findsWidgets);

    final profileHistoryTile =
        find.byKey(const ValueKey('trainer_profile_attendance_tile'));
    await tester.ensureVisible(profileHistoryTile);
    await tester.tap(profileHistoryTile);
    await tester.pumpAndSettle();

    expect(find.text('My Attendance History'), findsOneWidget);
    expect(find.text('Coach Sameer Khan'), findsNothing);
  });
}
