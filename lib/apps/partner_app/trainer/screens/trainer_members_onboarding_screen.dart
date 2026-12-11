import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../data/services/upi_proof_ocr_service.dart';
import '../../../../domain/models/gym_fee_plan.dart';
import '../../../../domain/models/gym_member.dart';
import '../../../../domain/models/walk_in_enquiry.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../../owner/screens/owner_audit_log_screen.dart';
import '../../owner/screens/owner_home_quick_sheets.dart';
import '../../shared/upi_payment_proof_section.dart';
import 'trainer_absent_radar_screen.dart';

class TrainerMembersOnboardingScreen extends StatefulWidget {
  final VoidCallback? onSwitchToRadarTab;

  const TrainerMembersOnboardingScreen({super.key, this.onSwitchToRadarTab});

  @override
  State<TrainerMembersOnboardingScreen> createState() =>
      _TrainerMembersOnboardingScreenState();
}

class _TrainerMembersOnboardingScreenState
    extends State<TrainerMembersOnboardingScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _memberFilter = 'All';
  bool _showConvertedEnquiries = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static String _last10Digits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 10) return digits.substring(digits.length - 10);
    return digits;
  }

  bool _guardWritable(BuildContext context, SmartGymState state) {
    if (state.currentGym.subscription.isReadOnlyLocked()) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.lightDanger,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Subscription expired (Read-Only Mode).',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      );
      return false;
    }
    return true;
  }

  void _showAddMemberSheet(
    BuildContext context,
    SmartGymState state, {
    WalkInEnquiry? initialEnquiry,
  }) {
    if (!_guardWritable(context, state)) return;
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController(
      text: initialEnquiry != null
          ? GymMember.capitalizeName(initialEnquiry.name)
          : '',
    );
    final rawEnqDigits =
        initialEnquiry?.phone.replaceAll(RegExp(r'\D'), '') ?? '';
    final phoneCtrl = TextEditingController(
      text: rawEnqDigits.length >= 10
          ? rawEnqDigits.substring(rawEnqDigits.length - 10)
          : rawEnqDigits,
    );
    final matchedEnqPlan = initialEnquiry == null
        ? null
        : state.currentGym.effectiveFeePlans
            .where(
              (pl) => initialEnquiry.interestedPlan
                  .trim()
                  .toLowerCase()
                  .startsWith(pl.name.toLowerCase()),
            )
            .firstOrNull;
    final defaultPlan = matchedEnqPlan ??
        GymFeePlan.resolveDefaultRegularPlan(
          state.currentGym.effectiveFeePlans,
        );
    int months = defaultPlan?.durationMonths ?? 1;
    GymFeePlan? selectedPlan = defaultPlan;
    bool isPt = defaultPlan?.includesPt ??
        (initialEnquiry != null &&
            RegExp(r'\bpt\b', caseSensitive: false)
                .hasMatch(initialEnquiry.interestedPlan));
    final amountCtrl = TextEditingController(
      text: (defaultPlan?.price ??
              (isPt ? state.currentGym.ptFee : state.currentGym.monthlyFee))
          .toString(),
    );
    final dueCtrl = TextEditingController(text: '0');
    final joinDateCtrl = TextEditingController();

    bool amountEdited = false;
    String paymentMode = 'Cash';
    String proofBase64 = '';
    Uint8List? proofBytes;
    UpiProofExtraction ocrExtraction = const UpiProofExtraction();
    DateTime joiningDate = DateTime.now();
    String selectedTrainer = state.loggedInTrainerName;
    String selectedGender =
        state.currentGym.gymAudience == 'Women Only' ? 'Female' : 'Male';
    String? errorText;

    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    String fmtDate(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')} ${monthNames[d.month - 1]} ${d.year}';
    joinDateCtrl.text = fmtDate(joiningDate);

    void recalcFee() {
      if (amountEdited) return;
      if (selectedPlan != null) {
        amountCtrl.text = selectedPlan!.price.toString();
        return;
      }
      final exact = GymFeePlan.matchPriceForDuration(
        state.currentGym.effectiveFeePlans,
        months: months,
        isPt: isPt,
      );
      if (exact != null) {
        amountCtrl.text = exact.toString();
        return;
      }
      final perMo =
          isPt ? state.currentGym.ptFee : state.currentGym.monthlyFee;
      amountCtrl.text = (perMo * months).toString();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.lightCardSurface,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        reverseDuration: Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: StatefulBuilder(
          builder: (ctx, setModalState) {
            final mp = AppPalette.of(ctx);
            final expiryDate = (selectedPlan != null &&
                    selectedPlan!.durationMonths == null)
                ? joiningDate.add(Duration(days: selectedPlan!.durationDays))
                : DateTime(
                    joiningDate.year,
                    joiningDate.month + months,
                    joiningDate.day,
                  );
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final daysLeft = expiryDate.difference(today).inDays;
            final feePreview = int.tryParse(amountCtrl.text.trim()) ?? 0;
            final duePreview = int.tryParse(dueCtrl.text.trim()) ?? 0;

            return DraggableScrollableSheet(
              initialChildSize: 0.88,
              minChildSize: 0.55,
              maxChildSize: 0.94,
              expand: false,
              builder: (_, scrollCtrl) => Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: mp.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: mp.cardSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: mp.gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Icon(
                            Icons.person_add_alt_1_rounded,
                            color: mp.gold,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Enroll Paid Customer',
                                style: TextStyle(
                                  color: mp.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Plan, payment & PT coach assignment',
                                style: TextStyle(
                                  color: mp.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFFFECC2),
                            Color(0xFFFFFBF2),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFEBD7B0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isPt ? 'PT VIP PLAN' : 'REGULAR PLAN',
                                style: TextStyle(
                                  color: isPt ? mp.gold : mp.accent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.3,
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '₹$feePreview',
                                    style: TextStyle(
                                      color: mp.textPrimary,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  if (duePreview > 0)
                                    Text(
                                      '+ ₹$duePreview due',
                                      style: TextStyle(
                                        color: mp.danger,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$months ${months == 1 ? 'Month' : 'Months'} • ${fmtDate(joiningDate)} → ${fmtDate(expiryDate)} ($daysLeft days)',
                            style: TextStyle(
                              color: mp.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameCtrl,
                      style: TextStyle(
                        color: mp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        labelText: 'Customer Full Name',
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: mp.textSecondary,
                        ),
                        hintText: 'e.g. Karthikeya Rao',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: mp.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          color: mp.gold,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: mp.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(
                        color: mp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        counterText: '',
                        prefixText: '+91 ',
                        prefixStyle: TextStyle(
                          color: mp.gold,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                        labelText: 'Mobile Number',
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: mp.textSecondary,
                        ),
                        hintText: '98480 32910',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          letterSpacing: 0,
                          color: mp.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                        prefixIcon: Icon(
                          Icons.phone_android_rounded,
                          color: mp.gold,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: mp.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'GENDER',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.3,
                        color: mp.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: ['Male', 'Female', 'Other'].map((g) {
                        final sel = selectedGender == g;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: g == 'Other' ? 0 : 8,
                            ),
                            child: InkWell(
                              key: ValueKey('trainer_enroll_gender_$g'),
                              borderRadius: BorderRadius.circular(11),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setModalState(() {
                                  selectedGender = g;
                                  errorText = null;
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: sel
                                      ? const Color(0xFFFFF6E5)
                                      : mp.bg,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: sel ? mp.gold : mp.border,
                                    width: sel ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Text(
                                  g,
                                  style: TextStyle(
                                    color: sel ? mp.gold : mp.textSecondary,
                                    fontSize: 12,
                                    fontWeight: sel
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'MEMBERSHIP PLAN & DURATION',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.3,
                        color: mp.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: state.currentGym.effectiveFeePlans.map((plan) {
                        final sel = selectedPlan?.id == plan.id;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setModalState(() {
                              selectedPlan = plan;
                              months = plan.durationMonths ?? 1;
                              isPt = plan.includesPt;
                              amountEdited = false;
                              amountCtrl.text = plan.price.toString();
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7.5,
                            ),
                            decoration: BoxDecoration(
                              color: sel ? mp.goldButton : mp.bg,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: sel ? mp.goldButton : mp.border,
                              ),
                            ),
                            child: Text(
                              '${plan.name} • ₹${plan.price}',
                              style: TextStyle(
                                color: sel ? mp.onAccent : mp.textSecondary,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: mp.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: mp.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Custom Months',
                            style: TextStyle(
                              color: mp.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                onPressed: months > 1
                                    ? () {
                                        HapticFeedback.selectionClick();
                                        setModalState(() {
                                          months--;
                                          selectedPlan =
                                              GymFeePlan.matchPlanForDuration(
                                            state.currentGym.effectiveFeePlans,
                                            months: months,
                                            isPt: isPt,
                                          );
                                          recalcFee();
                                        });
                                      }
                                    : null,
                                icon: Icon(
                                  Icons.remove_circle_outline_rounded,
                                  color: months > 1 ? mp.gold : mp.textMuted,
                                ),
                              ),
                              SizedBox(
                                width: 32,
                                child: Text(
                                  '$months',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: mp.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: months < 36
                                    ? () {
                                        HapticFeedback.selectionClick();
                                        setModalState(() {
                                          months++;
                                          selectedPlan =
                                              GymFeePlan.matchPlanForDuration(
                                            state.currentGym.effectiveFeePlans,
                                            months: months,
                                            isPt: isPt,
                                          );
                                          recalcFee();
                                        });
                                      }
                                    : null,
                                icon: Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: mp.gold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: amountCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onChanged: (_) =>
                                setModalState(() => amountEdited = true),
                            style: TextStyle(
                              color: mp.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                              labelText: 'Amount Paid (₹)',
                              labelStyle: TextStyle(
                                fontSize: 12,
                                color: mp.textSecondary,
                              ),
                              prefixIcon: Icon(
                                Icons.currency_rupee_rounded,
                                color: mp.gold,
                                size: 17,
                              ),
                              filled: true,
                              fillColor: mp.bg,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: mp.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: mp.border),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: joinDateCtrl,
                            readOnly: true,
                            onTap: () async {
                              HapticFeedback.selectionClick();
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: joiningDate,
                                firstDate: DateTime.now()
                                    .subtract(const Duration(days: 365)),
                                lastDate: DateTime.now()
                                    .add(const Duration(days: 365)),
                                builder: (context, child) => Theme(
                                  data: AppTheme.lightTheme.copyWith(
                                    colorScheme: ColorScheme.light(
                                      primary: mp.goldButton,
                                      onPrimary: mp.onAccent,
                                      surface: mp.card,
                                      onSurface: mp.textPrimary,
                                    ),
                                  ),
                                  child: child!,
                                ),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  joiningDate = picked;
                                  joinDateCtrl.text = fmtDate(picked);
                                });
                              }
                            },
                            style: TextStyle(
                              color: mp.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                              labelText: 'Joining Date',
                              labelStyle: TextStyle(
                                fontSize: 12,
                                color: mp.textSecondary,
                              ),
                              suffixIcon: Icon(
                                Icons.calendar_today_rounded,
                                color: mp.gold,
                                size: 16,
                              ),
                              filled: true,
                              fillColor: mp.bg,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: mp.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: mp.border),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: dueCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setModalState(() {}),
                      style: TextStyle(
                        color: mp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        labelText: 'Pending Due / Balance (₹) • Optional',
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: mp.textSecondary,
                        ),
                        hintText: '0 if paid in full',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: mp.textMuted,
                        ),
                        prefixIcon: Icon(
                          Icons.pending_actions_rounded,
                          color: mp.amber,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: mp.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: mp.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: mp.border),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            activeThumbColor: mp.gold,
                            title: Text(
                              'Personal Training (PT VIP)',
                              style: TextStyle(
                                color: mp.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            value: isPt,
                            onChanged: (v) {
                              HapticFeedback.selectionClick();
                              setModalState(() {
                                isPt = v;
                                selectedPlan = GymFeePlan.matchPlanForDuration(
                                  state.currentGym.effectiveFeePlans,
                                  months: months,
                                  isPt: isPt,
                                );
                                recalcFee();
                              });
                            },
                          ),
                          if (isPt && state.trainers.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: state.trainers.map((t) {
                                  final sel = t.name == selectedTrainer;
                                  return ChoiceChip(
                                    label: Text(t.name),
                                    selected: sel,
                                    selectedColor: const Color(0xFF0F766E),
                                    backgroundColor: mp.card,
                                    side: BorderSide(
                                      color: sel
                                          ? const Color(0xFF0F766E)
                                          : mp.border,
                                    ),
                                    labelStyle: TextStyle(
                                      color: sel
                                          ? Colors.white
                                          : mp.textSecondary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                    onSelected: (_) => setModalState(
                                      () => selectedTrainer = t.name,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'PAYMENT MODE & PROOF',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.3,
                        color: mp.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModalState(() {
                                paymentMode = 'Cash';
                                errorText = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: paymentMode == 'Cash'
                                    ? mp.accent.withValues(alpha: 0.12)
                                    : mp.bg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: paymentMode == 'Cash'
                                      ? mp.accent
                                      : mp.border,
                                  width: paymentMode == 'Cash' ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.payments_rounded,
                                    size: 16,
                                    color: paymentMode == 'Cash'
                                        ? mp.accent
                                        : mp.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Cash',
                                    style: TextStyle(
                                      color: paymentMode == 'Cash'
                                          ? mp.accent
                                          : mp.textSecondary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModalState(() {
                                paymentMode = 'Online';
                                errorText = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: paymentMode == 'Online'
                                    ? mp.cardSubtle
                                    : mp.bg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: paymentMode == 'Online'
                                      ? mp.gold
                                      : mp.border,
                                  width: paymentMode == 'Online' ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 16,
                                    color: paymentMode == 'Online'
                                        ? mp.gold
                                        : mp.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Online / UPI',
                                    style: TextStyle(
                                      color: paymentMode == 'Online'
                                          ? mp.gold
                                          : mp.textSecondary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (paymentMode == 'Online') ...[
                      const SizedBox(height: 10),
                      UpiPaymentProofSection(
                        proofBytes: proofBytes,
                        ocrExtraction: ocrExtraction,
                        enteredAmount: feePreview,
                        existingMembers: state.members,
                        accentColor: mp.gold,
                        cardBackground: mp.bg,
                        onProofSelected: (result) {
                          setModalState(() {
                            proofBytes = result.bytes;
                            proofBase64 = result.base64;
                            ocrExtraction = result.ocr;
                            errorText = null;
                          });
                        },
                        onError: (msg) => setModalState(() => errorText = msg),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: mp.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: mp.goldButton,
                          foregroundColor: mp.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          final digits =
                              phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                          final fee = int.tryParse(amountCtrl.text.trim());
                          final due = int.tryParse(dueCtrl.text.trim()) ?? 0;
                          if (name.isEmpty || digits.length != 10) {
                            HapticFeedback.heavyImpact();
                            setModalState(() {
                              errorText =
                                  'Enter customer name and 10-digit mobile number.';
                            });
                            return;
                          }
                          final dupMember = state.members
                              .where((m) => _last10Digits(m.phone) == digits)
                              .firstOrNull;
                          if (dupMember != null) {
                            HapticFeedback.heavyImpact();
                            setModalState(() {
                              errorText =
                                  'A member with +91$digits (${dupMember.name}) already exists.';
                            });
                            return;
                          }
                          if (fee == null || fee < 0 || due < 0) {
                            HapticFeedback.heavyImpact();
                            setModalState(() {
                              errorText = 'Enter a valid amount.';
                            });
                            return;
                          }
                          final utr = paymentMode == 'Online'
                              ? ocrExtraction.utr.trim()
                              : '';
                          if (paymentMode == 'Online') {
                            if (proofBase64.isEmpty) {
                              HapticFeedback.heavyImpact();
                              setModalState(() {
                                errorText =
                                    'Please upload payment screenshot for Online payment.';
                              });
                              return;
                            }
                            final effectiveOcr =
                                UpiProofOcrService.refineForExpectedAmount(
                              ocrExtraction,
                              fee,
                            );
                            final audit = UpiProofOcrService.auditProof(
                              extracted: effectiveOcr,
                              enteredAmount: fee,
                              existingMembers: state.members,
                            );
                            if (audit.isBlocked) {
                              HapticFeedback.heavyImpact();
                              setModalState(() => errorText = null);
                              return;
                            }
                          }
                          final submitNow = DateTime.now();
                          final isJoiningToday =
                              joiningDate.year == submitNow.year &&
                                  joiningDate.month == submitNow.month &&
                                  joiningDate.day == submitNow.day;
                          final joinedStr = isJoiningToday
                              ? GymMember.formatDateTimeLabel(submitNow)
                              : fmtDate(joiningDate);
                          final expiryStr = fmtDate(expiryDate);
                          final planLabel = selectedPlan?.name ??
                              '$months ${months == 1 ? 'Month' : 'Months'} ${isPt ? 'PT VIP' : 'Regular'}';
                          final enrolledMember = GymMember(
                            id: 'tmp',
                            name: name,
                            gender: selectedGender,
                            phone: '+91$digits',
                            planTitle: planLabel,
                            feePaid: fee,
                            dueAmount: due,
                            joinedDate: joinedStr,
                            expiryDate: expiryStr,
                            daysLeft: daysLeft,
                            assignedTrainer: isPt ? selectedTrainer : null,
                            isPtClient: isPt,
                            addedByTrainer: state.loggedInTrainerName,
                            paymentMode: paymentMode,
                            paymentReference: utr,
                          );
                          HapticFeedback.mediumImpact();
                          bloc.add(
                            AddNewGymMemberEvent(
                              name: name,
                              gender: selectedGender,
                              phone: '+91$digits',
                              planTitle: planLabel,
                              feePaid: fee,
                              dueAmount: due,
                              daysValid: daysLeft,
                              isPtClient: isPt,
                              assignedTrainer: isPt ? selectedTrainer : null,
                              addedByTrainer: state.loggedInTrainerName,
                              joinedDate: joinedStr,
                              expiryDate: expiryStr,
                              paymentMode: paymentMode,
                              paymentReference: utr,
                              paymentProofBase64:
                                  paymentMode == 'Online' ? proofBase64 : '',
                              convertedFromEnquiryId: initialEnquiry?.id,
                            ),
                          );
                          Navigator.pop(ctx);
                          messenger.showSnackBar(
                            SnackBar(
                              backgroundColor: mp.snackBg,
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                '✅ $name enrolled • ₹$fee collected',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          );
                          if (context.mounted) {
                            await MemberWhatsAppService
                                .showEnrollmentSuccessDialog(
                              context: context,
                              gymName: state.currentGym.name,
                              member: enrolledMember,
                              accentColor: mp.gold,
                            );
                          }
                        },
                        icon: const Icon(Icons.verified_rounded, size: 19),
                        label: Text(
                          'ADD CUSTOMER & COLLECT ₹$feePreview',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showAddEnquiryDialog(BuildContext context, SmartGymState state) {
    if (!_guardWritable(context, state)) return;
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final planCtrl = TextEditingController(text: '3-Month Weight Loss + PT');
    String? errorText;

    const planPresets = [
      '1-Month Regular',
      '3-Month Weight Loss + PT',
      '6-Month Transformation',
      'Personal Training VIP',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.lightCardSurface,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        reverseDuration: Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: StatefulBuilder(
          builder: (ctx, setModalState) {
            final mp = AppPalette.of(ctx);
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 18),
                        decoration: BoxDecoration(
                          color: mp.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: mp.cardSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: mp.gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Icon(
                            Icons.person_search_rounded,
                            color: mp.gold,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Log Walk-In Enquiry',
                                style: TextStyle(
                                  color: mp.textPrimary,
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Save visitor details for follow-up',
                                style: TextStyle(
                                  color: mp.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: nameCtrl,
                      style: TextStyle(
                        color: mp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        labelText: 'Visitor Name',
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          color: mp.textSecondary,
                        ),
                        hintText: 'e.g. Harish Reddy',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: mp.textMuted,
                        ),
                        prefixIcon: Icon(
                          Icons.person_outline_rounded,
                          color: mp.gold,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: mp.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(
                        color: mp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        counterText: '',
                        prefixText: '+91 ',
                        prefixStyle: TextStyle(
                          color: mp.gold,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                        labelText: 'Mobile Number',
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          color: mp.textSecondary,
                        ),
                        hintText: '90102 33445',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          letterSpacing: 0,
                          color: mp.textMuted,
                        ),
                        prefixIcon: Icon(
                          Icons.phone_android_rounded,
                          color: mp.gold,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: mp.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: planCtrl,
                      style: TextStyle(
                        color: mp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        labelText: 'Interested Plan / Goal',
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          color: mp.textSecondary,
                        ),
                        prefixIcon: Icon(
                          Icons.track_changes_rounded,
                          color: mp.gold,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: mp.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: mp.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: planPresets.map((preset) {
                        return ActionChip(
                          backgroundColor: mp.cardSubtle,
                          side: BorderSide(
                            color: mp.gold.withValues(alpha: 0.35),
                          ),
                          label: Text(
                            preset,
                            style: TextStyle(
                              color: mp.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setModalState(() => planCtrl.text = preset);
                          },
                        );
                      }).toList(),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        style: TextStyle(
                          color: mp.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: mp.goldButton,
                          foregroundColor: mp.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          final name = nameCtrl.text.trim();
                          final digits =
                              phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                          if (name.isEmpty || digits.length != 10) {
                            HapticFeedback.heavyImpact();
                            setModalState(() {
                              errorText =
                                  'Enter visitor name and valid 10-digit mobile number.';
                            });
                            return;
                          }
                          HapticFeedback.mediumImpact();
                          bloc.add(
                            AddWalkInEnquiryEvent(
                              name: name,
                              phone: '+91$digits',
                              interestedPlan: planCtrl.text.trim().isEmpty
                                  ? '1-Month Regular'
                                  : planCtrl.text.trim(),
                              loggedByTrainer: state.loggedInTrainerName,
                            ),
                          );
                          Navigator.pop(ctx);
                          messenger.showSnackBar(
                            SnackBar(
                              backgroundColor: mp.snackBg,
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                'Walk-in lead "$name" logged!',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.bookmark_add_rounded, size: 19),
                        label: const Text(
                          'SAVE WALK-IN ENQUIRY',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          return BlocBuilder<SmartGymBloc, SmartGymState>(
            builder: (context, state) {
              final blockedBySub =
                  state.currentGym.subscription.isReadOnlyLocked();
              final q = _searchQuery.trim().toLowerCase();
              final expiringCount =
                  state.members.where((m) => m.daysLeft <= 5).length;
              final duesCount = state.members.where((m) => m.hasDue).length;
              final ptCount = state.members.where((m) => m.isPtClient).length;
              final filteredMembers = state.members.where((m) {
                final matchesFilter = switch (_memberFilter) {
                  'Expiring' => m.daysLeft <= 5,
                  'Dues' => m.hasDue,
                  'PT' => m.isPtClient,
                  _ => true,
                };
                if (!matchesFilter) return false;
                if (q.isEmpty) return true;
                return m.name.toLowerCase().contains(q) ||
                    m.phone.toLowerCase().contains(q);
              }).toList();
              final pendingEnquiries =
                  state.enquiries.where((e) => !e.converted).toList();
              final convertedEnquiryCount =
                  state.enquiries.length - pendingEnquiries.length;
              final visibleEnquiries = _showConvertedEnquiries
                  ? state.enquiries
                  : pendingEnquiries;

              return RefreshIndicator(
                color: p.gold,
                backgroundColor: p.card,
                onRefresh: () async {
                  context
                      .read<SmartGymBloc>()
                      .add(const RefreshGymDataEvent());
                  await Future<void>.delayed(
                    const Duration(milliseconds: 450),
                  );
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 32),
                  children: [
                    if (blockedBySub) ...[
                      Container(
                        key: const ValueKey('trainer_readonly_sub_banner'),
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: p.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_clock_rounded,
                              color: p.danger,
                              size: 18,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                'Subscription expired (Read-Only Mode).',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // 1. Cinematic Live In Floor Hero Card (First thing Trainer sees)
                    CredStaggeredItem(
                      index: 0,
                      child: Builder(
                        builder: (context) {
                          final maxCap = state.currentGym.maxCapacity <= 0
                              ? 60
                              : state.currentGym.maxCapacity;
                          final ratio =
                              (state.liveCrowd / maxCap).clamp(0.0, 1.0);
                          final gaugeColor =
                              ratio > 0.85 ? p.amber : p.accent;
                          final me = state.loggedInTrainerProfile;
                          final myTrainerIdx = me == null
                              ? -1
                              : state.trainers.indexWhere(
                                  (t) => state.isCurrentTrainerProfile(t),
                                );
                          final isOnDuty = me?.isOnDutyToday ?? false;
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: const ValueKey('trainer_live_floor_card'),
                              borderRadius: BorderRadius.circular(24),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                showLiveFloorSheet(context);
                              },
                              child: Container(
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFFFE9BA),
                                      Color(0xFFFFF6E2),
                                      Color(0xFFFFFFFF),
                                    ],
                                    stops: [0.0, 0.52, 1.0],
                                  ),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: const Color(0xFFE7CFA0),
                                    width: 1.1,
                                  ),
                                  boxShadow: p.cardShadow,
                                ),
                                child: Stack(
                                  children: [
                                    // Faint luxury gym watermark
                                    Positioned(
                                      right: -14,
                                      top: -12,
                                      child: Transform.rotate(
                                        angle: -0.25,
                                        child: Icon(
                                          Icons.fitness_center_rounded,
                                          size: 112,
                                          color: p.gold.withValues(alpha: 0.065),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        18,
                                        16,
                                        16,
                                        16,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        TweenAnimationBuilder<
                                                            double>(
                                                          key: ValueKey(
                                                            'live_dot_${state.liveCrowd}',
                                                          ),
                                                          tween: Tween(
                                                            begin: 0.55,
                                                            end: 1.0,
                                                          ),
                                                          duration:
                                                              const Duration(
                                                            milliseconds: 650,
                                                          ),
                                                          curve: Curves
                                                              .easeOutBack,
                                                          builder: (_, v, _) =>
                                                              Container(
                                                            width: 9,
                                                            height: 9,
                                                            decoration:
                                                                BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              color: gaugeColor,
                                                              boxShadow: [
                                                                BoxShadow(
                                                                  color: gaugeColor
                                                                      .withValues(
                                                                    alpha:
                                                                        0.45 *
                                                                            v,
                                                                  ),
                                                                  blurRadius:
                                                                      8 * v,
                                                                  spreadRadius:
                                                                      2.2 * v,
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 7,
                                                        ),
                                                        Flexible(
                                                          child: Text(
                                                            'LIVE IN FLOOR',
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 10,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w900,
                                                              letterSpacing:
                                                                  1.5,
                                                              color: gaugeColor,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 8),
                                                    Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .baseline,
                                                      textBaseline:
                                                          TextBaseline
                                                              .alphabetic,
                                                      children: [
                                                        Text(
                                                          '${state.liveCrowd}',
                                                          style: TextStyle(
                                                            fontSize: 34,
                                                            height: 1.0,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            color:
                                                                p.textPrimary,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          '/ $maxCap',
                                                          style: TextStyle(
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: p.textMuted,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 5),
                                                    Text(
                                                      '${state.membersInFloor.length} ${state.membersInFloor.length == 1 ? 'member' : 'members'} • ${state.trainersOnFloor.length} ${state.trainersOnFloor.length == 1 ? 'coach' : 'coaches'}',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: p.textSecondary,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 10),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets
                                                              .symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withValues(
                                                          alpha: 0.92,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(99),
                                                        border: Border.all(
                                                          color: gaugeColor
                                                              .withValues(
                                                            alpha: 0.35,
                                                          ),
                                                        ),
                                                      ),
                                                      child: Text(
                                                        'View Live Floor →',
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: gaugeColor,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              CredArcGauge(
                                                current: state.liveCrowd,
                                                max: maxCap,
                                                activeColor: gaugeColor,
                                              ),
                                            ],
                                          ),
                                          if (me != null) ...[
                                            const SizedBox(height: 12),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 11,
                                                vertical: 7.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.88,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: (isOnDuty
                                                          ? p.accent
                                                          : p.amber)
                                                      .withValues(alpha: 0.32),
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    isOnDuty
                                                        ? Icons.verified_rounded
                                                        : Icons
                                                            .qr_code_scanner_rounded,
                                                    size: 14.5,
                                                    color: isOnDuty
                                                        ? p.accent
                                                        : p.amber,
                                                  ),
                                                  const SizedBox(width: 7),
                                                  Expanded(
                                                    child: Text(
                                                      me.radarDutySubtitle,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: isOnDuty
                                                            ? p.accent
                                                            : p.amber,
                                                      ),
                                                    ),
                                                  ),
                                                  if (!isOnDuty &&
                                                      myTrainerIdx >= 0) ...[
                                                    const SizedBox(width: 8),
                                                    GestureDetector(
                                                      key: const ValueKey(
                                                        'trainer_hero_scan_duty_btn',
                                                      ),
                                                      onTap: () =>
                                                          TrainerAbsentRadarScreen
                                                              .runDutyQrCheckIn(
                                                        context,
                                                        state: state,
                                                        trainerIndex:
                                                            myTrainerIdx,
                                                      ),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 10,
                                                          vertical: 5,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: p.goldButton,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                        ),
                                                        child: Text(
                                                          'Scan Duty QR',
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            color: p.onAccent,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 2. Compact 2-Button Quick Actions Row
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: FilledButton.icon(
                              key: const ValueKey(
                                'trainer_quick_add_member_btn',
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: p.goldButton,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () =>
                                  _showAddMemberSheet(context, state),
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 17,
                              ),
                              label: const Text(
                                'Add Member',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: OutlinedButton.icon(
                              key: const ValueKey(
                                'trainer_quick_add_enquiry_btn',
                              ),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: p.card,
                                foregroundColor: p.gold,
                                side: BorderSide(
                                  color: p.gold.withValues(alpha: 0.55),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () =>
                                  _showAddEnquiryDialog(context, state),
                              icon: const Icon(
                                Icons.note_add_outlined,
                                size: 17,
                              ),
                              label: const Text(
                                'Walk-In',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'ALL GYM MEMBERS (${filteredMembers.length})',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const ValueKey('trainer_member_search_input'),
                      controller: _searchCtrl,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search members by name or phone...',
                        hintStyle: TextStyle(
                          color: p.textMuted,
                          fontSize: 12.5,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: p.gold,
                          size: 18,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: p.textMuted,
                                  size: 17,
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        isDense: true,
                        filled: true,
                        fillColor: p.card,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide(color: p.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide(color: p.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide(color: p.gold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      key: const ValueKey('trainer_member_filter_scroll'),
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 1,
                      ),
                      child: Row(
                        children: [
                          _buildMemberFilterChip(
                            p,
                            filterId: 'All',
                            label: 'All (${state.members.length})',
                          ),
                          const SizedBox(width: 8),
                          _buildMemberFilterChip(
                            p,
                            filterId: 'Expiring',
                            label: 'Expiring ($expiringCount)',
                          ),
                          const SizedBox(width: 8),
                          _buildMemberFilterChip(
                            p,
                            filterId: 'Dues',
                            label: 'Pending Dues ($duesCount)',
                          ),
                          const SizedBox(width: 8),
                          _buildMemberFilterChip(
                            p,
                            filterId: 'PT',
                            label: 'PT VIP ($ptCount)',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) {
                        final slide = Tween<Offset>(
                          begin: const Offset(0.03, 0),
                          end: Offset.zero,
                        ).animate(anim);
                        return FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: slide,
                            child: child,
                          ),
                        );
                      },
                      child: filteredMembers.isEmpty
                          ? CredEmptyState(
                              key: ValueKey(
                                'empty_${_memberFilter}_${_searchQuery.trim()}',
                              ),
                              icon: Icons.people_outline_rounded,
                              label: _searchQuery.trim().isNotEmpty
                                  ? 'No matching members.'
                                  : (_memberFilter != 'All'
                                      ? 'No members in $_memberFilter.'
                                      : 'No members enrolled yet.'),
                            )
                          : Column(
                              key: ValueKey('list_$_memberFilter'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: filteredMembers.map((GymMember m) {
                        final inFloor = m.isInFloorToday();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CredMetalCard(
                            glowColor: m.isExpired
                                ? p.danger
                                : (m.hasDue
                                    ? p.amber
                                    : (m.isPtClient ? p.gold : p.accent)),
                            padding: const EdgeInsets.all(15),
                            borderRadius: 18,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            m.respectfulName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 14.5,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            m.isPtClient
                                                ? '${m.planTitle} • Trainer: ${m.assignedTrainer}'
                                                : '${m.planTitle} • Expires: ${m.expiryDate}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      m.isExpired
                                          ? 'EXPIRED'
                                          : '${m.daysLeft}d left',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        color: m.isExpired
                                            ? p.danger
                                            : (m.daysLeft <= 5
                                                ? p.amber
                                                : p.accent),
                                      ),
                                    ),
                                  ],
                                ),
                                if (m.hasDue || m.isPtClient || inFloor) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (m.hasDue)
                                        _buildMemberStatusBadge(
                                          label: '₹${m.dueAmount} DUE',
                                          color: p.danger,
                                        ),
                                      if (m.isPtClient)
                                        _buildMemberStatusBadge(
                                          label: 'PT VIP',
                                          color: p.gold,
                                        ),
                                      if (inFloor)
                                        _buildMemberStatusBadge(
                                          label: 'IN FLOOR',
                                          color: p.accent,
                                        ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    InkWell(
                                      key: ValueKey(
                                          'trainer_member_whatsapp_${m.id}'),
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        if (m.hasDue) {
                                          MemberWhatsAppService.sendDueReminder(
                                            context: context,
                                            gymName: state.currentGym.name,
                                            member: m,
                                          );
                                        } else if (m.daysLeft <= 5) {
                                          MemberWhatsAppService
                                              .sendExpiryReminder(
                                            context: context,
                                            gymName: state.currentGym.name,
                                            member: m,
                                          );
                                        } else {
                                          MemberWhatsAppService.launchMessage(
                                            context: context,
                                            phone: m.phone,
                                            message:
                                                'Hi ${m.respectfulName}! Checking in from *${state.currentGym.name}*. See you on the gym floor for today\'s workout!',
                                          );
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: MemberWhatsAppService
                                              .whatsappGreen
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: MemberWhatsAppService
                                                .whatsappGreen
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.chat_rounded,
                                              size: 13.5,
                                              color: Color(0xFF15803D),
                                            ),
                                            SizedBox(width: 5),
                                            Text(
                                              'WhatsApp',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF15803D),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (m.hasDue)
                                      InkWell(
                                        key: ValueKey(
                                            'trainer_collect_due_${m.id}'),
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () {
                                          if (!_guardWritable(context, state)) {
                                            return;
                                          }
                                          HapticFeedback.mediumImpact();
                                          final duePaid = m.dueAmount;
                                          context.read<SmartGymBloc>().add(
                                                CollectMemberDueEvent(
                                                  memberId: m.id,
                                                  duePaid: duePaid,
                                                ),
                                              );
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              backgroundColor: p.snackBg,
                                              behavior:
                                                  SnackBarBehavior.floating,
                                              content: Text(
                                                '✅ Collected ₹$duePaid pending due from ${m.respectfulName}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accent
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: p.accent
                                                  .withValues(alpha: 0.4),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.payments_outlined,
                                                size: 13.5,
                                                color: p.accent,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                'Collect ₹${m.dueAmount}',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w900,
                                                  color: p.accent,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    InkWell(
                                      key: ValueKey(
                                          'trainer_renew_member_${m.id}'),
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        if (!_guardWritable(context, state)) {
                                          return;
                                        }
                                        showPartnerRenewMemberSheet(
                                          context,
                                          member: m,
                                          state: state,
                                        );
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.cardSubtle,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color:
                                                p.gold.withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.autorenew_rounded,
                                              size: 13.5,
                                              color: p.gold,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Renew Plan',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w900,
                                                color: p.gold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    ),

                    const SizedBox(height: 18),
                    // Walk-In Enquiries (After All Gym Members)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'WALK-IN ENQUIRIES',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                        if (convertedEnquiryCount > 0) ...[
                          const SizedBox(width: 8),
                          InkWell(
                            key: const ValueKey(
                                'trainer_enquiries_toggle_converted'),
                            borderRadius: BorderRadius.circular(99),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _showConvertedEnquiries =
                                    !_showConvertedEnquiries;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _showConvertedEnquiries
                                    ? p.gold.withValues(alpha: 0.14)
                                    : p.card,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: _showConvertedEnquiries
                                      ? p.gold
                                      : p.border,
                                ),
                              ),
                              child: Text(
                                _showConvertedEnquiries
                                    ? 'All (${state.enquiries.length})'
                                    : 'Pending (${pendingEnquiries.length})',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: _showConvertedEnquiries
                                      ? p.gold
                                      : p.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (state.enquiries.isEmpty)
                      const CredEmptyState(
                        icon: Icons.person_search_outlined,
                        label: 'No walk-in enquiries yet.',
                      )
                    else if (visibleEnquiries.isEmpty)
                      const CredEmptyState(
                        icon: Icons.check_circle_outline_rounded,
                        label: 'No pending enquiries.',
                      )
                    else
                      ...visibleEnquiries.map((enq) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CredMetalCard(
                            glowColor: enq.converted ? p.accent : p.gold,
                            padding: const EdgeInsets.all(15),
                            borderRadius: 18,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        enq.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14.5,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${enq.interestedPlan} • ${enq.timeLabel}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: p.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  key: ValueKey(
                                      'trainer_enquiry_whatsapp_${enq.id}'),
                                  tooltip: 'WhatsApp Follow-Up',
                                  style: IconButton.styleFrom(
                                    fixedSize: const Size(34, 34),
                                    padding: EdgeInsets.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    backgroundColor: MemberWhatsAppService
                                        .whatsappGreen
                                        .withValues(alpha: 0.12),
                                    foregroundColor: const Color(0xFF15803D),
                                    side: BorderSide(
                                      color: MemberWhatsAppService.whatsappGreen
                                          .withValues(alpha: 0.35),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    MemberWhatsAppService.launchMessage(
                                      context: context,
                                      phone: enq.phone,
                                      message:
                                          'Hi ${enq.name}! Following up from *${state.currentGym.name}* regarding your *${enq.interestedPlan}* enquiry. Let us know when you would like to drop in and get started!',
                                    );
                                  },
                                  icon:
                                      const Icon(Icons.chat_rounded, size: 16),
                                ),
                                const SizedBox(width: 6),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 8,
                                    ),
                                    backgroundColor: enq.converted
                                        ? p.bg
                                        : p.goldButton,
                                    foregroundColor: enq.converted
                                        ? p.textMuted
                                        : p.onAccent,
                                  ),
                                  onPressed: enq.converted
                                      ? null
                                      : () {
                                          HapticFeedback.selectionClick();
                                          _showAddMemberSheet(
                                            context,
                                            state,
                                            initialEnquiry: enq,
                                          );
                                        },
                                  child: Text(
                                    enq.converted ? 'Joined' : 'Convert Paid',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      color: enq.converted
                                          ? p.textMuted
                                          : p.onAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildMemberFilterChip(
    AppPalette p, {
    required String filterId,
    required String label,
  }) {
    final selected = _memberFilter == filterId;
    return Builder(
      builder: (chipContext) {
        return GestureDetector(
          key: ValueKey('trainer_member_filter_$filterId'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            if (_memberFilter != filterId) {
              setState(() => _memberFilter = filterId);
            }
            Scrollable.ensureVisible(
              chipContext,
              alignment: 0.5,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
            );
          },
          child: AnimatedScale(
            scale: selected ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 7.5,
              ),
              decoration: BoxDecoration(
                color: selected ? p.goldButton : p.card,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: selected ? p.goldButton : p.border,
                  width: selected ? 1.2 : 1.0,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: p.goldButton.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                  color: selected ? p.onAccent : p.textSecondary,
                ),
                child: Text(label, maxLines: 1),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMemberStatusBadge({
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
          color: color,
        ),
      ),
    );
  }
}
