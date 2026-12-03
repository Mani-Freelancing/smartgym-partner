import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cred_neopop_widgets.dart';
import '../../../data/services/member_whatsapp_service.dart';
import '../../../data/services/upi_proof_ocr_service.dart';
import '../../../domain/models/gym_fee_plan.dart';
import '../../../domain/models/gym_member.dart';
import '../../../domain/models/walk_in_enquiry.dart';
import '../../../domain/services/pt_split_calculator.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';
import '../../../shared_bloc/smart_gym_state.dart';
import '../shared/upi_payment_proof_section.dart';
import 'screens/owner_subscription_screen.dart';

class OwnerAddMemberScreen extends StatefulWidget {
  final WalkInEnquiry? initialEnquiry;

  const OwnerAddMemberScreen({super.key, this.initialEnquiry});

  /// Pushes [OwnerAddMemberScreen] pre-filled with a [WalkInEnquiry] so the
  /// Owner verifies exact fee paid, pending due, payment mode, and UPI proof
  /// before converting the visitor into an active paid member.
  static Future<void> openForEnquiry(
    BuildContext context,
    WalkInEnquiry enquiry,
  ) {
    final bloc = context.read<SmartGymBloc>();
    if (!OwnerSubscriptionScreen.guardWriteAccess(
      context,
      bloc.state,
      actionLabel: 'convert walk-in leads',
    )) {
      return Future<void>.value();
    }
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: OwnerAddMemberScreen(initialEnquiry: enquiry),
        ),
      ),
    );
  }

  @override
  State<OwnerAddMemberScreen> createState() => _OwnerAddMemberScreenState();
}

