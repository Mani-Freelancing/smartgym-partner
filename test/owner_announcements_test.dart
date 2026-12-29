import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/owner_announcements_screen.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/domain/models/gym_announcement.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GymAnnouncement round-trip serialization and expiry helpers', () {
    final now = DateTime.now();
    final active = GymAnnouncement(
      id: 'ann_1',
      tag: 'Offer',
      title: 'Pongal Yearly Offer',
      message: 'Save ₹2,000 on Annual Plan',
      createdAtMs: now.millisecondsSinceEpoch,
      expiresAtMs: now.add(const Duration(days: 5)).millisecondsSinceEpoch,
    );
    final restored = GymAnnouncement.fromMap(active.id, active.toMap());
    expect(restored, active);
    expect(restored.isActive, isTrue);
    expect(restored.expiryLabel(now), 'Ends in 5d');

    final expired = active.copyWith(
      expiresAtMs: now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
    );
    expect(expired.isExpiredAt(now), isTrue);
    expect(expired.expiryLabel(now), 'Expired');

    final upcoming = active.copyWith(
      startsAtMs: now.add(const Duration(days: 2)).millisecondsSinceEpoch,
      expiresAtMs: now.add(const Duration(days: 10)).millisecondsSinceEpoch,
    );
    final restoredUpcoming =
        GymAnnouncement.fromMap(upcoming.id, upcoming.toMap());
    expect(restoredUpcoming, upcoming);
    expect(restoredUpcoming.isUpcomingAt(now), isTrue);
    expect(restoredUpcoming.isActiveAt(now), isFalse);
    expect(restoredUpcoming.expiryLabel(now), startsWith('Starts '));
  });

  testWidgets('OwnerAnnouncementsScreen Custom date range validates missing dates',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('announcements_add_btn')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('announcement_title_input')),
      'Summer Camp Offer',
    );
    await tester.tap(find.byKey(const ValueKey('announcement_expiry_custom')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('announcement_start_date_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('announcement_end_date_btn')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('announcement_save_btn')));
    await tester.pumpAndSettle();

    expect(
      find.text('Select both start date and end date.'),
      findsOneWidget,
    );
    expect(bloc.state.announcements, isEmpty);

    // Tapping Start Date opens our premium custom_range_sheet and applies range
    await tester.tap(find.byKey(const ValueKey('announcement_start_date_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('custom_range_sheet')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('custom_range_preset_14d')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom_range_apply_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('announcement_save_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.announcements.length, 1);
    expect(bloc.state.announcements.first.hasStartDate, isTrue);
    expect(bloc.state.announcements.first.hasExpiry, isTrue);
  });

  testWidgets(
      'OwnerAnnouncementsScreen validates empty post, publishes offer, enforces max 5 cap, and supports inline 2-tap delete',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const OwnerAnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No offers or updates posted yet.'), findsOneWidget);

    // 1. Validation blocks empty post
    await tester.tap(find.byKey(const ValueKey('announcements_add_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('announcement_save_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('announcement_modal_error')), findsOneWidget);

    // 2. Publish valid Offer
    await tester.enterText(
      find.byKey(const ValueKey('announcement_title_input')),
      'New Year Annual Offer',
    );
    await tester.enterText(
      find.byKey(const ValueKey('announcement_message_input')),
      'Flat ₹2,000 off on 12-month membership.',
    );
    await tester.tap(find.byKey(const ValueKey('announcement_save_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.announcements.length, 1);
    expect(find.text('New Year Annual Offer'), findsOneWidget);
    expect(find.text('1 / 5 active in Customer App'), findsOneWidget);

    // 3. Inline 2-tap delete removes post cleanly
    final id = bloc.state.announcements.first.id;
    await tester.tap(find.byKey(ValueKey('announcement_del_$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('announcement_confirm_del_$id')));
    await tester.pumpAndSettle();
    expect(bloc.state.announcements, isEmpty);

    // 4. Max 5 active cap prevents adding 6th post
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (var i = 1; i <= 5; i++) {
      bloc.add(
        AddGymAnnouncementEvent(
          GymAnnouncement(
            id: 'ann_cap_$i',
            tag: 'Offer',
            title: 'Offer $i',
            createdAtMs: nowMs + i,
          ),
        ),
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('5 / 5 active in Customer App'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('announcements_add_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Maximum 5 active posts reached'), findsOneWidget);
  });
}
