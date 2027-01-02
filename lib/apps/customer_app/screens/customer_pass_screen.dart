import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cred_neopop_widgets.dart';
import '../../../data/services/attendance_guard_service.dart';
import '../../../data/services/gym_location_service.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';
import '../../../shared_bloc/smart_gym_state.dart';
import '../../partner_app/shared/qr_scanner_screen.dart';
import '../widgets/customer_club_widgets.dart';
import '../widgets/flipping_member_pass_card.dart';
import '../widgets/kinetic_wing_bottom_bar.dart';

class CustomerPassScreen extends StatefulWidget {
  const CustomerPassScreen({
    super.key,
    this.scanTrigger,
    this.walkOutTrigger,
    this.doorStateNotifier,
    this.onOpenDrawer,
  });

  /// Incremented by tapping the elevated center orb in [CustomerAppRoot]'s
  /// bottom dock to trigger Door QR check-in or fallback Walk-Out sheet.
  final ValueNotifier<int>? scanTrigger;

  /// Incremented when the member performs Concept F's "SWIPE UP TO FINISH"
  /// gesture on the center orb to immediately finish today's workout.
  final ValueNotifier<int>? walkOutTrigger;

  /// Keeps the elevated center orb in sync with today's attendance state
  /// (`SCAN` -> `CHECK` -> `CHECKED IN` -> `LOGOUT` -> `DONE`).
  final ValueNotifier<DoorDockState>? doorStateNotifier;

  /// Opens the Customer profile drawer from the merged full-bleed hero app bar.
  final VoidCallback? onOpenDrawer;

  @override
  State<CustomerPassScreen> createState() => _CustomerPassScreenState();
}

