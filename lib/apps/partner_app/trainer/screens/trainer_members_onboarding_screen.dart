import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../data/services/upi_proof_ocr_service.dart';
import '../../../../domain/models/gym_fee_plan.dart';
import '../../../../domain/models/gym_member.dart';
import '../../../../domain/models/gym_subscription.dart';
import '../../../../domain/models/walk_in_enquiry.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../../owner/screens/owner_audit_log_screen.dart';
import '../../owner/screens/owner_home_quick_sheets.dart';
import '../../owner/screens/partner_group_classes_screen.dart';
import '../../shared/upi_payment_proof_section.dart';
import 'trainer_absent_radar_screen.dart';
import 'trainer_profile_screen.dart';

enum TrainerFloorMode { combined, home, members }

class TrainerMembersOnboardingScreen extends StatefulWidget {
  final VoidCallback? onSwitchToRadarTab;
  final TrainerFloorMode mode;
  final ValueChanged<String>? onOpenMembersTab;
  final String? externalFilter;
  final int filterRevision;

  const TrainerMembersOnboardingScreen({
    super.key,
    this.onSwitchToRadarTab,
    this.mode = TrainerFloorMode.combined,
    this.onOpenMembersTab,
    this.externalFilter,
    this.filterRevision = 0,
  });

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
  bool _planStatusExpanded = false;

  @override
  void initState() {
    super.initState();
    if (widget.externalFilter != null && widget.externalFilter!.isNotEmpty) {
      _memberFilter = widget.externalFilter!;
    }
  }

