import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../domain/models/gym_member.dart';
import '../../../../domain/models/meal_review_item.dart';
import '../../../../domain/services/pt_split_calculator.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';

class TrainerMealQueueScreen extends StatefulWidget {
  const TrainerMealQueueScreen({super.key});

  @override
  State<TrainerMealQueueScreen> createState() => _TrainerMealQueueScreenState();
}

class _TrainerMealQueueScreenState extends State<TrainerMealQueueScreen> {
  bool _showAllPtClients = false;
  String _mealFilter = 'All';

  void _showCustomMealFeedbackSheet(
    BuildContext context,
    int mealIndex,
    MealReviewItem item,
  ) {
    final bloc = context.read<SmartGymBloc>();
    final feedbackCtrl =
        TextEditingController(text: item.trainerFeedback ?? '');
    String? errorText;
    const suggestions = [
      '+1 Scoop Whey',
      'Add Green Veggies',
      'Drink 3L Water',
      'Clean Macros!',
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppPalette.of(context).card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => AppTheme.ensureOwnerLight(
        sheetCtx,
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            final sp = AppPalette.of(ctx);
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, bottomInset + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: sp.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Custom Diet Feedback • ${item.memberName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: sp.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.mealDescription} (${item.macros})',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: sp.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: suggestions.map((tip) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final current = feedbackCtrl.text.trim();
                          feedbackCtrl.text =
                              current.isEmpty ? tip : '$current • $tip';
                          feedbackCtrl.selection = TextSelection.collapsed(
                            offset: feedbackCtrl.text.length,
                          );
                          setSheetState(() => errorText = null);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5.5,
                          ),
                          decoration: BoxDecoration(
                            color: sp.cardSubtle,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: sp.gold.withValues(alpha: 0.38),
                            ),
                          ),
                          child: Text(
                            '+ $tip',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: sp.gold,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('trainer_custom_meal_input'),
                    controller: feedbackCtrl,
                    maxLines: 2,
                    maxLength: 300,
                    onChanged: (_) {
                      if (errorText != null) {
                        setSheetState(() => errorText = null);
                      }
                    },
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: sp.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Type custom macro, portion, or hydration advice...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: sp.textMuted,
                      ),
                      filled: true,
                      fillColor: sp.bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: sp.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: sp.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: sp.gold),
                      ),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      errorText!,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: sp.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton.icon(
                      key: const ValueKey('trainer_custom_meal_send_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: sp.goldButton,
                        foregroundColor: sp.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      onPressed: () {
                        final text = feedbackCtrl.text.trim();
                        if (text.isEmpty) {
                          HapticFeedback.heavyImpact();
                          setSheetState(() {
                            errorText = 'Please enter diet feedback first.';
                          });
                          return;
                        }
                        HapticFeedback.mediumImpact();
                        bloc.add(
                          ReviewClientMealEvent(
                            mealIndex: mealIndex,
                            feedback: text,
                          ),
                        );
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text(
                        'Send Coach Feedback',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _showWeightLogDialog(BuildContext context, GymMember member) {
    final bloc = context.read<SmartGymBloc>();
    final weightCtrl = TextEditingController(
      text: (member.currentWeightKg - 0.8).clamp(20.0, 300.0).toStringAsFixed(1),
    );
    String? weightError;

    showDialog(
      context: context,
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) {
            final dp = AppPalette.of(ctx);
            final parsed = double.tryParse(weightCtrl.text.trim());
            final delta = parsed != null ? parsed - member.currentWeightKg : null;
            return AlertDialog(
              backgroundColor: dp.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: dp.border),
              ),
              title: Text(
                '15-Day Body Check • ${member.respectfulName}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: dp.textPrimary,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Previous Weight: ${member.currentWeightKg} kg',
                    style: TextStyle(fontSize: 12.5, color: dp.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('trainer_weight_input'),
                    controller: weightCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() => weightError = null),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: dp.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: 'New Weight (kg)',
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        color: dp.textSecondary,
                      ),
                      filled: true,
                      fillColor: dp.bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: dp.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: dp.border),
                      ),
                      isDense: true,
                    ),
                  ),
                  if (delta != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Delta: ${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)} kg',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: delta <= 0 ? dp.accent : dp.gold,
                      ),
                    ),
                  ],
                  if (weightError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      key: const ValueKey('trainer_weight_error'),
                      weightError!,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: dp.danger,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      color: dp.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  key: const ValueKey('trainer_save_weight_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: dp.goldButton,
                    foregroundColor: dp.onAccent,
                  ),
                  onPressed: () {
                    final w = double.tryParse(weightCtrl.text.trim());
                    if (w == null || w < 20.0 || w > 300.0) {
                      HapticFeedback.heavyImpact();
                      setDialogState(() {
                        weightError =
                            'Enter a valid weight between 20 and 300 kg.';
                      });
                      return;
                    }
                    bloc.add(
                      UpdateMemberWeightEvent(
                        memberId: member.id,
                        newWeightKg: w,
                      ),
                    );
                    Navigator.pop(ctx);
                  },
                  child: const Text(
                    'Save Weight',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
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
              final allPtClients = state.ptMembers;
              final me = state.loggedInTrainerProfile;
              final isStrict = state.currentGym.strictTrainerMode;

              final myPtClients = me == null
                  ? allPtClients
                  : allPtClients
                      .where(
                        (m) =>
                            (m.assignedTrainer ?? '').trim().toLowerCase() ==
                            me.name.trim().toLowerCase(),
                      )
                      .toList();

              final visiblePtClients = (me == null)
                  ? allPtClients
                  : (isStrict || !_showAllPtClients
                      ? myPtClients
                      : allPtClients);

              final myPtClientNames =
                  myPtClients.map((m) => m.name.trim().toLowerCase()).toSet();

              final roleMeals = state.mealQueue.asMap().entries.where((e) {
                if (!isStrict || me == null || myPtClientNames.isEmpty) {
                  return true;
                }
                final itemName = e.value.memberName.trim().toLowerCase();
                return myPtClientNames.any(
                  (cn) => itemName.contains(cn) || cn.contains(itemName),
                );
              }).toList();
              final pendingMealCount = roleMeals
                  .where((e) => (e.value.trainerFeedback ?? '').trim().isEmpty)
                  .length;
              final reviewedMealCount = roleMeals.length - pendingMealCount;
              final visibleMeals = roleMeals.where((e) {
                final hasReply =
                    (e.value.trainerFeedback ?? '').trim().isNotEmpty;
                return switch (_mealFilter) {
                  'Pending' => !hasReply,
                  'Reviewed' => hasReply,
                  _ => true,
                };
              }).toList();

              final myEstimatedShare = me == null
                  ? 0
                  : myPtClients.fold<int>(
                      0,
                      (sum, m) =>
                          sum +
                          PtSplitCalculator.computeMemberSplit(
                            member: m,
                            trainers: state.trainers,
                            gym: state.currentGym,
                          ).trainerShare,
                    );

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
                    if (me != null) ...[
                      Container(
                        key: const ValueKey('trainer_pt_summary_card'),
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8EB),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.38),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'MY PT CLIENTS & SPLIT',
                                    style: TextStyle(
                                      color: p.gold,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${myPtClients.length} Clients • ${me.commissionPercent}% PT Split',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: p.card,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'EST. SHARE',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  Text(
                                    '₹$myEstimatedShare',
                                    style: TextStyle(
                                      color: p.accent,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text(
                      'MEAL REVIEW QUEUE',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SingleChildScrollView(
                      key: const ValueKey('trainer_meal_filter_scroll'),
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 1,
                      ),
                      child: Row(
                        children: [
                          _buildMealFilterChip(
                            p,
                            filterId: 'All',
                            label: 'All (${roleMeals.length})',
                          ),
                          const SizedBox(width: 8),
                          _buildMealFilterChip(
                            p,
                            filterId: 'Pending',
                            label: 'Pending ($pendingMealCount)',
                          ),
                          const SizedBox(width: 8),
                          _buildMealFilterChip(
                            p,
                            filterId: 'Reviewed',
                            label: 'Reviewed ($reviewedMealCount)',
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
                      child: visibleMeals.isEmpty
                          ? CredEmptyState(
                              key: ValueKey('empty_meal_$_mealFilter'),
                              icon: Icons.restaurant_menu_outlined,
                              label: roleMeals.isNotEmpty &&
                                      _mealFilter != 'All'
                                  ? 'No ${_mealFilter.toLowerCase()} meals.'
                                  : 'No meals to review.',
                            )
                          : Column(
                              key: ValueKey('meals_$_mealFilter'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: visibleMeals.map((entry) {
                        final i = entry.key;
                        final item = entry.value;
                        final status = item.trainerFeedback;
                        final hasReply =
                            status != null && status.trim().isNotEmpty;
                        return CredStaggeredItem(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: CredMetalCard(
                              glowColor: p.gold,
                              padding: const EdgeInsets.all(18),
                              borderRadius: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        flex: 5,
                                        child: Text(
                                          item.memberName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 14.5,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        flex: 4,
                                        child: Text(
                                          item.timeLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: p.textMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.mealDescription,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.macros,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.gold,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  if (hasReply)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.accent.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Reviewed: "$status"',
                                              style: TextStyle(
                                                color: p.accent,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          InkWell(
                                            key: ValueKey(
                                                'trainer_meal_edit_btn_$i'),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              _showCustomMealFeedbackSheet(
                                                context,
                                                i,
                                                item,
                                              );
                                            },
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              child: Text(
                                                'Edit',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w900,
                                                  color: p.gold,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            _buildQuickReplyChip(
                                              context,
                                              p,
                                              i,
                                              'Great Protein',
                                            ),
                                            const SizedBox(width: 8),
                                            _buildQuickReplyChip(
                                              context,
                                              p,
                                              i,
                                              '+2 Eggs',
                                            ),
                                            const SizedBox(width: 8),
                                            _buildQuickReplyChip(
                                              context,
                                              p,
                                              i,
                                              'Less Rice',
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        InkWell(
                                          key: ValueKey(
                                              'trainer_meal_custom_btn_$i'),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            _showCustomMealFeedbackSheet(
                                              context,
                                              i,
                                              item,
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 8,
                                              horizontal: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: p.card,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: p.border,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.edit_note_rounded,
                                                  size: 15,
                                                  color: p.textSecondary,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  'Custom Reply',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: p.textSecondary,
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
                          ),
                        );
                      }).toList(),
                    ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'PT CLIENT WEIGHT LOG',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                        if (me != null && isStrict)
                          Container(
                            key: const ValueKey('trainer_pt_strict_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.gold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'MY CLIENTS ONLY',
                              style: TextStyle(
                                color: p.gold,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (me != null && !isStrict) ...[
                      const SizedBox(height: 4),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 1,
                        ),
                        child: Row(
                          children: [
                            _buildPtClientScopeChip(
                              p,
                              chipKey: const ValueKey('trainer_pt_filter_mine'),
                              label: 'My PT Clients (${myPtClients.length})',
                              selected: !_showAllPtClients,
                              onTap: () =>
                                  setState(() => _showAllPtClients = false),
                            ),
                            const SizedBox(width: 8),
                            _buildPtClientScopeChip(
                              p,
                              chipKey: const ValueKey('trainer_pt_filter_all'),
                              label: 'All PT Clients (${allPtClients.length})',
                              selected: _showAllPtClients,
                              onTap: () =>
                                  setState(() => _showAllPtClients = true),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (visiblePtClients.isEmpty)
                      CredEmptyState(
                        icon: Icons.fitness_center_outlined,
                        label: isStrict && me != null
                            ? 'No PT clients assigned.'
                            : 'No PT clients yet.',
                      )
                    else
                      ...visiblePtClients.map((GymMember m) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CredMetalCard(
                          glowColor: p.accent,
                          padding: const EdgeInsets.all(16),
                          borderRadius: 18,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                      'Current Weight: ${m.currentWeightKg} kg  •  ${m.assignedTrainer}',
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
                              const SizedBox(width: 6),
                              IconButton(
                                key: ValueKey('trainer_pt_whatsapp_${m.id}'),
                                tooltip: 'WhatsApp PT Check-In',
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
                                  final coachLabel = me?.name ??
                                      (m.assignedTrainer ??
                                          state.currentGym.name);
                                  MemberWhatsAppService.launchMessage(
                                    context: context,
                                    phone: m.phone,
                                    message:
                                        'Hi ${m.respectfulName}! PT check-in from Coach $coachLabel at *${state.currentGym.name}*. How is your meal plan & recovery going today?',
                                  );
                                },
                                icon: const Icon(Icons.chat_rounded, size: 16),
                              ),
                              const SizedBox(width: 6),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 8,
                                  ),
                                  backgroundColor: p.cardSubtle,
                                  side: BorderSide(
                                    color: p.gold.withValues(alpha: 0.4),
                                  ),
                                ),
                                onPressed: () =>
                                    _showWeightLogDialog(context, m),
                                child: Text(
                                  'Log Weight',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: p.gold,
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

  Widget _buildMealFilterChip(
    AppPalette p, {
    required String filterId,
    required String label,
  }) {
    final selected = _mealFilter == filterId;
    return Builder(
      builder: (chipContext) {
        return GestureDetector(
          key: ValueKey('trainer_meal_filter_$filterId'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            if (_mealFilter != filterId) {
              setState(() => _mealFilter = filterId);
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
                vertical: 7,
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

  Widget _buildPtClientScopeChip(
    AppPalette p, {
    required Key chipKey,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Builder(
      builder: (chipContext) {
        return GestureDetector(
          key: chipKey,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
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
                vertical: 7,
              ),
              decoration: BoxDecoration(
                color: selected ? p.cyan : p.card,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: selected ? p.cyan : p.border,
                  width: selected ? 1.2 : 1.0,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: p.cyan.withValues(alpha: 0.24),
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

  Widget _buildQuickReplyChip(
    BuildContext context,
    AppPalette p,
    int index,
    String reply,
  ) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          context.read<SmartGymBloc>().add(
                ReviewClientMealEvent(mealIndex: index, feedback: reply),
              );
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9.5, horizontal: 4),
          decoration: BoxDecoration(
            color: p.cardSubtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.gold.withValues(alpha: 0.35)),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                reply,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: p.gold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