class _CustomerPassScreenState extends State<CustomerPassScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radarCtrl;
  bool _checkedInToday = false;
  String _checkedInTime = '';
  bool _checkedOutToday = false;
  String _checkedOutTime = '';
  String _loadedAttendanceScope = '';
  bool _checkingGpsGate = false;
  bool _showingCheckInFlash = false;
  Timer? _elapsedTicker;
  Timer? _checkInFlashTimer;

  @override
  void initState() {
    super.initState();
    _radarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    AttendanceGuardService.version.addListener(_onAttendanceReset);
    widget.scanTrigger?.addListener(_onExternalScanTrigger);
    widget.walkOutTrigger?.addListener(_onSwipeUpWalkOutTrigger);
  }

  int _computeElapsedMinutesNow() {
    final startMin = _parseTimeMinutes(_checkedInTime);
    if (startMin == null) return 0;
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    return (nowMin - startMin).clamp(0, 600);
  }

  void _syncElapsedTicker() {
    if (_checkedInToday && !_checkedOutToday) {
      _elapsedTicker ??= Timer.periodic(
        const Duration(seconds: 30),
        (_) {
          if (!mounted) return;
          _publishDockMode();
        },
      );
    } else {
      _elapsedTicker?.cancel();
      _elapsedTicker = null;
    }
  }

  void _publishDockMode() {
    _syncElapsedTicker();
    final notifier = widget.doorStateNotifier;
    if (notifier == null) return;
    if (_checkingGpsGate) {
      notifier.value = const DoorDockState(mode: DoorDockMode.verifying);
    } else if (_showingCheckInFlash) {
      notifier.value = const DoorDockState(mode: DoorDockMode.checkedInFlash);
    } else if (_checkedInToday && _checkedOutToday) {
      notifier.value = const DoorDockState(mode: DoorDockMode.done);
    } else if (_checkedInToday) {
      notifier.value = DoorDockState(
        mode: DoorDockMode.walkOut,
        elapsedMinutes: _computeElapsedMinutesNow(),
      );
    } else {
      notifier.value = const DoorDockState(mode: DoorDockMode.scan);
    }
  }

  void _onSwipeUpWalkOutTrigger() {
    if (!mounted) return;
    if (!_checkedInToday || _checkedOutToday) return;
    final state = context.read<SmartGymBloc>().state;
    _handleCheckOut(context, state);
  }

  void _onExternalScanTrigger() {
    if (!mounted) return;
    final state = context.read<SmartGymBloc>().state;
    if (_checkedInToday && !_checkedOutToday) {
      _showWalkOutSheet(context, state);
      return;
    }
    if (_checkedInToday && _checkedOutToday) {
      HapticFeedback.lightImpact();
      final duration = _computeSessionDuration();
      final timeWindow = _checkedInTime.isNotEmpty && _checkedOutTime.isNotEmpty
          ? ' • $_checkedInTime – $_checkedOutTime ($duration)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF141822),
          content: Text(
            'Today\'s workout complete$timeWindow. See you tomorrow!',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      return;
    }
    _scanDoorQr(context, state);
  }

  void _showWalkOutSheet(BuildContext context, SmartGymState state) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            decoration: BoxDecoration(
              color: const Color(0xFF121621),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: const Color(0xFFFF6B4A).withValues(alpha: 0.42),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFFF6B4A).withValues(alpha: 0.14),
                        border: Border.all(
                          color:
                              const Color(0xFFFF6B4A).withValues(alpha: 0.48),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        color: Color(0xFFFF6B4A),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CHECKED IN${_checkedInTime.isNotEmpty ? " • $_checkedInTime" : " TODAY"}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Done with your workout? Slide below to walk out.',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _SlideToCheckOutBar(
                  onCompleted: () {
                    if (Navigator.of(sheetCtx).canPop()) {
                      Navigator.of(sheetCtx).pop();
                    }
                    _handleCheckOut(context, state);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onAttendanceReset() {
    if (!mounted) return;
    setState(() {
      _checkedInToday = false;
      _checkedInTime = '';
      _checkedOutToday = false;
      _checkedOutTime = '';
      _loadedAttendanceScope = '';
    });
    _publishDockMode();
  }

  Future<void> _syncTodayAttendance(SmartGymState state) async {
    final gymId = state.currentGym.id;
    final memberKey = state.currentMember?.phone.isNotEmpty == true
        ? state.currentMember!.phone
        : state.authenticatedPhone;
    final scope = '$gymId|$memberKey';
    if (scope == _loadedAttendanceScope || gymId.isEmpty) return;
    _loadedAttendanceScope = scope;

    final record = await AttendanceGuardService.getTodayStatus(
      gymId: gymId,
      memberKey: memberKey,
    );
    if (mounted) {
      setState(() {
        _checkedInToday = record.checkedInToday;
        _checkedInTime = record.timeLabel;
        _checkedOutToday = record.checkedOutToday;
        _checkedOutTime = record.checkOutTimeLabel;
      });
      _publishDockMode();
    }
  }

  int? _parseTimeMinutes(String timeStr) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(timeStr.trim());
    if (m == null) return null;
    int hour = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    final isPm = m.group(3)!.toUpperCase() == 'PM';
    if (hour == 12) hour = 0;
    if (isPm) hour += 12;
    return hour * 60 + min;
  }

  String _computeSessionDuration() {
    final start = _parseTimeMinutes(_checkedInTime);
    final end = _parseTimeMinutes(_checkedOutTime);
    if (start == null || end == null || end < start) return 'DONE';
    final diff = end - start;
    if (diff < 1) return '< 1m';
    final h = diff ~/ 60;
    final m = diff % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  Future<void> _handleCheckOut(BuildContext context, SmartGymState state) async {
    if (!_checkedInToday || _checkedOutToday) return;
    final bloc = context.read<SmartGymBloc>();
    final gym = state.currentGym;
    final member = state.currentMember;
    final memberKey = member?.phone.isNotEmpty == true
        ? member!.phone
        : state.authenticatedPhone;

    final saved = await AttendanceGuardService.recordCheckOutToday(
      gymId: gym.id,
      memberKey: memberKey,
    );
    if (mounted) {
      setState(() {
        _checkedOutToday = true;
        _checkedOutTime = saved.checkOutTimeLabel;
      });
      _publishDockMode();
    }
    HapticFeedback.heavyImpact();
    bloc.add(const CustomerCheckOutEvent());
    if (!context.mounted) return;
    _showWalkOutOverlay(context, saved.checkOutTimeLabel);
  }

  void _showWalkOutOverlay(BuildContext context, String outTime) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'CheckOut',
      barrierColor: Colors.black.withValues(alpha: 0.82),
      transitionDuration: const Duration(milliseconds: 420),
      transitionBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutExpo,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.14),
              end: Offset.zero,
            ).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.84, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
      pageBuilder: (ctx, _, _) => _GymWalkOutCelebration(
        outTime: outTime,
        onDone: () {
          if (Navigator.of(ctx).canPop()) {
            Navigator.of(ctx).pop();
          }
        },
      ),
    );
  }

  @override
  void dispose() {
    _elapsedTicker?.cancel();
    _checkInFlashTimer?.cancel();
    widget.scanTrigger?.removeListener(_onExternalScanTrigger);
    widget.walkOutTrigger?.removeListener(_onSwipeUpWalkOutTrigger);
    AttendanceGuardService.version.removeListener(_onAttendanceReset);
    _radarCtrl.dispose();
    super.dispose();
  }

  Future<bool> _showLocationTrustSheet(
    BuildContext context,
    String gymName,
  ) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            decoration: BoxDecoration(
              color: const Color(0xFF141822),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: AppTheme.trainerCyan.withValues(alpha: 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTheme.trainerCyan.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.trainerCyan.withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Icon(
                        Icons.verified_user_outlined,
                        color: AppTheme.trainerCyan,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Verify You\'re at the Gym',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$gymName • Door QR Check-In',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _trustBullet(
                  Icons.qr_code_scanner_rounded,
                  'Checked only when you scan the Door QR',
                  'Confirms real gym attendance & keeps the live crowd meter accurate.',
                ),
                const SizedBox(height: 10),
                _trustBullet(
                  Icons.lock_outline_rounded,
                  'Never tracked in the background',
                  'Your location is never saved, logged, or shared with anyone.',
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 46,
                  child: FilledButton(
                    key: const ValueKey('location_trust_allow_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.trainerCyan,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      Navigator.pop(ctx, true);
                    },
                    child: const Text(
                      'Allow & Continue',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  key: const ValueKey('location_trust_not_now_btn'),
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text(
                    'Not Now',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return result == true;
  }

  Widget _trustBullet(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 17, color: AppTheme.trainerCyan),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _scanDoorQr(BuildContext context, SmartGymState state) async {
    if (_checkingGpsGate) return;
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final member = state.currentMember;
    final expired =
        member != null ? member.isExpired : state.isMembershipExpired;
    final gym = state.currentGym;
    final memberKey = member?.phone.isNotEmpty == true
        ? member!.phone
        : state.authenticatedPhone;

    // 1. Once-Per-Day Attendance Lock (persistent across restarts)
    final todayRecord = await AttendanceGuardService.getTodayStatus(
      gymId: gym.id,
      memberKey: memberKey,
    );
    if (todayRecord.checkedInToday || _checkedInToday) {
      HapticFeedback.lightImpact();
      final timeStr = todayRecord.timeLabel.isNotEmpty
          ? todayRecord.timeLabel
          : _checkedInTime;
      if (mounted) {
        setState(() {
          _checkedInToday = true;
          _checkedInTime = timeStr;
        });
      }
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF1A1E29),
          content: Text(
            todayRecord.checkedOutToday || _checkedOutToday
                ? 'Today\'s session is complete. Next check-in opens tomorrow!'
                : 'Already checked in today${timeStr.isNotEmpty ? " at $timeStr" : ""}. Swipe to walk out when leaving.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      return;
    }

    // 2. Membership Expired Gate
    if (expired) {
      HapticFeedback.heavyImpact();
      if (!context.mounted) return;
      _showUpiRenewalSheet(context, state);
      return;
    }

    // 3. Vacation Freeze Gate
    if (state.isMembershipFrozen) {
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.amber,
          content: Text(
            'Your pass is Frozen. Unfreeze Vacation Mode in Profile Drawer to check in.',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800),
          ),
        ),
      );
      return;
    }

    // 4. Gym Operating Hours Gate (reads owner's real gymTimings setting)
    if (!AttendanceGuardService.isWithinGymHours(gymTimings: gym.gymTimings)) {
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            'Check-in is only open during gym hours (${gym.gymTimings}).',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      );
      return;
    }

    // 5. Gym Full Capacity Gate
    final maxCap = gym.maxCapacity > 0 ? gym.maxCapacity : 60;
    if (state.liveCrowd >= maxCap) {
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.amber,
          content: Text(
            'Gym floor is at full capacity (${state.liveCrowd}/$maxCap). Please check with reception.',
            style: const TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
      return;
    }

    // 6. Strict Reception QR Verification FIRST (instant camera open, zero GPS delay)
    if (bloc.firestoreService != null) {
      if (!context.mounted) return;
      final raw = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => const QrScannerScreen(
            title: 'Scan Gym Door QR',
            subtitle: 'Point camera at the Reception QR at the gym desk.',
            accentColor: AppTheme.trainerCyan,
          ),
        ),
      );
      if (raw == null || !context.mounted) return;
      final uri = Uri.tryParse(raw);
      final scannedGymId = uri?.queryParameters['gymId'] ?? '';
      if (uri?.scheme != 'smartgym' ||
          uri?.host != 'duty' ||
          scannedGymId != gym.id) {
        messenger.showSnackBar(
          const SnackBar(
            backgroundColor: AppTheme.danger,
            content: Text(
              'Invalid QR! Please scan your gym\'s official Reception QR.',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        );
        return;
      }
    }

    // 7. Post-Scan Inside-Gym GPS Geofence + Anti-Fake-GPS Gate (if pinned & enabled)
    if (bloc.firestoreService != null &&
        gym.requireGpsCheckIn &&
        gym.hasLocation) {
      // Show a transparent pre-permission explainer once before the raw OS dialog
      // so customers immediately understand why location is requested.
      LocationPermission? currentPerm;
      try {
        currentPerm = await Geolocator.checkPermission();
      } catch (_) {}
      if (currentPerm == LocationPermission.denied) {
        if (!context.mounted) return;
        final agreed = await _showLocationTrustSheet(context, gym.name);
        if (!agreed || !context.mounted) return;
      }

      if (mounted) {
        setState(() => _checkingGpsGate = true);
        _publishDockMode();
      }

      final GymProximityResult gpsResult;
      try {
        gpsResult = await GymLocationService.verifyInsideGym(
          gymLat: gym.latitude!,
          gymLng: gym.longitude!,
          radiusMeters: gym.checkInRadiusMeters,
          gymName: gym.name,
        );
      } finally {
        if (mounted) {
          setState(() => _checkingGpsGate = false);
          _publishDockMode();
        }
      }
      if (!context.mounted) return;

      if (!gpsResult.allowed) {
        HapticFeedback.heavyImpact();
        _showLocationBlockedSheet(
          context,
          gymName: gym.name,
          result: gpsResult,
        );
        return;
      }
    }

    // Record once-per-day check-in persistently BEFORE updating streak & crowd
    final saved = await AttendanceGuardService.recordCheckInToday(
      gymId: gym.id,
      memberKey: memberKey,
    );
    HapticFeedback.heavyImpact();
    bloc.add(const SimulateQrCheckInEvent());
    if (mounted) {
      _checkInFlashTimer?.cancel();
      setState(() {
        _checkedInToday = true;
        _checkedInTime = saved.timeLabel;
        _showingCheckInFlash = true;
      });
      _publishDockMode();
      _checkInFlashTimer = Timer(const Duration(milliseconds: 2200), () {
        if (!mounted) return;
        setState(() => _showingCheckInFlash = false);
        _publishDockMode();
      });
    }
  }

  void _showLocationBlockedSheet(
    BuildContext context, {
    required String gymName,
    required GymProximityResult result,
  }) {
    final bool needsSettings =
        result.openLocationSettings || result.openAppSettings;
    final Color accent = result.isMocked
        ? const Color(0xFFFF4D6D)
        : (needsSettings
            ? const Color(0xFFF0D48A)
            : const Color(0xFFFF7A59));
    final IconData icon = result.isMocked
        ? Icons.gpp_bad_rounded
        : (needsSettings
            ? Icons.location_disabled_rounded
            : Icons.wrong_location_rounded);
    final String eyebrow = result.isMocked
        ? 'SECURITY CHECK'
        : (needsSettings ? 'LOCATION REQUIRED' : 'OUTSIDE GYM ZONE');
    final String headline = result.isMocked
        ? 'Mock GPS Detected'
        : (needsSettings
            ? 'Enable Location Access'
            : 'Step Inside to Check In');
    final String subtitle = result.isMocked
        ? 'Disable mock location apps to mark your real gym visit.'
        : (needsSettings
            ? result.message
            : 'You need to be inside $gymName to check in with the Door QR.');
    final String? distanceTag =
        (!result.isMocked && !needsSettings && result.distanceMeters != null)
            ? '${GymLocationService.formatDistance(result.distanceMeters!)} away'
            : null;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 360),
        reverseDuration: Duration(milliseconds: 220),
        curve: Curves.easeOutExpo,
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF171C28),
                  Color(0xFF0E121A),
                ],
              ),
              border: Border.all(
                color: accent.withValues(alpha: 0.38),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.62),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: accent.withValues(alpha: 0.10),
                  blurRadius: 20,
                  spreadRadius: -4,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(27),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Razor-thin luminous top accent hairline
                  Container(
                    height: 1.5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          accent.withValues(alpha: 0.85),
                          const Color(0xFFF0D48A).withValues(alpha: 0.6),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Glowing concentric radar-alert emblem
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accent.withValues(alpha: 0.08),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.55),
                                  width: 1.1,
                                ),
                              ),
                              child: Icon(icon, color: accent, size: 22),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          eyebrow,
                          style: TextStyle(
                            color: accent,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          headline,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12.8,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (distanceTag != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.10),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  distanceTag,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            if (needsSettings) ...[
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white70,
                                      side: BorderSide(
                                        color: Colors.white
                                            .withValues(alpha: 0.14),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: () => Navigator.pop(sheetCtx),
                                    child: const Text(
                                      'Later',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 46,
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: accent,
                                      foregroundColor: Colors.black,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      Navigator.pop(sheetCtx);
                                      if (result.openLocationSettings) {
                                        Geolocator.openLocationSettings();
                                      } else if (result.openAppSettings) {
                                        Geolocator.openAppSettings();
                                      }
                                    },
                                    child: const Text(
                                      'Open Settings',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ] else
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF232A3A),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        side: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                        ),
                                      ),
                                    ),
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      Navigator.pop(sheetCtx);
                                    },
                                    child: const Text(
                                      'Got It',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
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

  void _showUpiRenewalSheet(BuildContext context, SmartGymState state) {
    final gym = state.currentGym;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1E29),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'MEMBERSHIP RENEWAL • ₹0 EXTRA FEE',
                style: TextStyle(
                  color: AppTheme.ownerGold,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Renew ${gym.name} Pass',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Pay directly via UPI (0% gateway charge) or renew at the gym desk.',
                style: TextStyle(color: Colors.white60, fontSize: 12.5),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.ownerGold,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () async {
                    final upiUri = Uri.parse(
                      'upi://pay?pa=smartgym@upi&pn=${Uri.encodeComponent(gym.name)}&am=${gym.monthlyFee}&cu=INR&tn=${Uri.encodeComponent('Gym Renewal')}',
                    );
                    await launchUrl(
                      upiUri,
                      mode: LaunchMode.externalApplication,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                  label: Text(
                    'PAY ₹${gym.monthlyFee} VIA UPI APP',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SmartGymBloc, SmartGymState>(
      builder: (context, state) {
        _syncTodayAttendance(state);
        final gym = state.currentGym;
        final member = state.currentMember;
        final daysLeft = member?.daysLeft ?? (state.isMembershipExpired ? 0 : 24);
        final isExpired = daysLeft <= 0 || state.isMembershipExpired;
        final crowdRatio =
            (state.liveCrowd / (gym.maxCapacity > 0 ? gym.maxCapacity : 60))
                .clamp(0.0, 1.0);
        final crowdColor = crowdRatio > 0.8
            ? AppTheme.danger
            : crowdRatio > 0.5
                ? AppTheme.amber
                : AppTheme.trainerCyan;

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
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 18),
            children: [
              // 0. Concept 1 — Edge-to-Edge Glowing Club Stories Ring Strip (zero clutter when empty)
              CustomerAnnouncementsCarousel(state: state),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Matte Champagne-Gold 3D Flipping Member Pass with Shimmer Flow
                    CredStaggeredItem(
                      index: 0,
                      child: FlippingMemberPassCard(
                        state: state,
                        onTapRenew: () {
                          HapticFeedback.selectionClick();
                          _showUpiRenewalSheet(context, state);
                        },
                      ),
                    ),
              // 2. Pass Status Banner (Expired / Frozen / Passive GPS hint only)
              // Note: Door QR Check-In, Slide-to-Walk-Out (`OUT`), and `DONE`
              // all live inside the context-aware center orb on the bottom dock.
              Builder(
                builder: (context) {
                  final isFrozen = state.isMembershipFrozen;

                  if (isExpired || isFrozen) {
                    final accent = isExpired ? AppTheme.danger : AppTheme.amber;
                    return Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: GestureDetector(
                        onTap: isExpired
                            ? () => _showUpiRenewalSheet(context, state)
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isExpired
                                    ? Icons.lock_rounded
                                    : Icons.pause_circle_filled_rounded,
                                size: 18,
                                color: accent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isExpired
                                      ? 'Pass expired • Tap to renew membership'
                                      : 'Pass frozen • Vacation mode active',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (isExpired)
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: accent,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return const SizedBox.shrink();
                },
              ),
              const SizedBox(height: 20),

              // 3. Live Athletes & Open Spots Card (social live gym floor & queue feel)
              CredStaggeredItem(
                index: 2,
                child: Builder(
                  builder: (context) {
                    final maxCap = gym.maxCapacity > 0 ? gym.maxCapacity : 60;
                    final liveCount = state.liveCrowd;
                    final freeSpots = (maxCap - liveCount).clamp(0, maxCap);
                    final queueLabel = crowdRatio > 0.85
                        ? '5–10m'
                        : crowdRatio > 0.65
                            ? '2–5m'
                            : 'No Wait';
                    final shownAvatars = liveCount.clamp(0, 3);
                    final overflowCount = (liveCount - 3).clamp(0, 999);

                    return CredMetalCard(
                      glowColor: crowdColor,
                      borderRadius: 22,
                      padding: const EdgeInsets.fromLTRB(18, 15, 18, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AnimatedBuilder(
                                animation: _radarCtrl,
                                builder: (_, _) => Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: crowdColor,
                                    boxShadow: [
                                      BoxShadow(
                                        color: crowdColor.withValues(
                                          alpha: 0.4 + (_radarCtrl.value * 0.5),
                                        ),
                                        blurRadius: 6 + (_radarCtrl.value * 4),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'LIVE ON FLOOR',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                              ),
                              if (liveCount > 0)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 24.0 + ((shownAvatars - 1) * 15.0),
                                      height: 24,
                                      child: Stack(
                                        children: List.generate(
                                          shownAvatars,
                                          (i) => Positioned(
                                            left: i * 15.0,
                                            child: Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: const Color(0xFF151B27),
                                                border: Border.all(
                                                  color: crowdColor.withValues(
                                                    alpha: 0.7,
                                                  ),
                                                  width: 1.3,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.person_rounded,
                                                size: 13,
                                                color: crowdColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (overflowCount > 0) ...[
                                      const SizedBox(width: 5),
                                      Text(
                                        '+$overflowCount',
                                        style: TextStyle(
                                          color: crowdColor,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$liveCount',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w900,
                                        height: 1.05,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'Training Now',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 32,
                                color: Colors.white10,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text(
                                      '$freeSpots',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w900,
                                        height: 1.05,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'Open Spots',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 32,
                                color: Colors.white10,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      queueLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: crowdColor,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'Queue',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 13),
                          Divider(
                            height: 1,
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1.5),
                                child: Icon(
                                  Icons.schedule_rounded,
                                  size: 13.5,
                                  color: Colors.white54,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  gym.gymTimings,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

                    // 4. Optional Group Classes & Workshops (horizontal swipe, zero clutter when empty)
                    CustomerGroupClassesSection(state: state),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SlideToCheckOutBar extends StatefulWidget {
  final VoidCallback onCompleted;

  const _SlideToCheckOutBar({required this.onCompleted});

  @override
  State<_SlideToCheckOutBar> createState() => _SlideToCheckOutBarState();
}

class _SlideToCheckOutBarState extends State<_SlideToCheckOutBar> {
  double _dragRatio = 0.0;
  bool _completed = false;

  @override
  Widget build(BuildContext context) {
    const double height = 56;
    const double knobSize = 46;
    const double pad = 5;
    const Color sliderAccent = Color(0xFFFF6B35);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTravel =
            (constraints.maxWidth - knobSize - pad * 2).clamp(1.0, 1000.0);
        final knobLeft = pad + (_dragRatio * maxTravel);

        return GestureDetector(
          onHorizontalDragUpdate: (details) {
            if (_completed) return;
            final next = (_dragRatio + details.delta.dx / maxTravel)
                .clamp(0.0, 1.0);
            if (next >= 0.90 && !_completed) {
              setState(() {
                _dragRatio = 1.0;
                _completed = true;
              });
              HapticFeedback.heavyImpact();
              widget.onCompleted();
            } else {
              setState(() => _dragRatio = next);
            }
          },
          onHorizontalDragEnd: (_) {
            if (!_completed) {
              setState(() => _dragRatio = 0.0);
            }
          },
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.44),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: sliderAccent.withValues(alpha: 0.55),
                width: 1.2,
              ),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                // Glowing fiery-orange walk trail
                AnimatedContainer(
                  duration: const Duration(milliseconds: 60),
                  width: knobLeft + knobSize + pad,
                  height: height,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        sliderAccent.withValues(
                          alpha: 0.24 + (_dragRatio * 0.24),
                        ),
                        sliderAccent.withValues(
                          alpha: 0.08 + (_dragRatio * 0.16),
                        ),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                // Exit door target icon on the right end
                Positioned(
                  right: 16,
                  child: Icon(
                    Icons.door_front_door_rounded,
                    color: sliderAccent.withValues(
                      alpha: 0.70 + (_dragRatio * 0.30),
                    ),
                    size: 22,
                  ),
                ),
                // Centered label that fades as avatar walks across
                Center(
                  child: Opacity(
                    opacity: (1.0 - _dragRatio * 1.4).clamp(0.0, 1.0),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: 24),
                        Text(
                          'SLIDE TO WALK OUT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.3,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(
                          Icons.keyboard_double_arrow_right_rounded,
                          color: sliderAccent,
                          size: 19,
                        ),
                      ],
                    ),
                  ),
                ),
                // Glowing fiery-orange circular knob with walking hero avatar
                AnimatedPositioned(
                  duration: _dragRatio == 0.0
                      ? const Duration(milliseconds: 220)
                      : Duration.zero,
                  curve: Curves.easeOutCubic,
                  left: knobLeft,
                  top: pad,
                  child: Container(
                    width: knobSize,
                    height: knobSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF141824),
                      border: Border.all(
                        color: sliderAccent,
                        width: 2.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: sliderAccent.withValues(alpha: 0.55),
                          blurRadius: 14,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Image.asset(
                          'assets/images/poses/pose_walkout_bag.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GymWalkOutCelebration extends StatefulWidget {
  final String outTime;
  final VoidCallback onDone;

  const _GymWalkOutCelebration({
    required this.outTime,
    required this.onDone,
  });

  @override
  State<_GymWalkOutCelebration> createState() => _GymWalkOutCelebrationState();
}

class _GymWalkOutCelebrationState extends State<_GymWalkOutCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
    );
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDone();
      }
    });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return Material(
      color: Colors.transparent,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          // Smooth continuous walk-in -> brief confident pause -> smooth walk-out
          final double xOffset;
          final double strideTilt;
          final double strideSwayY;
          if (t < 0.32) {
            final p = Curves.easeOutCubic.transform((t / 0.32).clamp(0.0, 1.0));
            xOffset = -width * 0.36 * (1.0 - p);
            strideSwayY = math.sin(p * math.pi * 2) * 2.2;
            strideTilt = 0.025 * (1.0 - p * 0.6);
          } else if (t < 0.58) {
            // Standing still briefly (zero jumping)
            xOffset = 0;
            strideSwayY = 0;
            strideTilt = 0;
          } else {
            final p = Curves.easeInOutCubic
                .transform(((t - 0.58) / 0.42).clamp(0.0, 1.0));
            xOffset = width * 0.70 * p;
            strideSwayY = math.sin(p * math.pi * 3) * 2.4;
            strideTilt = 0.03 * math.sin(p * math.pi);
          }
          final opacity = t > 0.82
              ? (1.0 - (t - 0.82) / 0.18).clamp(0.0, 1.0)
              : (t / 0.14).clamp(0.0, 1.0);
          final blurSigma = (12.0 * opacity).clamp(0.01, 12.0);

          return BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
            child: Center(
              child: Opacity(
                opacity: opacity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.translate(
                      offset: Offset(xOffset, strideSwayY),
                      child: Transform.rotate(
                        angle: strideTilt,
                        alignment: Alignment.bottomCenter,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/images/poses/pose_walkout_bag.png',
                              width: 220,
                              height: 270,
                              fit: BoxFit.contain,
                            ),
                            // Grounded floor shadow under sneakers
                            Container(
                              width: 110,
                              height: 10,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(99),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    blurRadius: 14,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'WORKOUT CRUSHED!',
                      style: TextStyle(
                        color: AppTheme.trainerCyan,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Checked out at ${widget.outTime} • See you tomorrow!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
