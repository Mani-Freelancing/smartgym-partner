import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/logout_confirm_dialog.dart';
import '../../../data/services/owner_report_export_service.dart';
import '../../../domain/models/gym_subscription.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';
import '../../../shared_bloc/smart_gym_state.dart';
import '../trainer/screens/trainer_absent_radar_screen.dart';
import 'owner_add_member_screen.dart';
import 'owner_gym_settings_sheet.dart';
import 'owner_qr_poster_screen.dart';
import 'owner_register_import_screen.dart';
import 'screens/owner_announcements_screen.dart';
import 'screens/owner_subscription_screen.dart';
import 'screens/owner_trainer_attendance_screen.dart';
import 'screens/partner_group_classes_screen.dart';

class OwnerDrawer extends StatelessWidget {
  const OwnerDrawer({super.key});

  void _showAddTrainerSheet(BuildContext context) {
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final p = AppPalette.light;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final specCtrl =
        TextEditingController(text: 'Floor & Transformation Coach');
    final commCtrl = TextEditingController(text: '50');
    String selectedSlot = 'Morning (6–10 AM)';
    String? errorText;

    const presets = [
      'Floor & Transformation Coach',
      'Strength & Hypertrophy',
      'Fat Loss & Conditioning',
      'CrossFit & Mobility',
    ];
    const slots = [
      'Morning (6–10 AM)',
      'Afternoon (12–4 PM)',
      'Evening (5–9:30 PM)',
      'Full Day',
    ];
    const commPresets = [30, 40, 50, 60, 100];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        reverseDuration: Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Theme(
        data: AppTheme.lightTheme,
        child: StatefulBuilder(
          builder: (ctx, setModalState) => Padding(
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
                        color: p.border,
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
                          color: p.cyan.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.person_add_alt_1_rounded,
                          color: p.cyan,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add Trainer by Phone',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 17.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Grants instant Trainer Portal access on OTP login',
                              style: TextStyle(
                                color: p.textSecondary,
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
                      color: p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      labelText: 'Trainer Full Name',
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                      floatingLabelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.cyan,
                      ),
                      hintText: 'e.g. Coach Vikram',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: p.textMuted,
                      ),
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                        color: p.cyan,
                        size: 18,
                      ),
                      filled: true,
                      fillColor: p.cardSubtle,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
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
                      color: p.textPrimary,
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
                        color: p.cyan,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      labelText: 'Mobile Number',
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                      floatingLabelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.cyan,
                      ),
                      hintText: '98490 00000',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: p.textMuted,
                      ),
                      prefixIcon: Icon(
                        Icons.phone_android_rounded,
                        color: p.cyan,
                        size: 18,
                      ),
                      filled: true,
                      fillColor: p.cardSubtle,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: specCtrl,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      labelText: 'Specialty / Category',
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textSecondary,
                      ),
                      floatingLabelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.cyan,
                      ),
                      hintText: 'e.g. Strength & Fat Loss Coach',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: p.textMuted,
                      ),
                      prefixIcon: Icon(
                        Icons.fitness_center_rounded,
                        color: p.cyan,
                        size: 18,
                      ),
                      filled: true,
                      fillColor: p.cardSubtle,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets.map((preset) {
                      return ActionChip(
                        backgroundColor: p.cardSubtle,
                        side: BorderSide(
                          color: p.cyan.withValues(alpha: 0.35),
                        ),
                        label: Text(
                          preset,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setModalState(() => specCtrl.text = preset);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'DUTY SHIFT SLOT',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: slots.map((slot) {
                      final sel = selectedSlot == slot;
                      return ChoiceChip(
                        label: Text(
                          slot,
                          style: TextStyle(
                            color: sel ? p.onAccent : p.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        selected: sel,
                        selectedColor: p.goldButton,
                        backgroundColor: p.cardSubtle,
                        side: BorderSide(
                          color: sel ? p.goldButton : p.border,
                        ),
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          setModalState(() => selectedSlot = slot);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'TRAINER PT COMMISSION (%)',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 96,
                        child: TextField(
                          key: const ValueKey('add_trainer_comm_input'),
                          controller: commCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) =>
                              setModalState(() => errorText = null),
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w900,
                          ),
                          decoration: InputDecoration(
                            suffixText: '%',
                            filled: true,
                            fillColor: p.cardSubtle,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: commPresets.map((pctPreset) {
                            final currentPct =
                                int.tryParse(commCtrl.text.trim()) ?? 50;
                            final sel = currentPct == pctPreset;
                            return ChoiceChip(
                              key: ValueKey('add_trainer_comm_$pctPreset'),
                              label: Text('$pctPreset%'),
                              selected: sel,
                              selectedColor: p.cyan,
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: sel ? p.onAccent : p.textSecondary,
                              ),
                              backgroundColor: p.cardSubtle,
                              side: BorderSide(
                                color: sel ? p.cyan : p.border,
                              ),
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                setModalState(() {
                                  commCtrl.text = '$pctPreset';
                                  errorText = null;
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: TextStyle(
                        color: p.danger,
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
                        backgroundColor: p.cyan,
                        foregroundColor: p.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        final name = nameCtrl.text.trim();
                        final digits =
                            phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
                        final commPct = int.tryParse(commCtrl.text.trim());
                        if (name.isEmpty || digits.length != 10) {
                          HapticFeedback.heavyImpact();
                          setModalState(() {
                            errorText =
                                'Enter trainer name and valid 10-digit mobile number.';
                          });
                          return;
                        }
                        if (commPct == null || commPct < 0 || commPct > 100) {
                          HapticFeedback.heavyImpact();
                          setModalState(() {
                            errorText = 'Commission % must be between 0 and 100.';
                          });
                          return;
                        }
                        HapticFeedback.mediumImpact();
                        bloc.add(
                          AddTrainerToGymEvent(
                            name: name,
                            phone: '+91$digits',
                            specialty: specCtrl.text.trim().isEmpty
                                ? 'Floor & Transformation Coach'
                                : specCtrl.text.trim(),
                            shiftSlot: selectedSlot,
                            commissionPercent: commPct,
                          ),
                        );
                        Navigator.pop(ctx);
                        messenger.showSnackBar(
                          SnackBar(
                            backgroundColor: p.cyan,
                            content: Text(
                              '$name (+91$digits) added! They can now log in via OTP.',
                              style: TextStyle(
                                color: p.onAccent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.check_circle_rounded, size: 19),
                      label: const Text(
                        'ADD TRAINER TO GYM',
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
          ),
        ),
      ),
    );
  }

  void _showRemovedModal(BuildContext context, SmartGymState state) {
    final p = AppPalette.light;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(minWidth: double.infinity),
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Text(
                  'Removed Staff & Members (${state.removedRecords.length})',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                if (state.removedRecords.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No removed trainers or members yet.',
                      style: TextStyle(color: p.textMuted),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: state.removedRecords.length,
                      itemBuilder: (_, i) {
                        final r = state.removedRecords[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.person_remove_rounded,
                            color: p.danger,
                          ),
                          title: Text(
                            r.name,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${r.phone.isNotEmpty ? '${r.phone} • ' : ''}${r.details}',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          trailing: Text(
                            r.type.toUpperCase(),
                            style: TextStyle(
                              color: p.danger,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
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
              final gym = state.currentGym;
              final sub = gym.subscription;
              final phase = sub.phase();
              final daysLeft = sub.daysRemaining();
              final isAlert = phase == SubscriptionPhase.gracePeriod ||
                  phase == SubscriptionPhase.lockedReadOnly;
              return Drawer(
                backgroundColor: p.card,
                child: SafeArea(
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                        decoration: BoxDecoration(
                          color: p.bg,
                          border: Border(
                            bottom: BorderSide(color: p.border),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.gold.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'OWNER CEO CONTROL',
                                    style: TextStyle(
                                      color: p.gold,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.3,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    Navigator.pop(context);
                                    OwnerSubscriptionScreen.open(context);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (isAlert
                                              ? p.danger
                                              : phase == SubscriptionPhase.active
                                                  ? p.accent
                                                  : p.gold)
                                          .withValues(alpha: 0.13),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      daysLeft >= 0
                                          ? '${sub.planBadgeLabel} • ${daysLeft}d left'
                                          : '${sub.planBadgeLabel} • RENEW',
                                      style: TextStyle(
                                        color: isAlert
                                            ? p.danger
                                            : phase == SubscriptionPhase.active
                                                ? p.accent
                                                : p.gold,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.7,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              gym.name,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (gym.area.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                gym.area,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(0, 6, 0, 12),
                          children: [
                            const _DrawerSectionHeader('ADMISSIONS & MEMBERS'),
                            _DrawerItem(
                              icon: Icons.group_add_rounded,
                              color: p.gold,
                              title: 'Enroll Paid Member',
                              subtitle: 'Single admission, dues & WhatsApp pass',
                              onTap: () {
                                final nav = Navigator.of(context);
                                final bloc = context.read<SmartGymBloc>();
                                nav.pop();
                                if (!OwnerSubscriptionScreen.guardWriteAccess(
                                  context,
                                  state,
                                  actionLabel: 'enroll paid members',
                                )) {
                                  return;
                                }
                                nav.push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: bloc,
                                      child: const OwnerAddMemberScreen(),
                                    ),
                                  ),
                                );
                              },
                            ),
                            _DrawerItem(
                              icon: Icons.document_scanner_rounded,
                              color: p.gold,
                              title: 'Import From Register / CSV',
                              subtitle: 'AI photo scan or Excel upload',
                              onTap: () {
                                final nav = Navigator.of(context);
                                final bloc = context.read<SmartGymBloc>();
                                nav.pop();
                                if (!OwnerSubscriptionScreen.guardWriteAccess(
                                  context,
                                  state,
                                  actionLabel: 'import member registers',
                                )) {
                                  return;
                                }
                                nav.push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: bloc,
                                      child: const OwnerRegisterImportScreen(),
                                    ),
                                  ),
                                );
                              },
                            ),
                            Divider(color: p.divider, height: 18),
                            const _DrawerSectionHeader('STAFF & TEAM'),
                            _DrawerItem(
                              icon: Icons.person_add_alt_1_rounded,
                              color: p.cyan,
                              title: 'Add Trainer by Phone',
                              subtitle: 'Direct OTP Trainer Portal access',
                              onTap: () {
                                Navigator.pop(context);
                                if (!OwnerSubscriptionScreen.guardWriteAccess(
                                  context,
                                  state,
                                  actionLabel: 'add trainers',
                                )) {
                                  return;
                                }
                                _showAddTrainerSheet(context);
                              },
                            ),
                            _DrawerItem(
                              icon: Icons.qr_code_2_rounded,
                              color: p.cyan,
                              title: 'Staff Invite QR',
                              subtitle: 'Shareable QR for trainers to join',
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: context.read<SmartGymBloc>(),
                                      child: const OwnerQrPosterScreen(
                                        type: QrPosterType.invite,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            _DrawerItem(
                              icon: Icons.history_rounded,
                              color: p.gold,
                              title: 'Trainer Login History',
                              subtitle: state.trainerAttendanceLogs.isEmpty
                                  ? 'Check-in & login times across dates'
                                  : '${state.trainerAttendanceLogs.length} saved check-in & login logs',
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: context.read<SmartGymBloc>(),
                                      child:
                                          const OwnerTrainerAttendanceScreen(),
                                    ),
                                  ),
                                );
                              },
                            ),
                            Divider(color: p.divider, height: 18),
                            const _DrawerSectionHeader('GYM SETUP & CHECK-IN'),
                            _DrawerItem(
                              icon: Icons.storefront_rounded,
                              color: p.gold,
                              title: 'Gym Door Check-In QR',
                              subtitle: 'Printable QR poster for floor desk',
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: context.read<SmartGymBloc>(),
                                      child: const OwnerQrPosterScreen(
                                        type: QrPosterType.duty,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            _DrawerItem(
                              key: const ValueKey(
                                'drawer_item_machine_qrs_radar',
                              ),
                              icon: Icons.qr_code_2_rounded,
                              color: p.gold,
                              title: 'Machine QRs & Radar',
                              subtitle:
                                  '${state.machineGuides.length} machine videos • At-Risk Radar',
                              onTap: () {
                                final bloc = context.read<SmartGymBloc>();
                                Navigator.pop(context);
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider.value(
                                      value: bloc,
                                      child: Scaffold(
                                        backgroundColor: p.bg,
                                        appBar: AppBar(
                                          backgroundColor: p.bg,
                                          foregroundColor: p.textPrimary,
                                          surfaceTintColor: Colors.transparent,
                                          title: Text(
                                            'Machine QRs & Radar',
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w800,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                        ),
                                        body: const TrainerAbsentRadarScreen(),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            _DrawerItem(
                              key: const ValueKey('drawer_item_group_classes'),
                              icon: Icons.self_improvement_rounded,
                              color: p.gold,
                              title: 'Group Classes',
                              subtitle: state.gymClasses.isEmpty
                                  ? 'Zumba, Yoga, HIIT & workshops (Optional)'
                                  : '${state.gymClasses.length} ${state.gymClasses.length == 1 ? 'class' : 'classes'} active',
                              onTap: () {
                                Navigator.pop(context);
                                PartnerGroupClassesScreen.open(context);
                              },
                            ),
                            _DrawerItem(
                              key: const ValueKey('drawer_item_announcements'),
                              icon: Icons.campaign_rounded,
                              color: p.gold,
                              title: 'Offers & Updates',
                              subtitle: state.announcements
                                      .where((a) => a.isActive)
                                      .isEmpty
                                  ? 'Post offers, posters & notices to members'
                                  : '${state.announcements.where((a) => a.isActive).length} active in Customer App',
                              onTap: () {
                                Navigator.pop(context);
                                OwnerAnnouncementsScreen.open(context);
                              },
                            ),
                            _DrawerItem(
                              icon: Icons.tune_rounded,
                              color: p.gold,
                              title: 'Fees, Capacity & GPS Lock',
                              subtitle:
                                  '₹${gym.monthlyFee}/mo • ₹${gym.ptFee} PT • ${!gym.requireGpsCheckIn ? 'QR Only' : gym.hasLocation ? 'GPS ${gym.checkInRadiusMeters}m' : 'Set GPS / Maps Link'}',
                              onTap: () {
                                Navigator.pop(context);
                                showOwnerGymSettingsSheet(context, state);
                              },
                            ),
                            Divider(color: p.divider, height: 18),
                            const _DrawerSectionHeader('RECORDS & BILLING'),
                            _DrawerItem(
                              icon: Icons.person_remove_rounded,
                              color: p.danger,
                              title: 'Removed Staff & Members',
                              subtitle:
                                  '${state.removedRecords.length} total recorded',
                              onTap: () {
                                Navigator.pop(context);
                                _showRemovedModal(context, state);
                              },
                            ),
                            _DrawerItem(
                              key: const ValueKey('drawer_item_subscription'),
                              icon: Icons.workspace_premium_rounded,
                              color: isAlert ? p.danger : p.gold,
                              title: 'Subscription & Billing',
                              subtitle: sub.statusSummary(),
                              onTap: () {
                                Navigator.pop(context);
                                OwnerSubscriptionScreen.open(context);
                              },
                            ),
                            _DrawerItem(
                              key: const ValueKey('drawer_item_export_report'),
                              icon: Icons.ios_share_rounded,
                              color: p.accent,
                              title: 'Export Members & Report',
                              subtitle: 'Share CSV (Excel) or printable PDF',
                              onTap: () {
                                Navigator.pop(context);
                                showModalBottomSheet<void>(
                                  context: context,
                                  constraints: const BoxConstraints(
                                    minWidth: double.infinity,
                                  ),
                                  backgroundColor: p.card,
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(24),
                                    ),
                                  ),
                                  builder: (ctx) => Theme(
                                    data: AppTheme.lightTheme,
                                    child: SafeArea(
                                      top: false,
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          18,
                                          12,
                                          18,
                                          18,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Center(
                                              child: Container(
                                                width: 36,
                                                height: 4,
                                                margin: const EdgeInsets.only(
                                                  bottom: 14,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.border,
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                              ),
                                            ),
                                            Text(
                                              'Export ${gym.name} Report',
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              'Includes ${state.members.length} members • Name, Phone, Plan, Paid, Dues, Mode, Dates & PT Coach',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.2,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            _ExportOptionCard(
                                              icon: Icons.table_chart_rounded,
                                              color: p.accent,
                                              title:
                                                  'CSV Spreadsheet (Excel / Sheets)',
                                              subtitle:
                                                  'Best for Excel, Google Sheets & WhatsApp backup',
                                              p: p,
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                OwnerReportExportService
                                                    .exportCsv(
                                                  gym: gym,
                                                  members: state.members,
                                                );
                                              },
                                            ),
                                            const SizedBox(height: 8),
                                            _ExportOptionCard(
                                              icon:
                                                  Icons.picture_as_pdf_rounded,
                                              color: p.gold,
                                              title:
                                                  'Printable A4 PDF Statement',
                                              subtitle:
                                                  'Revenue summary header + clean formatted table',
                                              p: p,
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                OwnerReportExportService
                                                    .exportPdf(
                                                  gym: gym,
                                                  members: state.members,
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      Divider(color: p.border, height: 1),
                      ListTile(
                        leading:
                            Icon(Icons.logout_rounded, color: p.textSecondary),
                        title: Text(
                          'Logout',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onTap: () => confirmAndLogout(context, closeDrawer: true),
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
}

class _DrawerSectionHeader extends StatelessWidget {
  final String title;
  const _DrawerSectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
      child: Text(
        title,
        style: TextStyle(
          color: p.textMuted,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _DrawerItem({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      visualDensity: VisualDensity.compact,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 19),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: p.textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: p.textSecondary, fontSize: 11.5),
      ),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}

class _ExportOptionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final AppPalette p;
  final VoidCallback onTap;

  const _ExportOptionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: p.bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 17),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: p.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