class _OwnerAddMemberScreenState extends State<OwnerAddMemberScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _dueCtrl = TextEditingController(text: '0');
  final _weightCtrl = TextEditingController(text: '70.0');
  final _joinDateCtrl = TextEditingController();

  int _months = 1;
  GymFeePlan? _selectedPlan;
  MemberGender? _selectedGender;
  bool _isPt = false;
  String _paymentMode = 'Cash'; // 'Cash' | 'Online'
  String _paymentProofBase64 = '';
  Uint8List? _paymentProofBytes;
  UpiProofExtraction _ocrExtraction = const UpiProofExtraction();
  DateTime _joiningDate = DateTime.now();
  String? _selectedTrainer;
  String? _errorText;
  bool _amountEditedManually = false;

  static const _monthNames = [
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

  @override
  void initState() {
    super.initState();
    final state = context.read<SmartGymBloc>().state;
    final gym = state.currentGym;
    if (gym.gymAudience == 'Men Only') {
      _selectedGender = MemberGender.male;
    } else if (gym.gymAudience == 'Women Only') {
      _selectedGender = MemberGender.female;
    }
    final enq = widget.initialEnquiry;

    if (enq != null) {
      _nameCtrl.text = GymMember.capitalizeName(enq.name);
      final digits = enq.phone.replaceAll(RegExp(r'\D'), '');
      _phoneCtrl.text = digits.length >= 10
          ? digits.substring(digits.length - 10)
          : digits;

      final rawPlan = enq.interestedPlan.trim();
      final matchedPlan = gym.effectiveFeePlans
          .where(
            (pl) => rawPlan.toLowerCase().startsWith(pl.name.toLowerCase()),
          )
          .firstOrNull;
      if (matchedPlan != null) {
        _selectedPlan = matchedPlan;
        _months = matchedPlan.durationMonths ?? 1;
        _isPt = matchedPlan.includesPt;
        _amountCtrl.text = matchedPlan.price.toString();
      } else {
        final inferredPt =
            RegExp(r'\bpt\b', caseSensitive: false).hasMatch(rawPlan);
        final fallbackPlan = GymFeePlan.matchPlanForDuration(
              gym.effectiveFeePlans,
              months: 1,
              isPt: inferredPt,
            ) ??
            GymFeePlan.resolveDefaultRegularPlan(gym.effectiveFeePlans);
        _selectedPlan = fallbackPlan;
        _months = fallbackPlan?.durationMonths ?? 1;
        _isPt = inferredPt || (fallbackPlan?.includesPt ?? false);
        _amountCtrl.text = (fallbackPlan?.price ??
                (_isPt ? gym.ptFee : gym.monthlyFee))
            .toString();
      }

      if (_isPt && state.trainers.isNotEmpty) {
        final matchedTrainer = state.trainers
            .where(
              (t) =>
                  t.name.trim().toLowerCase() ==
                  enq.loggedByTrainer.trim().toLowerCase(),
            )
            .firstOrNull;
        _selectedTrainer = (matchedTrainer ?? state.trainers.first).name;
      }
    } else {
      final defaultPlan =
          GymFeePlan.resolveDefaultRegularPlan(gym.effectiveFeePlans);
      _selectedPlan = defaultPlan;
      _months = defaultPlan?.durationMonths ?? 1;
      _isPt = defaultPlan?.includesPt ?? false;
      _amountCtrl.text = (defaultPlan?.price ?? gym.monthlyFee).toString();
    }
    _joinDateCtrl.text = _toInputDate(_joiningDate);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _dueCtrl.dispose();
    _weightCtrl.dispose();
    _joinDateCtrl.dispose();
    super.dispose();
  }

  String _toInputDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  void _recalculateSuggestedAmount(SmartGymState state) {
    if (_amountEditedManually) return;
    if (_selectedPlan != null) {
      _amountCtrl.text = _selectedPlan!.price.toString();
      return;
    }
    final exactMatch = GymFeePlan.matchPriceForDuration(
      state.currentGym.effectiveFeePlans,
      months: _months,
      isPt: _isPt,
    );
    if (exactMatch != null) {
      _amountCtrl.text = exactMatch.toString();
      return;
    }
    final perMonth = _isPt ? state.currentGym.ptFee : state.currentGym.monthlyFee;
    _amountCtrl.text = (perMonth * _months).toString();
  }

  DateTime get _expiryDate {
    final plan = _selectedPlan;
    if (plan != null && plan.durationMonths == null) {
      return _joiningDate.add(Duration(days: plan.durationDays));
    }
    return DateTime(
      _joiningDate.year,
      _joiningDate.month + _months,
      _joiningDate.day,
    );
  }

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')} ${_monthNames[dt.month - 1]} ${dt.year}';

  Future<void> _pickJoiningDate() async {
    HapticFeedback.selectionClick();
    final p = AppPalette.light;
    final picked = await showDatePicker(
      context: context,
      initialDate: _joiningDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: AppTheme.lightTheme.copyWith(
            colorScheme: ColorScheme.light(
              primary: p.gold,
              onPrimary: p.onAccent,
              surface: p.card,
              onSurface: p.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _joiningDate = picked;
        _joinDateCtrl.text = _toInputDate(picked);
      });
    }
  }

  Future<void> _submit(BuildContext submitContext, SmartGymState state) async {
    final name = GymMember.capitalizeName(_nameCtrl.text);
    final digits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final fee = int.tryParse(_amountCtrl.text.trim());
    final due = int.tryParse(_dueCtrl.text.trim()) ?? 0;
    final weight = double.tryParse(_weightCtrl.text.trim()) ?? 70.0;

    if (name.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _errorText = 'Enter member full name.');
      return;
    }
    if (_selectedGender == null) {
      HapticFeedback.heavyImpact();
      setState(() => _errorText = 'Please select member gender.');
      return;
    }
    if (digits.length != 10) {
      HapticFeedback.heavyImpact();
      setState(() => _errorText = 'Enter a valid 10-digit mobile number.');
      return;
    }
    if (fee == null || fee < 0 || due < 0) {
      HapticFeedback.heavyImpact();
      setState(() => _errorText = 'Enter valid fee and due amounts.');
      return;
    }
    final utr = _paymentMode == 'Online' ? _ocrExtraction.utr.trim() : '';
    if (_paymentMode == 'Online') {
      if (_paymentProofBase64.isEmpty) {
        HapticFeedback.heavyImpact();
        setState(() {
          _errorText = 'Please upload payment screenshot for Online payment.';
        });
        return;
      }
      final effectiveOcr = UpiProofOcrService.refineForExpectedAmount(
        _ocrExtraction,
        fee,
      );
      final audit = UpiProofOcrService.auditProof(
        extracted: effectiveOcr,
        enteredAmount: fee,
        existingMembers: state.members,
      );
      if (audit.isBlocked) {
        HapticFeedback.heavyImpact();
        setState(() => _errorText = null);
        return;
      }
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final daysLeft = _expiryDate.difference(today).inDays;
    final planLabel = _selectedPlan?.name ??
        '$_months ${_months == 1 ? 'Month' : 'Months'} ${_isPt ? 'PT VIP' : 'Regular'}';
    final trainerName = _isPt
        ? (_selectedTrainer ??
            (state.trainers.isNotEmpty ? state.trainers.first.name : null))
        : null;
    final isJoiningToday = _joiningDate.year == today.year &&
        _joiningDate.month == today.month &&
        _joiningDate.day == today.day;
    final joinedStr = isJoiningToday
        ? GymMember.formatDateTimeLabel(now)
        : _formatDate(_joiningDate);
    final expiryStr = _formatDate(_expiryDate);
    final enrolledMember = GymMember(
      id: 'tmp',
      name: name,
      gender: _selectedGender!.value,
      phone: '+91$digits',
      planTitle: planLabel,
      feePaid: fee,
      dueAmount: due,
      joinedDate: joinedStr,
      expiryDate: expiryStr,
      daysLeft: daysLeft,
      assignedTrainer: trainerName,
      isPtClient: _isPt,
      addedByTrainer: 'Owner (${state.currentGym.headTrainer})',
      currentWeightKg: weight.clamp(20.0, 300.0),
      paymentMode: _paymentMode,
      paymentReference: utr,
    );

    HapticFeedback.mediumImpact();
    context.read<SmartGymBloc>().add(
          AddNewGymMemberEvent(
            name: name,
            gender: _selectedGender!.value,
            phone: '+91$digits',
            planTitle: planLabel,
            feePaid: fee,
            dueAmount: due,
            daysValid: daysLeft,
            isPtClient: _isPt,
            assignedTrainer: trainerName,
            addedByTrainer: 'Owner (${state.currentGym.headTrainer})',
            joinedDate: joinedStr,
            expiryDate: expiryStr,
            currentWeightKg: weight.clamp(20.0, 300.0),
            paymentMode: _paymentMode,
            paymentReference: utr,
            paymentProofBase64:
                _paymentMode == 'Online' ? _paymentProofBase64 : '',
            convertedFromEnquiryId: widget.initialEnquiry?.id,
          ),
        );

    final p = AppPalette.of(submitContext);
    await MemberWhatsAppService.showEnrollmentSuccessDialog(
      context: submitContext,
      gymName: state.currentGym.name,
      member: enrolledMember,
      accentColor: p.gold,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: BlocBuilder<SmartGymBloc, SmartGymState>(
        builder: (context, state) {
          final p = AppPalette.of(context);
          final gym = state.currentGym;
          final feePreview = int.tryParse(_amountCtrl.text.trim()) ?? 0;
          final duePreview = int.tryParse(_dueCtrl.text.trim()) ?? 0;
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final daysLeft = _expiryDate.difference(today).inDays;
          final planBadgeColor = _isPt ? p.cyan : p.accent;

          return Scaffold(
            backgroundColor: p.bg,
            appBar: AppBar(
              backgroundColor: p.bg,
              foregroundColor: p.textPrimary,
              title: Text(
                widget.initialEnquiry != null
                    ? 'Convert Walk-In Lead'
                    : 'Enroll Paid Member',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
            ),
            body: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.initialEnquiry != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: p.cardSubtle,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: p.gold.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_rounded,
                            size: 18,
                            color: p.gold,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Enquired for ${widget.initialEnquiry!.interestedPlan}. Verify gender, exact fee collected, due balance & payment proof below.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  // 1. Live Membership Summary Card
                  CredMetalCard(
                    glowColor: _isPt ? p.cyan : p.gold,
                    enableShimmer: true,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              gym.name.toUpperCase(),
                              style: TextStyle(
                                color: p.gold,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: planBadgeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                _isPt ? 'PT VIP PLAN' : 'REGULAR PLAN',
                                style: TextStyle(
                                  color: planBadgeColor,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '₹$feePreview',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.8,
                              ),
                            ),
                            if (duePreview > 0) ...[
                              const SizedBox(width: 10),
                              Text(
                                '+ ₹$duePreview due',
                                style: TextStyle(
                                  color: p.amber,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$_months ${_months == 1 ? 'Month' : 'Months'} • ${_formatDate(_joiningDate)} → ${_formatDate(_expiryDate)} ($daysLeft days)',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (_nameCtrl.text.trim().isNotEmpty ||
                            _selectedGender != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (_selectedGender != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: p.gold.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _selectedGender!.label.toUpperCase(),
                                    style: TextStyle(
                                      color: p.gold,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: Text(
                                  GymMember(
                                    id: 'preview',
                                    name: _nameCtrl.text.trim().isEmpty
                                        ? 'New Member'
                                        : _nameCtrl.text.trim(),
                                    gender: _selectedGender?.value ?? '',
                                    phone: '',
                                    planTitle: '',
                                    feePaid: 0,
                                    joinedDate: '',
                                    expiryDate: '',
                                    daysLeft: 0,
                                    isPtClient: false,
                                    addedByTrainer: '',
                                  ).respectfulName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 2. Member Details
                  const _SectionLabel('MEMBER DETAILS'),
                  const SizedBox(height: 10),
                  _PremiumField(
                    fieldKey: const ValueKey('enroll_name_input'),
                    controller: _nameCtrl,
                    label: 'Full Name',
                    hint: 'e.g. Rahul Sharma',
                    icon: Icons.person_outline_rounded,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: _PremiumField(
                          fieldKey: const ValueKey('enroll_phone_input'),
                          controller: _phoneCtrl,
                          label: 'Mobile Number',
                          hint: '98490 00000',
                          icon: Icons.phone_android_rounded,
                          prefixText: '+91 ',
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          formatters: [FilteringTextInputFormatter.digitsOnly],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: _PremiumField(
                          controller: _weightCtrl,
                          label: 'Weight (kg)',
                          hint: '70.0',
                          icon: Icons.monitor_weight_outlined,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Gender',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Respectful salutation (Mr. / Ms. / Mx.)',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: MemberGender.values.map((g) {
                      return _GenderChip(
                        key: ValueKey('gender_chip_${g.name}'),
                        gender: g,
                        selected: _selectedGender == g,
                        onTap: () => setState(() {
                          _selectedGender = g;
                          if (_errorText == 'Please select member gender.') {
                            _errorText = null;
                          }
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),

                  // 3. Gym Packages + Plan Duration
                  const _SectionLabel('MEMBERSHIP PLAN & DURATION'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: gym.effectiveFeePlans.map((plan) {
                      final selected = _selectedPlan?.id == plan.id;
                      return GestureDetector(
                        key: ValueKey('fee_plan_chip_${plan.id}'),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _selectedPlan = plan;
                            _months = plan.durationMonths ?? 1;
                            _isPt = plan.includesPt;
                            _amountEditedManually = false;
                            _amountCtrl.text = plan.price.toString();
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? p.gold.withValues(alpha: 0.14)
                                : p.card,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected ? p.gold : p.border,
                            ),
                          ),
                          child: Text(
                            '${plan.name} • ₹${plan.price}',
                            style: TextStyle(
                              color: selected ? p.gold : p.textSecondary,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Custom Months',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              onPressed: _months > 1
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _months--;
                                        _selectedPlan =
                                            GymFeePlan.matchPlanForDuration(
                                          gym.effectiveFeePlans,
                                          months: _months,
                                          isPt: _isPt,
                                        );
                                        _recalculateSuggestedAmount(state);
                                      });
                                    }
                                  : null,
                              icon: Icon(
                                Icons.remove_circle_outline_rounded,
                                color: p.gold,
                              ),
                            ),
                            SizedBox(
                              width: 36,
                              child: Text(
                                '$_months',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: _months < 36
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _months++;
                                        _selectedPlan =
                                            GymFeePlan.matchPlanForDuration(
                                          gym.effectiveFeePlans,
                                          months: _months,
                                          isPt: _isPt,
                                        );
                                        _recalculateSuggestedAmount(state);
                                      });
                                    }
                                  : null,
                              icon: Icon(
                                Icons.add_circle_outline_rounded,
                                color: p.gold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 4. Amount & Joining Date
                  const _SectionLabel('PAYMENT & JOINING DATE'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _PremiumField(
                          controller: _amountCtrl,
                          label: 'Amount Paid (₹)',
                          hint: '1500',
                          icon: Icons.currency_rupee_rounded,
                          keyboardType: TextInputType.number,
                          formatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (_) => setState(() {
                            _amountEditedManually = true;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _joinDateCtrl,
                          readOnly: true,
                          onTap: _pickJoiningDate,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Joining Date',
                            hintText: '18/11/2026',
                            labelStyle: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                            hintStyle: TextStyle(color: p.textMuted),
                            suffixIcon: IconButton(
                              tooltip: 'Pick from Calendar',
                              icon: Icon(
                                Icons.calendar_today_rounded,
                                color: p.gold,
                                size: 18,
                              ),
                              onPressed: _pickJoiningDate,
                            ),
                            filled: true,
                            fillColor: p.card,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: p.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: p.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: p.gold),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _PremiumField(
                    controller: _dueCtrl,
                    label: 'Pending Due / Balance (₹) • Optional',
                    hint: '0 (if paid in full)',
                    icon: Icons.pending_actions_rounded,
                    keyboardType: TextInputType.number,
                    formatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),

                  // 5. Personal Training Toggle + Trainer Selector
                  Builder(
                    builder: (context) {
                      final activeTrainer = state.trainers.isNotEmpty
                          ? state.trainers.firstWhere(
                              (t) => t.name == _selectedTrainer,
                              orElse: () => state.trainers.first,
                            )
                          : null;
                      final splitPct = activeTrainer?.commissionPercent ?? 0;
                      final splitPreview = (_isPt && activeTrainer != null)
                          ? PtSplitCalculator.computeMemberSplit(
                              member: GymMember(
                                id: 'preview',
                                name: '',
                                phone: '',
                                planTitle: '',
                                feePaid: feePreview,
                                joinedDate: '',
                                expiryDate: '',
                                daysLeft: 0,
                                assignedTrainer: activeTrainer.name,
                                isPtClient: true,
                                addedByTrainer: '',
                              ),
                              trainers: state.trainers,
                              gym: gym,
                            )
                          : null;

                      final ptSubtitle = !_isPt
                          ? (activeTrainer != null
                              ? 'Assign a coach ($splitPct% split) & unlock meal tracking'
                              : 'Assign a personal trainer & unlock meal tracking')
                          : activeTrainer == null
                              ? 'Personal training & meal tracking included'
                              : (gym.ptSplitExcludesBaseFee
                                  ? 'Base ₹${gym.monthlyFee} Owner • $splitPct% split on PT add-on'
                                  : 'Coach gets $splitPct% • Owner gets ${100 - splitPct}% & meal tracking');

                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _isPt
                                ? p.gold.withValues(alpha: 0.45)
                                : p.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              key: const ValueKey('enroll_pt_switch'),
                              contentPadding: EdgeInsets.zero,
                              activeThumbColor: p.gold,
                              title: Text(
                                'Personal Training (PT VIP)',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                ptSubtitle,
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                              value: _isPt,
                              onChanged: (v) {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _isPt = v;
                                  _selectedPlan =
                                      GymFeePlan.matchPlanForDuration(
                                    gym.effectiveFeePlans,
                                    months: _months,
                                    isPt: _isPt,
                                  );
                                  _recalculateSuggestedAmount(state);
                                });
                              },
                            ),
                            if (_isPt && state.trainers.isNotEmpty) ...[
                              Divider(color: p.divider, height: 8),
                              DropdownButtonFormField<String>(
                                key: const ValueKey(
                                  'enroll_pt_trainer_dropdown',
                                ),
                                initialValue: _selectedTrainer ??
                                    state.trainers.first.name,
                                isExpanded: true,
                                dropdownColor: p.card,
                                decoration: InputDecoration(
                                  labelText: 'Assign Personal Trainer',
                                  labelStyle: TextStyle(color: p.textSecondary),
                                  border: InputBorder.none,
                                ),
                                items: state.trainers
                                    .map(
                                      (t) => DropdownMenuItem<String>(
                                        value: t.name,
                                        child: Text(
                                          '${t.name} (${t.commissionPercent}% PT)',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) =>
                                    setState(() => _selectedTrainer = val),
                              ),
                              if (splitPreview != null && feePreview > 0) ...[
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    gym.ptSplitExcludesBaseFee &&
                                            splitPreview.baseOwnerKeep > 0
                                        ? 'Split Preview: Owner ₹${splitPreview.ownerShare} (incl. ₹${splitPreview.baseOwnerKeep} base)  |  ${activeTrainer!.name} ₹${splitPreview.trainerShare}'
                                        : 'Split Preview: Owner ₹${splitPreview.ownerShare}  |  ${activeTrainer!.name} ₹${splitPreview.trainerShare}',
                                    key: const ValueKey(
                                      'enroll_pt_split_preview',
                                    ),
                                    style: TextStyle(
                                      color: p.gold,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 22),

                  // 6. Payment Mode (Cash vs Online + Screenshot)
                  const _SectionLabel('PAYMENT MODE & PROOF'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _ModeChip(
                          label: 'Cash',
                          icon: Icons.payments_rounded,
                          selected: _paymentMode == 'Cash',
                          accent: p.accent,
                          onTap: () => setState(() {
                            _paymentMode = 'Cash';
                            _errorText = null;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ModeChip(
                          label: 'Online / UPI',
                          icon: Icons.qr_code_2_rounded,
                          selected: _paymentMode == 'Online',
                          accent: p.gold,
                          onTap: () => setState(() {
                            _paymentMode = 'Online';
                            _errorText = null;
                          }),
                        ),
                      ),
                    ],
                  ),
                  if (_paymentMode == 'Online') ...[
                    const SizedBox(height: 12),
                    UpiPaymentProofSection(
                      proofBytes: _paymentProofBytes,
                      ocrExtraction: _ocrExtraction,
                      enteredAmount: feePreview,
                      existingMembers: state.members,
                      accentColor: p.gold,
                      onProofSelected: (result) {
                        setState(() {
                          _paymentProofBytes = result.bytes;
                          _paymentProofBase64 = result.base64;
                          _ocrExtraction = result.ocr;
                          _errorText = null;
                        });
                      },
                      onError: (msg) => setState(() => _errorText = msg),
                    ),
                  ],

                  if (_errorText != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _errorText!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const ValueKey('enroll_submit_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.goldButton,
                        foregroundColor: p.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => _submit(context, state),
                      icon: const Icon(Icons.verified_rounded, size: 20),
                      label: Text(
                        widget.initialEnquiry != null
                            ? 'VERIFY & CONVERT TO MEMBER'
                            : 'ENROLL PAID MEMBER',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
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
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Text(
      text,
      style: TextStyle(
        color: p.textMuted,
        fontSize: 10.5,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.5,
      ),
    );
  }
}

class _PremiumField extends StatelessWidget {
  final Key? fieldKey;
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final String? prefixText;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final int? maxLength;
  final List<TextInputFormatter>? formatters;
  final ValueChanged<String>? onChanged;

  const _PremiumField({
    this.fieldKey,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.prefixText,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.maxLength,
    this.formatters,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      maxLength: maxLength,
      inputFormatters: formatters,
      onChanged: onChanged,
      style: TextStyle(
        color: p.textPrimary,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
      ),
      decoration: InputDecoration(
        counterText: '',
        labelText: label,
        hintText: hint,
        prefixText: prefixText,
        prefixStyle: TextStyle(
          color: p.gold,
          fontWeight: FontWeight.w800,
        ),
        prefixIcon: Icon(icon, color: p.gold, size: 19),
        labelStyle: TextStyle(color: p.textSecondary, fontSize: 12.5),
        hintStyle: TextStyle(color: p.textMuted),
        filled: true,
        fillColor: p.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.gold),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : p.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : p.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: selected ? accent : p.textMuted),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? accent : p.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GenderChip extends StatelessWidget {
  static const Map<MemberGender, IconData> _icons = {
    MemberGender.male: Icons.male_rounded,
    MemberGender.female: Icons.female_rounded,
    MemberGender.transgender: Icons.transgender_rounded,
  };

  final MemberGender gender;
  final bool selected;
  final VoidCallback onTap;

  const _GenderChip({
    super.key,
    required this.gender,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = p.gold;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.14) : p.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : p.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _icons[gender] ?? Icons.person_outline_rounded,
              size: 17,
              color: selected ? accent : p.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              '${gender.label} (${gender.honorific})',
              style: TextStyle(
                color: selected ? accent : p.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
