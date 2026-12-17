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
  const TrainerProfileScreen({super.key});

  /// Opens the Trainer Profile as a full page from the top header avatar.
  static Future<void> open(BuildContext context) {
    HapticFeedback.selectionClick();
    final bloc = context.read<SmartGymBloc>();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeCtx) => BlocProvider.value(
          value: bloc,
          child: AppTheme.ensureOwnerLight(
            routeCtx,
            child: Builder(
              builder: (pageCtx) {
                final p = AppPalette.of(pageCtx);
                return Scaffold(
                  backgroundColor: p.bg,
                  appBar: AppBar(
                    backgroundColor: p.bg,
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    foregroundColor: p.textPrimary,
                    centerTitle: true,
                    title: Text(
                      'Profile',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                  body: const TrainerProfileScreen(),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  static String _initialsFor(String raw) {
    final parts = raw
        .replaceFirst(RegExp(r'^coach\s+', caseSensitive: false), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'TR';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length.clamp(1, 2))
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static String _titleCase(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  /// Strips parentheses like "Morning (6 AM - 12 PM)" -> "Morning · 6 AM - 12 PM"
  static String _stripBrackets(String raw) {
    final cleaned = raw
        .replaceAllMapped(
          RegExp(r'\s*\(([^)]+)\)\s*'),
          (m) => ' · ${m.group(1)!.trim()} ',
        )
        .replaceAll('(', '')
        .replaceAll(')', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.replaceFirst(RegExp(r'^·\s*'), '');
  }

  /// Splits multi-day gym timings on `•` / `|` so a day with multiple
  /// comma-separated slots (e.g. "Mon–Sat: 5:30 AM–10:00 AM, 4:30 PM–9:30 PM")
  /// stays grouped cleanly in one row.
  static List<({String label, List<String> times})> _timingPairs(String raw) {
    final dayGroups = raw
        .split(RegExp(r'\s*[•|]\s*'))
        .map(_stripBrackets)
        .where((s) => s.isNotEmpty)
        .toList();
    return dayGroups.map((line) {
      final colonIdx = line.indexOf(':');
      if (colonIdx > 0 && colonIdx < 16) {
        final left = line.substring(0, colonIdx).trim();
        final rightRaw = line.substring(colonIdx + 1).trim();
        final slots = rightRaw
            .split(RegExp(r'\s*[,&]\s*'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (left.isNotEmpty && slots.isNotEmpty) {
          return (label: left, times: slots);
        }
      }
      final dotIdx = line.indexOf('·');
      if (dotIdx > 0) {
        final left = line.substring(0, dotIdx).trim();
        final rightRaw = line.substring(dotIdx + 1).trim();
        final slots = rightRaw
            .split(RegExp(r'\s*[,&]\s*'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (left.isNotEmpty && slots.isNotEmpty) {
          return (label: left, times: slots);
        }
      }
      return (label: '', times: <String>[line]);
    }).toList();
  }

  static void _showGymTimingsSheet(
    BuildContext context, {
    required String gymName,
    required String gymArea,
    required List<({String label, List<String> times})> pairs,
  }) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => AppTheme.ensureOwnerLight(
        sheetCtx,
        child: Builder(
          builder: (ctx) {
            final p = AppPalette.of(ctx);
            return Container(
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: p.gold.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.schedule_rounded,
                            size: 20,
                            color: p.gold,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Gym Timings',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  color: p.textPrimary,
                                ),
                              ),
                              Text(
                                gymArea.isNotEmpty
                                    ? '$gymName · $gymArea'
                                    : gymName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: p.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      decoration: BoxDecoration(
                        color: p.bg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        children: List.generate(pairs.length, (i) {
                          final pair = pairs[i];
                          final isLast = i == pairs.length - 1;
                          return Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 13,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (pair.label.isNotEmpty) ...[
                                      Text(
                                        pair.label,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: p.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: pair.label.isEmpty
                                            ? CrossAxisAlignment.start
                                            : CrossAxisAlignment.end,
                                        children: pair.times
                                            .map(
                                              (t) => Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 5,
                                                ),
                                                child: Text(
                                                  t,
                                                  textAlign: pair.label.isEmpty
                                                      ? TextAlign.left
                                                      : TextAlign.right,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    fontFeatures: const [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                    color: p.textPrimary,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isLast)
                                Divider(
                                  height: 1,
                                  indent: 14,
                                  endIndent: 14,
                                  color: p.border,
                                ),
                            ],
                          );
                        }),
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
                    if (!log.isDutyCheckIn) return false;
                    if (me != null && log.trainerId == me.id) return true;
                    return log.trainerName.trim().toLowerCase() ==
                        displayName.toLowerCase();
                  })
                  .map((log) => log.dateKey)
                  .toSet()
                  .length;

              final timingPairs = _timingPairs(gym.gymTimings);
              final cleanShift = _stripBrackets(shiftSlot);
              final cleanSpecialty = _stripBrackets(specialty);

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
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 36),
                  children: [
                    // 1. Open Editorial Coach Identity (directly on cream canvas — zero box!)
                    Column(
                      key: const ValueKey('trainer_profile_hero_card'),
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.card,
                                border: Border.all(
                                  color: p.gold.withValues(alpha: 0.42),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF9C7020)
                                        .withValues(alpha: 0.12),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _initialsFor(displayName),
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w900,
                                  color: p.gold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: isOnDuty
                                      ? p.accent
                                      : p.textMuted.withValues(alpha: 0.55),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: p.bg,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cleanSpecialty,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: p.textSecondary,
                          ),
                        ),
                        if (cleanShift.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            cleanShift,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: p.textMuted,
                            ),
                          ),
                        ],
                        if (phone.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: p.card,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: p.border),
                            ),
                            child: Text(
                              phone,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: p.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 22),

                    // 2. Unified Clean Metrics Card (single crisp card, hairline dividers)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.border),
                        boxShadow: p.cardShadow,
                      ),
                      child: Row(
                        children: [
                          _buildMetricColumn(
                            p,
                            value: '${myPtClients.length}',
                            label: 'PT Clients',
                            valueColor: p.textPrimary,
                          ),
                          Container(width: 1, height: 30, color: p.border),
                          _buildMetricColumn(
                            p,
                            value: '$splitPercent%',
                            label: 'PT Split',
                            valueColor: p.gold,
                          ),
                          Container(width: 1, height: 30, color: p.border),
                          _buildMetricColumn(
                            p,
                            value: '₹$myEstimatedShare',
                            label: 'Est. Share',
                            valueColor: p.accent,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 3. Clean Grouped Settings Card (Apple / Equinox Style)
                    Container(
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.border),
                        boxShadow: p.cardShadow,
                      ),
                      child: Column(
                        children: [
                          _buildGroupedRow(
                            key: const ValueKey(
                              'trainer_profile_attendance_tile',
                            ),
                            p: p,
                            icon: Icons.history_rounded,
                            iconColor: p.gold,
                            title: 'Attendance History',
                            subtitle: myAttendanceDays > 0
                                ? '$myAttendanceDays ${myAttendanceDays == 1 ? 'day' : 'days'} logged'
                                : 'Daily Duty QR check-ins',
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: p.textMuted,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(20),
                            ),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              OwnerTrainerAttendanceScreen
                                  .openForCurrentTrainer(context);
                            },
                          ),
                          Divider(
                            height: 1,
                            indent: 62,
                            endIndent: 16,
                            color: p.border,
                          ),
                          _buildGroupedRow(
                            key: const ValueKey('trainer_profile_gym_tile'),
                            p: p,
                            icon: Icons.storefront_outlined,
                            iconColor: p.gold,
                            title: _titleCase(gym.name),
                            subtitle: _titleCase(gym.area),
                          ),
                          if (timingPairs.isNotEmpty) ...[
                            Divider(
                              height: 1,
                              indent: 62,
                              endIndent: 16,
                              color: p.border,
                            ),
                            _buildGroupedRow(
                              key: const ValueKey(
                                'trainer_profile_timings_tile',
                              ),
                              p: p,
                              icon: Icons.schedule_outlined,
                              iconColor: p.gold,
                              title: 'Gym Timings',
                              subtitle: 'View operating hours',
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: p.textMuted,
                              ),
                              onTap: () => _showGymTimingsSheet(
                                context,
                                gymName: _titleCase(gym.name),
                                gymArea: _titleCase(gym.area),
                                pairs: timingPairs,
                              ),
                            ),
                          ],
                          Divider(
                            height: 1,
                            indent: 62,
                            endIndent: 16,
                            color: p.border,
                          ),
                          _buildGroupedRow(
                            p: p,
                            icon: Icons.how_to_reg_outlined,
                            iconColor: p.accent,
                            title: 'Members Enrolled',
                            subtitle: 'Onboarded by you',
                            trailing: Text(
                              '$onboardedCount',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: p.textPrimary,
                              ),
                            ),
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(20),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // 4. Assigned PT Clients Section
                    Row(
                      children: [
                        Text(
                          'My PT Clients',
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
                            '${myPtClients.length}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: p.gold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (myPtClients.isEmpty)
                      const CredEmptyState(
                        icon: Icons.fitness_center_outlined,
                        label: 'No PT clients assigned yet.',
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: p.border),
                          boxShadow: p.cardShadow,
                        ),
                        child: Column(
                          children: List.generate(myPtClients.length, (idx) {
                            final GymMember m = myPtClients[idx];
                            final isLast = idx == myPtClients.length - 1;
                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: p.bg,
                                          border: Border.all(color: p.border),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          _initialsFor(m.name),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: p.gold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 11),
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
                                                fontWeight: FontWeight.w700,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${m.planTitle} · ${m.isExpired ? 'Expired' : '${m.daysLeft}d left'}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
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
                                          'trainer_profile_pt_wa_${m.id}',
                                        ),
                                        tooltip: 'WhatsApp PT Client',
                                        style: IconButton.styleFrom(
                                          fixedSize: const Size(36, 36),
                                          padding: EdgeInsets.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          backgroundColor: MemberWhatsAppService
                                              .whatsappGreen
                                              .withValues(alpha: 0.11),
                                          foregroundColor:
                                              const Color(0xFF15803D),
                                          shape: const CircleBorder(),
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
                                        icon: const Icon(
                                          Icons.chat_rounded,
                                          size: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isLast)
                                  Divider(
                                    height: 1,
                                    indent: 62,
                                    endIndent: 14,
                                    color: p.border,
                                  ),
                              ],
                            );
                          }),
                        ),
                      ),

                    const SizedBox(height: 24),

                    // 5. Refined Sign Out Action Row (Apple Settings Style)
                    Material(
                      color: p.card,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        key: const ValueKey('trainer_profile_logout_btn'),
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          final nav = Navigator.of(context);
                          final loggedOut = await confirmAndLogout(context);
                          if (loggedOut && nav.canPop()) {
                            nav.popUntil((route) => route.isFirst);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.logout_rounded,
                                size: 17,
                                color: p.danger,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Sign Out',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: p.danger,
                                ),
                              ),
                            ],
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

  Widget _buildMetricColumn(
    AppPalette p, {
    required String value,
    required String label,
    required Color valueColor,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: valueColor,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupedRow({
    Key? key,
    required AppPalette p,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Widget? trailing,
    BorderRadius? borderRadius,
    VoidCallback? onTap,
  }) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing,
          ],
        ],
      ),
    );

    if (onTap == null) {
      return KeyedSubtree(key: key, child: content);
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        borderRadius: borderRadius ?? BorderRadius.circular(12),
        onTap: onTap,
        child: content,
      ),
    );
  }
}
