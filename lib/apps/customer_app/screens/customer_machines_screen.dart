import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cred_neopop_widgets.dart';
import '../../../core/widgets/machine_inline_video_player.dart';
import '../../../domain/models/machine_guide.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';
import '../../../shared_bloc/smart_gym_state.dart';
import '../../partner_app/shared/qr_scanner_screen.dart';

class CustomerMachinesScreen extends StatefulWidget {
  const CustomerMachinesScreen({super.key});

  @override
  State<CustomerMachinesScreen> createState() => _CustomerMachinesScreenState();
}

class _CustomerMachinesScreenState extends State<CustomerMachinesScreen> {
  String _muscleFilter = 'All';
  static const _filters = [
    'All',
    'Chest',
    'Back',
    'Legs',
    'Shoulders',
    'Biceps',
    'Triceps',
    'Core',
  ];

  void _showMachineGuideSheet(BuildContext context, MachineGuide g) {
    final exercises = g.effectiveExercises;
    // Group exercises by Category (muscle) preserving trainer-defined order.
    final byCategory = <String, List<MachineExercise>>{};
    for (final ex in exercises) {
      final cat = ex.muscle.split('•').first.trim();
      final key = cat.isEmpty ? 'General' : cat;
      byCategory.putIfAbsent(key, () => []).add(ex);
    }
    final categories = byCategory.keys.toList();
    var selectedCategory = categories.first;
    var selectedVarIndex = 0;

    if (_muscleFilter != 'All' && categories.length > 1) {
      final f = _muscleFilter.toLowerCase();
      final matchedCat = categories.where(
        (c) => c.toLowerCase().contains(f),
      );
      if (matchedCat.isNotEmpty) {
        selectedCategory = matchedCat.first;
      }
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141822),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final variations = byCategory[selectedCategory] ?? exercises;
          final safeVarIdx = selectedVarIndex.clamp(0, variations.length - 1);
          final activeEx = variations[safeVarIdx];
          final isPrimaryItem = identical(activeEx, exercises.first);
          final activeVideoUrl = activeEx.videoUrl.trim().isNotEmpty
              ? activeEx.videoUrl
              : (isPrimaryItem ? g.videoUrl : '');
          final activeLocalPath = activeEx.localVideoPath.trim().isNotEmpty
              ? activeEx.localVideoPath
              : (isPrimaryItem ? g.localVideoPath : '');
          final hasVideoForActive =
              activeVideoUrl.trim().startsWith('https://') ||
                  activeVideoUrl.trim().startsWith('http://') ||
                  activeLocalPath.trim().isNotEmpty;

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 18),
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.trainerCyan.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: AppTheme.trainerCyan.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '${g.code} • ${selectedCategory.toUpperCase()}',
                      style: const TextStyle(
                        color: AppTheme.trainerCyan,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    g.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (categories.length > 1) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'EXERCISE CATEGORY',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: categories.map((cat) {
                          final sel = cat == selectedCategory;
                          final count = byCategory[cat]?.length ?? 1;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              key: ValueKey('member_machine_cat_$cat'),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setSheetState(() {
                                  selectedCategory = cat;
                                  selectedVarIndex = 0;
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: sel
                                      ? AppTheme.trainerCyan
                                      : Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: sel
                                        ? AppTheme.trainerCyan
                                        : Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Text(
                                  count > 1 ? '$cat ($count)' : cat,
                                  style: TextStyle(
                                    color: sel ? Colors.black : Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  if (variations.length > 1 ||
                      activeEx.name.trim().toLowerCase() !=
                          g.name.trim().toLowerCase()) ...[
                    const SizedBox(height: 10),
                    Text(
                      variations.length > 1 ? 'VARIATIONS' : 'VARIATION',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: List.generate(variations.length, (idx) {
                          final v = variations[idx];
                          final sel = idx == safeVarIdx;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              key: ValueKey('member_machine_var_$idx'),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setSheetState(() => selectedVarIndex = idx);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6.5,
                                ),
                                decoration: BoxDecoration(
                                  color: sel
                                      ? AppTheme.ownerGold
                                      : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: sel
                                        ? AppTheme.ownerGold
                                        : Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Text(
                                  v.name,
                                  style: TextStyle(
                                    color: sel ? Colors.black : Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                  if (g.trainerName.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_user_rounded,
                          size: 14,
                          color: AppTheme.ownerGold,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Demo by ${g.trainerName}',
                          key: const ValueKey('machine_demo_trainer_label'),
                          style: const TextStyle(
                            color: AppTheme.ownerGold,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (hasVideoForActive) ...[
                    const SizedBox(height: 14),
                    MachineInlineVideoPlayer(
                      key: const ValueKey('machine_inline_video_player'),
                      videoUrl: activeVideoUrl,
                      localVideoPath: activeLocalPath,
                    ),
                  ],
                  if (activeEx.mistakeTip.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1118),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppTheme.trainerCyan.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exercises.length > 1
                                ? '${activeEx.name.toUpperCase()} • FORM TIP'
                                : 'TRAINER FORM & POSTURE TIP',
                            style: const TextStyle(
                              color: AppTheme.trainerCyan,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            activeEx.mistakeTip,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (!hasVideoForActive) ...[
                        Expanded(
                          flex: 6,
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              key: const ValueKey('machine_watch_video_btn'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.trainerCyan,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () async {
                                HapticFeedback.selectionClick();
                                final targetUri = g.formVideoUriFor(activeEx);
                                final launched = await launchUrl(
                                  targetUri,
                                  mode: LaunchMode.externalApplication,
                                );
                                if (!launched && ctx.mounted) {
                                  await launchUrl(
                                    targetUri,
                                    mode: LaunchMode.platformDefault,
                                  );
                                }
                              },
                              icon: const Icon(
                                Icons.play_circle_fill_rounded,
                                size: 19,
                              ),
                              label: const Text(
                                'WATCH FORM VIDEO',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (hasVideoForActive)
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white24),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                              ),
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text(
                                'DONE',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white24),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              'DONE',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _scanMachineQr(
    BuildContext context,
    List<MachineGuide> guides,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScannerScreen(
          title: 'Scan Machine QR',
          subtitle: 'Point camera at any gym machine QR sticker.',
          accentColor: AppTheme.trainerCyan,
        ),
      ),
    );
    if (raw == null || !context.mounted) return;

    final target = MachineGuide.parseCodeFromScannedQr(raw).toLowerCase();

    final match = guides.where(
      (g) => target == g.code.toLowerCase() || target.contains(g.code.toLowerCase()),
    );
    if (match.isNotEmpty) {
      HapticFeedback.mediumImpact();
      _showMachineGuideSheet(context, match.first);
    } else {
      HapticFeedback.lightImpact();
      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            'Unrecognized Machine QR. Please scan an official equipment sticker.',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SmartGymBloc, SmartGymState>(
      builder: (context, state) {
        final gym = state.currentGym;
        final isPtActive = state.currentMember?.isPtClient ?? false;
        final filtered = state.machineGuides
            .where((g) => g.matchesMuscleFilter(_muscleFilter))
            .toList();

        return RefreshIndicator(
          color: AppTheme.trainerCyan,
          backgroundColor: const Color(0xFF1A1E29),
          onRefresh: () async {
            context.read<SmartGymBloc>().add(const RefreshGymDataEvent());
            await Future<void>.delayed(const Duration(milliseconds: 450));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              // 1. Sleek Stadium Pill Machine QR CTA (matches Home)
              GestureDetector(
                onTap: () => _scanMachineQr(context, state.machineGuides),
                child: Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    gradient: LinearGradient(
                      colors: [
                        AppTheme.trainerCyan.withValues(alpha: 0.22),
                        AppTheme.trainerCyan.withValues(alpha: 0.07),
                      ],
                    ),
                    border: Border.all(
                      color: AppTheme.trainerCyan.withValues(alpha: 0.75),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.trainerCyan.withValues(alpha: 0.16),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.trainerCyan,
                        ),
                        child: const Icon(
                          Icons.qr_code_scanner_rounded,
                          color: Colors.black,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text(
                          'SCAN MACHINE QR FOR FORM GUIDE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: AppTheme.trainerCyan,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // 2. Clean Muscle Group Filter Pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _filters.map((f) {
                    final sel = _muscleFilter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _muscleFilter = f);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: sel
                                ? AppTheme.trainerCyan
                                : Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: sel
                                  ? AppTheme.trainerCyan
                                  : Colors.white.withValues(alpha: 0.10),
                            ),
                          ),
                          child: Text(
                            f,
                            style: TextStyle(
                              color: sel ? Colors.black : Colors.white70,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),

              // 3. Open Editorial Equipment List (hairline divided, no outer boxes)
              Row(
                children: [
                  const Text(
                    'EQUIPMENT FORM GUIDES',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${filtered.length} ${filtered.length == 1 ? "GUIDE" : "GUIDES"}',
                    style: const TextStyle(
                      color: AppTheme.trainerCyan,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No machine guides yet.',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ...List.generate(filtered.length, (i) {
                final g = filtered[i];
                final isLast = i == filtered.length - 1;
                return CredStaggeredItem(
                  index: i,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showMachineGuideSheet(context, g),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.trainerCyan
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppTheme.trainerCyan
                                        .withValues(alpha: 0.30),
                                  ),
                                ),
                                child: Text(
                                  g.code,
                                  style: const TextStyle(
                                    color: AppTheme.trainerCyan,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      g.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      g.isMultiExercise
                                          ? '${g.muscleSummary} • ${g.effectiveExercises.length} exercises'
                                          : g.muscle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Icon(
                                Icons.play_circle_fill_rounded,
                                color: AppTheme.trainerCyan,
                                size: 26,
                              ),
                            ],
                          ),
                        ),
                        if (!isLast)
                          const Divider(color: Colors.white12, height: 1),
                      ],
                    ),
                  ),
                );
              }),

              // 4. Smart VIP PT Card (only shown if not already a VIP PT member)
              if (!isPtActive) ...[
                const SizedBox(height: 20),
                CredMetalCard(
                  glowColor: AppTheme.trainerCyan,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'PERSONAL TRAINING • VIP',
                        style: TextStyle(
                          color: AppTheme.trainerCyan,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '1-on-1 Coaching + Custom Diet • ₹${gym.ptFee}/mo',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.trainerCyan,
                            side: BorderSide(
                              color:
                                  AppTheme.trainerCyan.withValues(alpha: 0.65),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () async {
                            final upiUri = Uri.parse(
                              'upi://pay?pa=smartgym@upi&pn=${Uri.encodeComponent(gym.name)}&am=${gym.ptFee}&cu=INR&tn=${Uri.encodeComponent('PT VIP Plan')}',
                            );
                            await launchUrl(
                              upiUri,
                              mode: LaunchMode.externalApplication,
                            );
                          },
                          child: Text(
                            'UPGRADE VIA ₹0-FEE UPI (₹${gym.ptFee})',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
