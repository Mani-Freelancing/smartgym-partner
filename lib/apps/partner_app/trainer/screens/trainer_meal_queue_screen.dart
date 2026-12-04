import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../domain/models/gym_member.dart';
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

              final visibleMeals = state.mealQueue.asMap().entries.where((e) {
                if (!isStrict || me == null || myPtClientNames.isEmpty) {
                  return true;
                }
                final itemName = e.value.memberName.trim().toLowerCase();
                return myPtClientNames.any(
                  (cn) => itemName.contains(cn) || cn.contains(itemName),
                );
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
                      '1-TAP VIP MEAL PLATE REVIEW QUEUE',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (visibleMeals.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          isStrict && me != null
                              ? 'No meal plates waiting from your assigned PT clients yet.'
                              : 'No VIP meal plates waiting for review right now.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      ...visibleMeals.map((entry) {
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
                                      child: Text(
                                        'Reviewed: "$status"',
                                        style: TextStyle(
                                          color: p.accent,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    )
                                  else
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
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '15-DAY PT CLIENT BODY WEIGHT LOG',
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
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            key: const ValueKey('trainer_pt_filter_mine'),
                            label: Text('My PT Clients (${myPtClients.length})'),
                            selected: !_showAllPtClients,
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              setState(() => _showAllPtClients = false);
                            },
                          ),
                          ChoiceChip(
                            key: const ValueKey('trainer_pt_filter_all'),
                            label: Text(
                              'All PT Clients (${allPtClients.length})',
                            ),
                            selected: _showAllPtClients,
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              setState(() => _showAllPtClients = true);
                            },
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (visiblePtClients.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          isStrict && me != null
                              ? 'No PT clients assigned to ${me.name} yet.'
                              : 'No active PT VIP clients yet.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14.5,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Current Weight: ${m.currentWeightKg} kg  •  ${m.assignedTrainer}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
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
