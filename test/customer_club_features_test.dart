import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/customer_app/screens/customer_pass_screen.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/domain/models/gym_announcement.dart';
import 'package:flutter_demo_application/domain/models/gym_class.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'CustomerPassScreen hides empty offers/classes, displays active ones, books free & reserves paid classes, and opens Receipts sheet',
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
          child: const Scaffold(body: CustomerPassScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Zero clutter when empty
    expect(
      find.byKey(const ValueKey('customer_announcements_section')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('customer_group_classes_section')),
      findsNothing,
    );

    // 2. Add 1 active announcement + 1 expired announcement
    final now = DateTime.now();
    bloc.add(
      AddGymAnnouncementEvent(
        GymAnnouncement(
          id: 'ann_live',
          tag: 'Offer',
          title: 'Pongal 30% Off Annual Plan',
          message: 'Valid till 20 Jan at front desk.',
          createdAtMs: now.millisecondsSinceEpoch,
          expiresAtMs: now.add(const Duration(days: 5)).millisecondsSinceEpoch,
        ),
      ),
    );
    bloc.add(
      AddGymAnnouncementEvent(
        GymAnnouncement(
          id: 'ann_old',
          tag: 'Notice',
          title: 'Old Expired Notice',
          createdAtMs: now.subtract(const Duration(days: 10)).millisecondsSinceEpoch,
          expiresAtMs: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
        ),
      ),
    );

    // 3. Add 1 Free class and 1 Paid class
    bloc.add(
      const AddGymClassEvent(
        GymClass(
          id: 'cls_free',
          topic: 'Yoga',
          title: 'Sunrise Flow Yoga',
          coachName: 'Coach Priya',
          days: ['Mon', 'Wed', 'Fri'],
          timeLabel: '6:30 AM',
          isPaid: false,
        ),
      ),
    );
    bloc.add(
      const AddGymClassEvent(
        GymClass(
          id: 'cls_paid',
          topic: 'Boxing',
          title: 'Pro Heavy Bag Boxing',
          coachName: 'Coach Arjun',
          days: ['Tue', 'Thu'],
          timeLabel: '7:30 PM',
          isPaid: true,
          priceInr: 799,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Active offer shown, expired offer hidden
    expect(
      find.byKey(const ValueKey('customer_announcements_section')),
      findsOneWidget,
    );
    expect(find.text('Pongal 30% Off Annual Plan'), findsOneWidget);
    expect(find.text('Old Expired Notice'), findsNothing);

    // Scroll down to Group Classes section
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.byKey(const ValueKey('customer_group_classes_section')),
      findsOneWidget,
    );
    expect(find.text('Sunrise Flow Yoga'), findsOneWidget);
    expect(find.text('Pro Heavy Bag Boxing'), findsOneWidget);

    // Book Free Class -> ENROLLED
    await tester.ensureVisible(
      find.byKey(const ValueKey('customer_class_book_cls_free')),
    );
    await tester.tap(find.byKey(const ValueKey('customer_class_book_cls_free')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('customer_class_enrolled_cls_free')),
      findsOneWidget,
    );

    // Reserve Paid Class -> RESERVED • PAY AT DESK
    await tester.ensureVisible(
      find.byKey(const ValueKey('customer_class_book_cls_paid')),
    );
    await tester.tap(find.byKey(const ValueKey('customer_class_book_cls_paid')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('customer_class_pending_cls_paid')),
      findsOneWidget,
    );

    // Scroll back up and open Receipts sheet
    await tester.drag(find.byType(ListView).first, const Offset(0, 700));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('customer_pass_receipts_btn')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.byKey(const ValueKey('customer_payments_sheet')),
      findsOneWidget,
    );
    expect(find.text('MY PAYMENTS & RECEIPTS'), findsOneWidget);
    expect(find.text('Pro Heavy Bag Boxing'), findsOneWidget);
  });
}