  @override
  void didUpdateWidget(covariant TrainerMembersOnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filterRevision != oldWidget.filterRevision &&
        widget.externalFilter != null &&
        widget.externalFilter!.isNotEmpty) {
      setState(() => _memberFilter = widget.externalFilter!);
    }
  }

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
            'Gym plan paused • Ask your gym owner to renew.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      );
      return false;
    }
    return true;
  }

  static const List<String> _shortMonths = [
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

  String _formatShortDay(DateTime dt) =>
      '${dt.day} ${_shortMonths[dt.month - 1]}';

  String _titleCase(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  Widget _buildTrainerCanopyHeader(
    BuildContext context,
    AppPalette p,
    SmartGymState state,
  ) {
    final rawName = state.loggedInTrainerName.trim();
    final initial = rawName.isNotEmpty ? rawName[0].toUpperCase() : '';
    final isOnDuty = state.loggedInTrainerProfile?.isOnDuty ?? false;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Tooltip(
            message: 'My Profile',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('trainer_top_profile_btn'),
                customBorder: const CircleBorder(),
                onTap: () => TrainerProfileScreen.open(context),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.92),
                        border: Border.all(
                          color: p.gold.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF9C7020).withValues(alpha: 0.10),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: initial.isNotEmpty
                          ? Text(
                              initial,
                              style: TextStyle(
                                color: p.gold,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                              ),
                            )
                          : Icon(
                              Icons.person_rounded,
                              color: p.gold,
                              size: 20,
                            ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: isOnDuty
                              ? p.accent
                              : p.textMuted.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: p.bg,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (state.gyms.length <= 1)
                  Text(
                    _titleCase(state.currentGym.name),
                    key: const ValueKey('trainer_static_gym_title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      height: 1.15,
                      color: p.textPrimary,
                    ),
                  )
                else
                  DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: state.selectedGymIndex,
                      isDense: true,
                      isExpanded: true,
                      dropdownColor: p.card,
                      icon: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: p.textSecondary,
                        size: 20,
                      ),
                      items: List.generate(state.gyms.length, (index) {
                        final g = state.gyms[index];
                        final areaLabel = g.area.trim().isNotEmpty
                            ? ' · ${_titleCase(g.area)}'
                            : '';
                        return DropdownMenuItem<int>(
                          value: index,
                          child: Text(
                            '${_titleCase(g.name)}$areaLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                              color: p.textPrimary,
                            ),
                          ),
                        );
                      }),
                      onChanged: (idx) {
                        if (idx != null) {
                          HapticFeedback.selectionClick();
                          context
                              .read<SmartGymBloc>()
                              .add(SelectGymTenantEvent(idx));
                        }
                      },
                    ),
                  ),
                if (state.currentGym.area.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 12,
                        color: p.gold,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          _titleCase(state.currentGym.area),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeOverviewMetric({
    required AppPalette p,
    required IconData icon,
    required String label,
    required int count,
    required Color accent,
    required Color valueColor,
    required String targetFilter,
  }) {
    return Expanded(
      child: Material(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onOpenMembersTab?.call(targetFilter);
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.border),
              boxShadow: p.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 17, color: accent),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.north_east_rounded,
                      size: 14,
                      color: p.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 24,
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: valueColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickCircleAction({
    Key? key,
    required AppPalette p,
    required IconData icon,
    required String label,
    required Color accent,
    bool filled = false,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(16),
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: filled
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              accent == p.gold
                                  ? const Color(0xFFDC9E2A)
                                  : accent,
                              accent == p.gold
                                  ? const Color(0xFFB37610)
                                  : accent.withValues(alpha: 0.85),
                            ],
                          )
                        : null,
                    color: filled ? null : p.bg,
                    border: filled
                        ? Border.all(
                            color: Colors.white.withValues(alpha: 0.35),
                            width: 1.2,
                          )
                        : Border.all(
                            color: accent.withValues(alpha: 0.24),
                            width: 1,
                          ),
                    boxShadow: filled
                        ? [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.28),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: filled ? Colors.white : accent,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGymPlanStatusCard(AppPalette p, GymSubscription sub) {
    final phase = sub.phase();
    final isLocked = phase == SubscriptionPhase.lockedReadOnly;
    final accent = isLocked ? p.danger : p.amber;
    final expDate = sub.effectiveExpiryDate();
    final graceEndDate = expDate.add(
      const Duration(days: GymSubscription.graceDurationDays),
    );
    final graceLeft = sub.graceDaysRemaining();
    final firstLabel = sub.isTrial ? 'Trial' : 'Plan';
    final statusTitle = isLocked
        ? 'Plan paused'
        : (graceLeft == 1 ? '1d grace left' : '${graceLeft}d grace left');

    return Padding(
      key: const ValueKey('trainer_readonly_sub_banner'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _planStatusExpanded = !_planStatusExpanded);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$statusTitle · $firstLabel ${_formatShortDay(expDate)} → Grace ${_formatShortDay(graceEndDate)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _planStatusExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: accent,
                    ),
                  ],
                ),
                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 180),
                  crossFadeState: _planStatusExpanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(left: 14.5, top: 5),
                    child: Text(
                      isLocked
                          ? 'View-only mode. Ask your gym owner to renew.'
                          : 'Ask your gym owner to renew before editing pauses.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
    final ptAmountCtrl = TextEditingController();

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
            final baseFeePreview = int.tryParse(amountCtrl.text.trim()) ?? 0;
            final ptFeePreview =
                isPt ? (int.tryParse(ptAmountCtrl.text.trim()) ?? 0) : 0;
            final feePreview = baseFeePreview + ptFeePreview;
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
                                if (isPt &&
                                    ptAmountCtrl.text.trim().isEmpty &&
                                    state.currentGym.ptFee > 0) {
                                  ptAmountCtrl.text =
                                      state.currentGym.ptFee.toString();
                                }
                              });
                            },
                          ),
                          if (isPt) ...[
                            if (state.trainers.isNotEmpty)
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
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: TextField(
                                controller: ptAmountCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => setModalState(() {}),
                                style: TextStyle(
                                  color: mp.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                                decoration: InputDecoration(
                                  labelText: 'Trainer Amount (₹)',
                                  hintText: 'e.g. 3000',
                                  prefixIcon: Icon(
                                    Icons.currency_rupee_rounded,
                                    size: 17,
                                    color: mp.gold,
                                  ),
                                  filled: true,
                                  fillColor: mp.card,
                                  isDense: true,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: mp.border),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: mp.border),
                                  ),
                                ),
                              ),
                            ),
                          ],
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
                          final baseFee = int.tryParse(amountCtrl.text.trim());
                          final ptAmount = isPt
                              ? (int.tryParse(ptAmountCtrl.text.trim()) ?? 0)
                              : 0;
                          final fee =
                              baseFee == null ? null : baseFee + ptAmount;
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
                          // TODO: Re-enable with MemberWhatsAppService.showEnrollmentSuccessDialog once WhatsApp integration is ready.
                          // final enrolledMember = GymMember(
                          //   id: 'tmp',
                          //   name: name,
                          //   gender: selectedGender,
                          //   phone: '+91$digits',
                          //   planTitle: planLabel,
                          //   feePaid: fee,
                          //   dueAmount: due,
                          //   joinedDate: joinedStr,
                          //   expiryDate: expiryStr,
                          //   daysLeft: daysLeft,
                          //   assignedTrainer: isPt ? selectedTrainer : null,
                          //   isPtClient: isPt,
                          //   addedByTrainer: state.loggedInTrainerName,
                          //   paymentMode: paymentMode,
                          //   paymentReference: utr,
                          // );
                          HapticFeedback.mediumImpact();
                          bloc.add(
                            AddNewGymMemberEvent(
                              name: name,
                              gender: selectedGender,
                              phone: '+91$digits',
                              planTitle: planLabel,
                              feePaid: fee,
                              ptFeePaid: ptAmount,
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
                          // TODO: Re-enable WhatsApp Welcome Pass dialog once WhatsApp integration is ready.
                          // if (context.mounted) {
                          //   await MemberWhatsAppService
                          //       .showEnrollmentSuccessDialog(
                          //     context: context,
                          //     gymName: state.currentGym.name,
                          //     member: enrolledMember,
                          //     accentColor: mp.gold,
                          //   );
                          // }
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
              final subPhase = state.currentGym.subscription.phase();
              final showPlanStatusCard =
                  subPhase == SubscriptionPhase.lockedReadOnly ||
                      subPhase == SubscriptionPhase.gracePeriod;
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

              final topSafeInset = MediaQuery.paddingOf(context).top;
              final showCanopy = widget.mode != TrainerFloorMode.members;
              final showMembersList = widget.mode != TrainerFloorMode.home;
              final showEnquiries = widget.mode != TrainerFloorMode.members;
              return RefreshIndicator(
                color: p.gold,
                backgroundColor: p.card,
                edgeOffset: showCanopy ? topSafeInset + 8 : 8,
                onRefresh: () async {
                  context
                      .read<SmartGymBloc>()
                      .add(const RefreshGymDataEvent());
                  await Future<void>.delayed(
                    const Duration(milliseconds: 450),
                  );
                },
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: showCanopy,
                  child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.only(bottom: 104),
                  children: [
                    if (showCanopy)
                      // Seamless Clean Cream Hero (Apple / Equinox luxury minimal)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          topSafeInset + 14,
                          16,
                          4,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildTrainerCanopyHeader(context, p, state),
                            if (showPlanStatusCard)
                              _buildGymPlanStatusCard(
                                p,
                                state.currentGym.subscription,
                              ),
                            // 1. Sleek Minimal Live on Floor Card + 3 Floating Circular Quick Actions
                            CredStaggeredItem(
                              index: 0,
                              child: Builder(
                                builder: (context) {
                                  final maxCap =
                                      state.currentGym.maxCapacity <= 0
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
                                          (t) =>
                                              state.isCurrentTrainerProfile(t),
                                        );
                                  final isOnDuty = me?.isOnDutyToday ?? false;
                                  return Container(
                                    decoration: BoxDecoration(
                                      color: p.card,
                                      borderRadius: BorderRadius.circular(22),
                                      border: Border.all(color: p.border),
                                      boxShadow: p.cardShadow,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            key: const ValueKey(
                                              'trainer_live_floor_card',
                                            ),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(22),
                                            ),
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              showLiveFloorSheet(context);
                                            },
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                18,
                                                16,
                                                18,
                                                16,
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                Row(
                                        children: [
                                          TweenAnimationBuilder<double>(
                                            key: ValueKey(
                                              'live_dot_${state.liveCrowd}',
                                            ),
                                            tween: Tween(
                                              begin: 0.55,
                                              end: 1.0,
                                            ),
                                            duration: const Duration(
                                              milliseconds: 650,
                                            ),
                                            curve: Curves.easeOutBack,
                                            builder: (_, v, _) => Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: gaugeColor,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: gaugeColor
                                                        .withValues(
                                                      alpha: 0.45 * v,
                                                    ),
                                                    blurRadius: 7 * v,
                                                    spreadRadius: 1.8 * v,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              'Live on floor',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: p.textSecondary,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            'See all',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: p.gold,
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 17,
                                            color: p.gold,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              Text(
                                                '${state.liveCrowd}',
                                                style: TextStyle(
                                                  fontSize: 44,
                                                  height: 1.0,
                                                  letterSpacing: -1.6,
                                                  fontWeight: FontWeight.w900,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                  color: p.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                '/ $maxCap',
                                                style: TextStyle(
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w600,
                                                  color: p.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 4,
                                              ),
                                              child: Text(
                                                '${state.trainersOnFloor.length} ${state.trainersOnFloor.length == 1 ? 'coach' : 'coaches'}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.right,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: p.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: SizedBox(
                                          height: 5,
                                          child: Stack(
                                            children: [
                                              Container(
                                                width: double.infinity,
                                                color: p.bg,
                                              ),
                                              FractionallySizedBox(
                                                widthFactor: ratio,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: gaugeColor,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      99,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                 
                                    // 3 Clean Circular Quick Actions inside the unified card
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        10,
                                        0,
                                        10,
                                        20,
                                      ),
                                      child: Row(
                                        children: [
                                          if (me != null)
                                            _buildQuickCircleAction(
                                              key: !isOnDuty &&
                                                      myTrainerIdx >= 0
                                                  ? const ValueKey(
                                                      'trainer_hero_scan_duty_btn',
                                                    )
                                                  : null,
                                              p: p,
                                              icon: isOnDuty
                                                  ? Icons.verified_rounded
                                                  : Icons
                                                      .qr_code_scanner_rounded,
                                              label: isOnDuty
                                                  ? 'On Duty'
                                                  : 'Duty QR',
                                              accent:
                                                  isOnDuty ? p.accent : p.gold,
                                              filled: !isOnDuty,
                                              onTap: !isOnDuty &&
                                                      myTrainerIdx >= 0
                                                  ? () =>
                                                      TrainerAbsentRadarScreen
                                                          .runDutyQrCheckIn(
                                                        context,
                                                        state: state,
                                                        trainerIndex:
                                                            myTrainerIdx,
                                                      )
                                                  : null,
                                            ),
                                          _buildQuickCircleAction(
                                            key: const ValueKey(
                                              'trainer_quick_add_member_btn',
                                            ),
                                            p: p,
                                            icon:
                                                Icons.person_add_alt_1_rounded,
                                            label: 'Add Member',
                                            accent: p.gold,
                                            onTap: () => _showAddMemberSheet(
                                              context,
                                              state,
                                            ),
                                          ),
                                          _buildQuickCircleAction(
                                            key: const ValueKey(
                                              'trainer_quick_add_enquiry_btn',
                                            ),
                                            p: p,
                                            icon: Icons.directions_walk_rounded,
                                            label: 'Walk-In',
                                            accent: p.gold,
                                            onTap: () => _showAddEnquiryDialog(
                                              context,
                                              state,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                        },
                      ),
                    ),
                          ],
                        ),
                      ),
                    // Main content below the hero (or standalone Members tab)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        showCanopy ? 16 : 12,
                        16,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    if (!showMembersList) ...[
                      if (state.gymClasses.isNotEmpty) ...[
                        Builder(
                          builder: (_) {
                            final todayCount = state.gymClasses
                                .where(
                                  (c) => c.runsOnWeekday(DateTime.now().weekday),
                                )
                                .length;
                            final totalCount = state.gymClasses.length;
                            final label = todayCount > 0
                                ? 'Group Classes · $todayCount today'
                                : 'Group Classes · $totalCount active';
                            return Material(
                              color: p.card,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                key: const ValueKey(
                                  'trainer_floor_group_classes_strip',
                                ),
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  PartnerGroupClassesScreen.open(context);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.self_improvement_rounded,
                                        size: 18,
                                        color: p.gold,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'View',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: p.gold,
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 17,
                                        color: p.gold,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        'Members Overview',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildHomeOverviewMetric(
                            p: p,
                            icon: Icons.people_alt_rounded,
                            label: 'Total Members',
                            count: state.members.length,
                            accent: p.gold,
                            valueColor: p.textPrimary,
                            targetFilter: 'All',
                          ),
                          const SizedBox(width: 10),
                          _buildHomeOverviewMetric(
                            p: p,
                            icon: Icons.schedule_rounded,
                            label: 'Expiring Soon',
                            count: expiringCount,
                            accent: p.amber,
                            valueColor:
                                expiringCount > 0 ? p.amber : p.textPrimary,
                            targetFilter: 'Expiring',
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _buildHomeOverviewMetric(
                            p: p,
                            icon: Icons.account_balance_wallet_outlined,
                            label: 'Pending Dues',
                            count: duesCount,
                            accent: p.danger,
                            valueColor:
                                duesCount > 0 ? p.danger : p.textPrimary,
                            targetFilter: 'Dues',
                          ),
                          const SizedBox(width: 10),
                          _buildHomeOverviewMetric(
                            p: p,
                            icon: Icons.workspace_premium_rounded,
                            label: 'PT VIP',
                            count: ptCount,
                            accent: p.gold,
                            valueColor: ptCount > 0 ? p.gold : p.textPrimary,
                            targetFilter: 'PT',
                          ),
                        ],
                      ),
                    ],
                    if (showMembersList) ...[
                      SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          'Members',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: p.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.gold.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${filteredMembers.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: p.gold,
                            ),
                          ),
                        ),
                        if (widget.mode == TrainerFloorMode.members) ...[
                          const Spacer(),
                          Material(
                            color: p.goldButton,
                            borderRadius: BorderRadius.circular(99),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(99),
                              onTap: () => _showAddMemberSheet(context, state),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.add_rounded,
                                      size: 14,
                                      color: p.onAccent,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      'Add',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: p.onAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF9C7020)
                                .withValues(alpha: 0.06),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: TextField(
                        key: const ValueKey('trainer_member_search_input'),
                        controller: _searchCtrl,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search members or phone',
                          hintStyle: TextStyle(
                            color: p.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: p.gold,
                            size: 19,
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
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(99),
                            borderSide: BorderSide(color: p.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(99),
                            borderSide: BorderSide(color: p.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(99),
                            borderSide: BorderSide(
                              color: p.gold,
                              width: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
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
                    ],

                    if (showEnquiries) ...[
                    const SizedBox(height: 20),
                    // Walk-In Enquiries (After All Gym Members)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Walk-in Enquiries',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: p.textSecondary,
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
                        ],
                      ),
                    ),
                  ],
                ),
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
