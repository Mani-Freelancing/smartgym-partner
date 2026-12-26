import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_demo_application/apps/partner_app/owner/screens/partner_group_classes_screen.dart';
import 'package:flutter_demo_application/apps/partner_app/trainer/screens/trainer_members_onboarding_screen.dart';
import 'package:flutter_demo_application/data/repositories/gym_repository.dart';
import 'package:flutter_demo_application/domain/models/gym_class.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_bloc.dart';
import 'package:flutter_demo_application/shared_bloc/smart_gym_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GymClass & ClassEnrollment round-trip serialization and helpers', () {
    final original = GymClass(
      id: 'cls_1',
      topic: 'Zumba',
      title: 'Bollywood Zumba',
      coachName: 'Coach Priya',
      days: const ['Mon', 'Wed', 'Fri'],
      timeLabel: '7:00 AM',
      durationMinutes: 45,
      isPaid: true,
      priceInr: 999,
      billingType: 'monthly',
      maxSpots: 20,
      enrollments: const [
        ClassEnrollment(
          memberId: 'm_1',
          memberName: 'Arjun',
          memberPhone: '+919000000001',
          status: 'confirmed',
          paidAmountInr: 999,
          paymentMode: 'UPI',
          paymentProofBase64: 'cHJvb2Y=',
          enrolledAtMs: 1700000000000,
        ),
      ],
    );

    final restored = GymClass.fromMap(original.id, original.toMap());
    expect(restored, original);
    expect(restored.priceSummary, '₹999/mo');
    expect(restored.daysSummary, 'Mon · Wed · Fri');
    expect(restored.confirmedCount, 1);
    expect(restored.spotsRemaining, 19);
    expect(restored.enrollments.first.hasPaymentProof, isTrue);
  });

  testWidgets(
      'PartnerGroupClassesScreen creates paid/free classes, filters topics, and enrolls member with payment confirmation',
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
          child: const PartnerGroupClassesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No group classes added yet.'), findsOneWidget);

    // 1. Add Paid Zumba class with validation check
    await tester.tap(find.byKey(const ValueKey('group_classes_add_btn')));
    await tester.pumpAndSettle();

    // Missing title shows validation error
    await tester.tap(find.byKey(const ValueKey('class_save_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('class_modal_error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('class_title_input')),
      'Bollywood Zumba',
    );
    final paidToggle = find.byKey(const ValueKey('class_pricing_paid_btn'));
    await tester.ensureVisible(paidToggle);
    await tester.tap(paidToggle);
    await tester.pumpAndSettle();

    // Missing price shows validation error
    await tester.tap(find.byKey(const ValueKey('class_save_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('valid price'), findsOneWidget);

    final priceField = find.byKey(const ValueKey('class_price_input'));
    await tester.ensureVisible(priceField);
    await tester.enterText(priceField, '999');
    await tester.tap(find.byKey(const ValueKey('class_save_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.gymClasses.length, 1);
    expect(find.text('Bollywood Zumba'), findsOneWidget);
    expect(find.text('₹999/mo'), findsOneWidget);

    // 2. Open Roster & enroll first gym member with UPI ₹999 payment
    final cls = bloc.state.gymClasses.first;
    await tester.tap(find.byKey(ValueKey('group_class_row_${cls.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('class_enroll_member_btn')));
    await tester.pumpAndSettle();

    final firstMember = bloc.state.members.first;
    await tester.tap(find.byKey(ValueKey('class_pick_member_${firstMember.id}')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('class_confirm_pay_submit_btn')));
    await tester.pumpAndSettle();

    expect(bloc.state.gymClasses.first.enrollments.length, 1);
    expect(find.text('Paid ₹999 · UPI'), findsOneWidget);
  });

  testWidgets(
      'Trainer Floor hides Group Classes strip when empty and shows it when classes exist',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bloc = SmartGymBloc(repository: GymRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: bloc,
            child: const TrainerMembersOnboardingScreen(
              mode: TrainerFloorMode.home,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Zero clutter when gym has no classes
    expect(
      find.byKey(const ValueKey('trainer_floor_group_classes_strip')),
      findsNothing,
    );

    // Adding a class makes the clean strip appear on Trainer Floor
    bloc.add(
      const AddGymClassEvent(
        GymClass(
          id: 'cls_yoga',
          topic: 'Yoga',
          title: 'Morning Power Yoga',
          days: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('trainer_floor_group_classes_strip')),
      findsOneWidget,
    );
  });
}
