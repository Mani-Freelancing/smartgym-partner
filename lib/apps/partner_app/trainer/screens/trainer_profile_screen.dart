import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../core/widgets/logout_confirm_dialog.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../domain/models/gym_member.dart';
import '../../../../domain/services/pt_split_calculator.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../../owner/screens/owner_trainer_attendance_screen.dart';

class TrainerProfileScreen extends StatelessWidget {
  final VoidCallback? onSwitchToRadarTab;

  const TrainerProfileScreen({
    super.key,
    this.onSwitchToRadarTab,
  });

  static String _initialsFor(String raw) {
    final parts = raw
        .replaceFirst(RegExp(r'^coach\s+', caseSensitive: false), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'TR';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length.clamp(1, 2)).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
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
              final me = state.loggedInTrainerProfile;
              final gym = state.currentGym;
              final displayName = (me?.name.trim().isNotEmpty ?? false)
                  ? me!.name.trim()
                  : (state.loggedInTrainerName.trim().isNotEmpty
                      ? state.loggedInTrainerName.trim()
                      : 'Gym Coach');
              final phone = (me?.phone.trim().isNotEmpty ?? false)
                  ? me!.phone.trim()
                  : state.authenticatedPhone.trim();
              final specialty = (me?.specialty.trim().isNotEmpty ?? false)
                  ? me!.specialty.trim()
                  : 'Fitness Coach';
              final shiftSlot = (me?.shiftSlot.trim().isNotEmpty ?? false)
                  ? me!.shiftSlot.trim()
                  : 'All Day';
              final splitPercent = me?.commissionPercent ?? 50;
              final isOnDuty = me?.isOnDutyToday ?? false;
              final dutySubtitle = me?.radarDutySubtitle ?? 'Not Checked In Today';

              final myPtClients = state.ptMembers.where((m) {
                return (m.assignedTrainer ?? '').trim().toLowerCase() ==
                    displayName.toLowerCase();
              }).toList();

              final onboardedCount = state.members.where((m) {
                return m.addedByTrainer.trim().toLowerCase() ==
                    displayName.toLowerCase();
              }).length;

              final myEstimatedShare = me == null
                  ? 0
                  : myPtClients.fold<int>(
                      0,
                      (sum, m) =>
                          sum +
                          PtSplitCalculator.computeMemberSplit(
                            member: m,
                            trainers: state.trainers,
                            gym: gym,
                          ).trainerShare,
                    );

              final myAttendanceDays = state.trainerAttendanceLogs
                  .where((log) {
                    if (me != null && log.trainerId == me.id) return true;
                    return log.trainerName.trim().toLowerCase() ==
                        displayName.toLowerCase();
                  })
                  .map((log) => log.dateKey)
                  .toSet()
                  .length;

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
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 34),
                  children: [
                    // 1. Sunlit Coach Identity Hero Card
                    Container(
                      key: const ValueKey('trainer_profile_hero_card'),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFFFECC2),
                            Color(0xFFFFF7E4),
                            Color(0xFFFFFFFF),
                          ],
                          stops: [0.0, 0.5, 1.0],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFFEBD7B0)),
                        boxShadow: p.cardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(
                                    color: p.gold.withValues(alpha: 0.55),
                                    width: 1.5,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _initialsFor(displayName),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: p.gold,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '$specialty • $shiftSlot',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: p.cyan,
                                      ),
                                    ),
                                    if (phone.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        phone,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: (isOnDuty ? p.accent : p.amber)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isOnDuty
                                      ? Icons.verified_rounded
                                      : Icons.qr_code_scanner_rounded,
                                  size: 16,
                                  color: isOnDuty ? p.accent : p.amber,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    dutySubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isOnDuty ? p.accent : p.amber,
                                    ),
                                  ),
                                ),
                                if (!isOnDuty && onSwitchToRadarTab != null) ...[
                                  const SizedBox(width: 8),
                                  InkWell(
                                    key: const ValueKey(
                                        'trainer_profile_scan_duty_shortcut'),
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      onSwitchToRadarTab!();
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      child: Text(
                                        'Scan QR →',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: p.gold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2. Trainer Stats Bento Row
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatCard(
                            p,
                            label: 'PT CLIENTS',
                            value: '${myPtClients.length}',
                            valueColor: p.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatCard(
                            p,
                            label: 'PT SPLIT',
                            value: '$splitPercent%',
                            valueColor: p.gold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatCard(
                            p,
                            label: 'EST. SHARE',
                            value: '₹$myEstimatedShare',
                            valueColor: p.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 3. Attendance & Gym Account Actions
                    Text(
                      'ACCOUNT & ATTENDANCE',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    CredMetalCard(
                      glowColor: p.gold,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      borderRadius: 18,
                      child: Column(
                        children: [
                          ListTile(
                            key: const ValueKey(
                                'trainer_profile_attendance_tile'),
                            dense: true,
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: p.cardSubtle,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.history_rounded,
                                size: 18,
                                color: p.gold,
                              ),
                            ),
                            title: Text(
                              'My Attendance History',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: p.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              myAttendanceDays > 0
                                  ? '$myAttendanceDays day(s) logged'
                                  : 'Duty QR & login records',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: p.textMuted,
                            ),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              OwnerTrainerAttendanceScreen
                                  .openForCurrentTrainer(context);
                            },
                          ),
                          Divider(height: 1, color: p.border),
                          ListTile(
                            key: const ValueKey('trainer_profile_gym_tile'),
                            dense: true,
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: p.cyan.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.storefront_rounded,
                                size: 18,
                                color: p.cyan,
                              ),
                            ),
                            title: Text(
                              gym.area.trim().isNotEmpty
                                  ? '${gym.name} (${gym.area.trim()})'
                                  : gym.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: p.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              gym.gymTimings,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                          Divider(height: 1, color: p.border),
                          ListTile(
                            dense: true,
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.how_to_reg_rounded,
                                size: 18,
                                color: p.accent,
                              ),
                            ),
                            title: Text(
                              'Admissions Onboarded',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: p.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              '$onboardedCount member(s) enrolled by you',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 4. Assigned PT Clients List
                    Text(
                      'MY PT CLIENTS (${myPtClients.length})',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (myPtClients.isEmpty)
                      const CredEmptyState(
                        icon: Icons.fitness_center_outlined,
                        label: 'No PT clients assigned yet.',
                      )
                    else
                      ...myPtClients.map((GymMember m) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CredMetalCard(
                            glowColor: m.isExpired ? p.danger : p.gold,
                            padding: const EdgeInsets.all(14),
                            borderRadius: 16,
                            child: Row(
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
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${m.planTitle} • ${m.isExpired ? 'EXPIRED' : '${m.daysLeft}d left'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: m.isExpired
                                              ? p.danger
                                              : p.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  key: ValueKey(
                                      'trainer_profile_pt_wa_${m.id}'),
                                  tooltip: 'WhatsApp PT Client',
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
                                      phone: m.phone,
                                      message:
                                          'Hi ${m.respectfulName}! Checking in from Coach $displayName at *${gym.name}*. Ready for your PT session today?',
                                    );
                                  },
                                  icon:
                                      const Icon(Icons.chat_rounded, size: 16),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),

                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey('trainer_profile_logout_btn'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: p.card,
                          foregroundColor: p.danger,
                          side: BorderSide(
                            color: p.danger.withValues(alpha: 0.38),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => confirmAndLogout(context),
                        icon: const Icon(Icons.logout_rounded, size: 17),
                        label: const Text(
                          'Sign Out',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
    AppPalette p, {
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
              color: p.textMuted,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
