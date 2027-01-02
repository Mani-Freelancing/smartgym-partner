import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/customer_app/screens/customer_pass_screen.dart';
import 'package:flutter_demo_application/apps/customer_app/widgets/customer_club_widgets.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/domain/models/gym_announcement.dart';
import 'package:flutter_demo_application/domain/models/gym_class.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_state.dart';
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
          child: Scaffold(
            appBar: AppBar(
              actions: [
                BlocBuilder<SmartGymBloc, SmartGymState>(
                  builder: (_, s) => CustomerOffersAppBarRing(state: s),
                ),
              ],
            ),
            body: const CustomerPassScreen(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Zero clutter when empty
    expect(
      find.byKey(const ValueKey('customer_offers_appbar_ring')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('customer_group_classes_section')),
      findsNothing,
    );

    // 1.5 Tap Member Pass card -> 3D flips to reveal PLAN DETAILS on back side
    await tester.tap(find.byKey(const ValueKey('member_pass_flip_card')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(const ValueKey('member_pass_back_side')), findsOneWidget);
    expect(find.text('PLAN DETAILS'), findsOneWidget);

    // Tap again -> flips smoothly back to front
    await tester.tap(find.byKey(const ValueKey('member_pass_flip_card')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(const ValueKey('member_pass_back_side')), findsNothing);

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

    // Active offer ring shown in App Bar with count "1" (expired offer excluded)
    expect(
      find.byKey(const ValueKey('customer_offers_appbar_ring')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('customer_offers_appbar_ring')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );

    // Scroll down to Group Classes section
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.byKey(const ValueKey('customer_group_classes_section')),
      findsOneWidget,
    );
    expect(find.text('Sunrise Flow Yoga'), findsOneWidget);
    expect(find.text('Pro Heavy Bag Boxing'), findsOneWidget);

    // Book Paid Class first (AddGymClassEvent prepends newest -> index 0) -> RESERVED • PAY AT DESK
    final paidBtn = find.byKey(const ValueKey('customer_class_book_cls_paid'));
    await tester.ensureVisible(paidBtn);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(paidBtn);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('customer_class_pending_cls_paid')),
      findsOneWidget,
    );
    ScaffoldMessenger.of(
      tester.element(find.byType(CustomerPassScreen)),
    ).clearSnackBars();
    await tester.pump();

    // Swipe horizontal Group Classes carousel to reveal Free Class (index 1) -> ENROLLED
    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey('customer_group_classes_section')),
        matching: find.byType(ListView),
      ),
      const Offset(-280, 0),
    );
    await tester.pump(const Duration(milliseconds: 400));
    final freeBtn = find.byKey(const ValueKey('customer_class_book_cls_free'));
    await tester.ensureVisible(freeBtn);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(freeBtn);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('customer_class_enrolled_cls_free')),
      findsOneWidget,
    );

    // Open Receipts page directly via helper (Drawer entry point)
    showCustomerPaymentsSheet(
      tester.element(find.byType(CustomerPassScreen)),
      bloc.state,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.byKey(const ValueKey('customer_payments_sheet')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('customer_payments_sheet')),
        matching: find.text('Receipts'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('customer_payments_sheet')),
        matching: find.text('Pro Heavy Bag Boxing'),
      ),
      findsOneWidget,
    );
  });
}
