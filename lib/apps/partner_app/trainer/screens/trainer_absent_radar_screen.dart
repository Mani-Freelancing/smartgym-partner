import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../core/widgets/machine_inline_video_player.dart';
import '../../../../data/services/gym_location_service.dart';
import '../../../../data/services/machine_qr_export_service.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../domain/models/machine_guide.dart';
import '../../../../domain/services/member_intelligence_service.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../../shared/qr_scanner_screen.dart';
import '../widgets/machine_guide_dialog.dart';

class TrainerAbsentRadarScreen extends StatelessWidget {
  @visibleForTesting
  static Future<GymProximityResult> Function({
    required double gymLat,
    required double gymLng,
    required int radiusMeters,
    required String gymName,
  })? proximityVerifierForTesting;

  const TrainerAbsentRadarScreen({super.key});

  /// Runs the Duty QR scan + Strict Mode GPS verification + check-in flow
  /// directly from any Trainer screen (Floor Hero or Radar tab).
  static Future<void> runDutyQrCheckIn(
    BuildContext context, {
    required SmartGymState state,
    required int trainerIndex,
  }) async {
    if (trainerIndex < 0 || trainerIndex >= state.trainers.length) return;
    HapticFeedback.mediumImpact();
    final p = AppPalette.of(context);
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final gym = state.currentGym;

    // 1. Open QR scanner immediately (zero GPS lag on tap)
    if (bloc.firestoreService != null) {
      final raw = await navigator.push<String>(
        MaterialPageRoute(
          builder: (_) => QrScannerScreen(
            title: 'Duty QR Check-In',
            subtitle: 'Scan the Reception Duty QR at your gym desk.',
            accentColor: p.gold,
          ),
        ),
      );
      if (raw == null || !context.mounted) {
        return;
      }
      final uri = Uri.tryParse(raw);
      final scannedGymId = uri?.queryParameters['gymId'] ?? '';
      final isValidDutyQr = uri?.scheme == 'smartgym' &&
          uri?.host == 'duty' &&
          scannedGymId == gym.id;
      if (!isValidDutyQr) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: p.danger,
            content: const Text(
              'Wrong QR! Please scan your gym\'s Reception Duty QR.',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
        return;
      }
    }

    // 2. After valid scan, verify inside-gym GPS when Strict Mode is ON
    final enforceGps = gym.strictTrainerMode &&
        gym.requireGpsCheckIn &&
        gym.hasLocation &&
        (bloc.firestoreService != null ||
            TrainerAbsentRadarScreen.proximityVerifierForTesting != null);
    if (enforceGps) {
      final verifier = TrainerAbsentRadarScreen.proximityVerifierForTesting ??
          GymLocationService.verifyInsideGym;
      final showDialogSpinner =
          TrainerAbsentRadarScreen.proximityVerifierForTesting == null;
      if (showDialogSpinner && context.mounted) {
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => PopScope(
            canPop: false,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: p.gold,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Verifying gym location...',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      late final GymProximityResult prox;
      try {
        prox = await verifier(
          gymLat: gym.latitude!,
          gymLng: gym.longitude!,
          radiusMeters: gym.checkInRadiusMeters,
          gymName: gym.name,
        );
      } finally {
        if (showDialogSpinner && context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
        }
      }
      if (!context.mounted) return;
      if (!prox.allowed) {
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: p.danger,
            content: Text(
              prox.message,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
        if (prox.openLocationSettings) {
          await Geolocator.openLocationSettings();
        } else if (prox.openAppSettings) {
          await Geolocator.openAppSettings();
        }
        return;
      }
    }

    bloc.add(MarkTrainerDutyCheckInEvent(trainerIndex));
  }

  Future<void> _confirmDeleteMachineGuide(
    BuildContext context,
    MachineGuide guide, {
    VoidCallback? onDeleted,
  }) async {
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: Builder(
          builder: (ctx) {
            final dp = AppPalette.of(ctx);
            return AlertDialog(
              backgroundColor: dp.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: dp.border),
              ),
              title: Text(
                'Delete Machine QR?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: dp.textPrimary,
                ),
              ),
              content: Text(
                'Remove "${guide.name}" (${guide.code}) and its demo video? Any printed QR sticker for this machine will stop showing this guide.',
                style: TextStyle(
                  fontSize: 13,
                  color: dp.textSecondary,
                  height: 1.4,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      color: dp.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  key: const ValueKey('confirm_delete_machine_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: dp.danger,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text(
                    'Delete',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (confirmed != true) return;
    HapticFeedback.mediumImpact();
    bloc.add(DeleteMachineGuideEvent(code: guide.code));
    onDeleted?.call();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: AppTheme.danger,
        content: Text(
          '${guide.name} (${guide.code}) deleted.',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  void _showMachineGuideModal(
    BuildContext context, {
    MachineGuide? existing,
  }) {
    final bloc = context.read<SmartGymBloc>();
    showDialog<void>(
      context: context,
      builder: (ctx) => BlocProvider.value(
        value: bloc,
        child: MachineGuideDialog(
          existing: existing,
          onRequestDelete: existing == null
              ? null
              : () => _confirmDeleteMachineGuide(
                    context,
                    existing,
                    onDeleted: () {
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
        ),
      ),
    );
  }

  void _showSingleMachineQrSheet(
    BuildContext context,
    SmartGymState state,
    MachineGuide guide,
  ) {
    HapticFeedback.selectionClick();
    final gym = state.currentGym;
    final messenger = ScaffoldMessenger.of(context);
    final payload = guide.qrPayloadForGym(gym.id);
    bool exporting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.lightCardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            final p = AppPalette.of(ctx);
            Future<void> runExport({required bool isShare}) async {
              if (exporting) return;
              setSheetState(() => exporting = true);
              try {
                HapticFeedback.mediumImpact();
                final bytes = await MachineQrExportService.buildSingleStickerPdf(
                  gymName: gym.name,
                  gymId: gym.id,
                  guide: guide,
                );
                if (isShare) {
                  await MachineQrExportService.sharePdf(
                    bytes,
                    prefix: 'machine_${guide.code}_${guide.name}',
                    subject: '${gym.name} - ${guide.name} (${guide.code})',
                    text: 'Printable Machine QR Sticker for ${guide.name}.',
                  );
                } else {
                  final path = await MachineQrExportService.savePdfToDownloads(
                    bytes,
                    prefix: 'machine_${guide.code}_${guide.name}',
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  messenger.showSnackBar(
                    SnackBar(
                      backgroundColor: p.goldButton,
                      content: Text(
                        'Sticker PDF saved to $path',
                        style: TextStyle(
                          color: p.onAccent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                }
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    backgroundColor: p.danger,
                    content: Text('Could not export QR sticker: $e'),
                  ),
                );
              } finally {
                if (ctx.mounted) setSheetState(() => exporting = false);
              }
            }

            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      guide.name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${guide.code} • ${guide.muscleSummary}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (guide.hasCustomVideo) ...[
                      const SizedBox(height: 14),
                      MachineInlineVideoPlayer(
                        key: const ValueKey('trainer_qr_sheet_video_player'),
                        videoUrl: guide.videoUrl,
                        localVideoPath: guide.localVideoPath,
                        height: 165,
                        autoPlay: false,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: p.border),
                      ),
                      child: QrImageView(
                        data: payload,
                        size: 190,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Members scan this sticker to see form tips & Watch Form Video.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey(
                          'machine_qr_manage_variations_btn',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4F46E5),
                          side: BorderSide(
                            color: const Color(0xFF4F46E5)
                                .withValues(alpha: 0.4),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showMachineGuideModal(context, existing: guide);
                        },
                        icon: const Icon(Icons.add_circle_outline_rounded,
                            size: 16),
                        label: const Text(
                          'Add / Edit Categories & Variations',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: OutlinedButton.icon(
                              key: const ValueKey(
                                'single_machine_qr_download_btn',
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: p.gold,
                                side: BorderSide(
                                  color: p.gold.withValues(alpha: 0.5),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: exporting
                                  ? null
                                  : () => runExport(isShare: false),
                              icon: const Icon(
                                Icons.download_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Download PDF',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: ElevatedButton.icon(
                              key: const ValueKey(
                                'single_machine_qr_share_btn',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: p.goldButton,
                                foregroundColor: p.onAccent,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: exporting
                                  ? null
                                  : () => runExport(isShare: true),
                              icon: const Icon(Icons.share_rounded, size: 18),
                              label: const Text(
                                'Share QR',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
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
            );
          },
        ),
      ),
    );
  }

  void _showBulkMachineQrSheet(BuildContext context, SmartGymState state) {
    HapticFeedback.selectionClick();
    final gym = state.currentGym;
    final guides = state.machineGuides;
    if (guides.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    bool exporting = false;
    final pages = (guides.length / 6).ceil();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.lightCardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            final p = AppPalette.of(ctx);
            Future<void> runBulk({required bool isShare}) async {
              if (exporting) return;
              setSheetState(() => exporting = true);
              try {
                HapticFeedback.mediumImpact();
                final bytes =
                    await MachineQrExportService.buildAllStickersSheetPdf(
                  gymName: gym.name,
                  gymId: gym.id,
                  guides: guides,
                );
                if (isShare) {
                  await MachineQrExportService.sharePdf(
                    bytes,
                    prefix: '${gym.name}_all_machine_qrs',
                    subject: '${gym.name} - All Machine QR Stickers',
                    text:
                        'Printable A4 sheet with ${guides.length} machine QR stickers for ${gym.name}.',
                  );
                } else {
                  final path = await MachineQrExportService.savePdfToDownloads(
                    bytes,
                    prefix: '${gym.name}_all_machine_qrs',
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  messenger.showSnackBar(
                    SnackBar(
                      backgroundColor: p.goldButton,
                      content: Text(
                        'All ${guides.length} QR stickers saved to $path',
                        style: TextStyle(
                          color: p.onAccent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                }
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    backgroundColor: p.danger,
                    content: Text('Could not export all QR stickers: $e'),
                  ),
                );
              } finally {
                if (ctx.mounted) setSheetState(() => exporting = false);
              }
            }

            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'All Machine QR Stickers (${guides.length})',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Generates $pages printable A4 ${pages == 1 ? 'page' : 'pages'} (6 cut-out stickers/page). Print on sticker paper, cut, and paste onto each machine.',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      key: const ValueKey('bulk_machine_qr_download_btn'),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: p.border),
                      ),
                      leading: Icon(Icons.download_rounded, color: p.gold),
                      title: Text(
                        'Download All (A4 Sticker Sheet PDF)',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        'Save PDF to Downloads for printing',
                        style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                      ),
                      onTap: exporting ? null : () => runBulk(isShare: false),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      key: const ValueKey('bulk_machine_qr_share_btn'),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: p.border),
                      ),
                      leading: Icon(Icons.share_rounded, color: p.cyan),
                      title: Text(
                        'Share All (WhatsApp / Print Shop PDF)',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        'Send printable A4 QR sheet',
                        style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                      ),
                      onTap: exporting ? null : () => runBulk(isShare: true),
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                  children: [
                    // 1. Trainer Duty Attendance (Unified Grouped White Card)
                    Row(
                      children: [
                        Text(
                          'Duty Attendance',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (state.trainers.isNotEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.border),
                          boxShadow: p.cardShadow,
                        ),
                        child: Column(
                          children: List.generate(state.trainers.length, (i) {
                            final t = state.trainers[i];
                            final isLast = i == state.trainers.length - 1;
                            final hasIdentifiedTrainer =
                                state.loggedInTrainerProfile != null ||
                                    (state.partnerRole.name == 'trainer' &&
                                        (state.authenticatedPhone.isNotEmpty ||
                                            state.loggedInTrainerName
                                                .isNotEmpty));
                            final isSelf = state.isCurrentTrainerProfile(t);
                            final showScanButton = !t.isOnDutyToday &&
                                (!hasIdentifiedTrainer || isSelf);
                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 13,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: t.isOnDutyToday
                                              ? p.accent
                                              : p.amber,
                                        ),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              t.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              t.radarDutySubtitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                                color: t.isOnDutyToday
                                                    ? p.accent
                                                    : p.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (showScanButton)
                                        FilledButton(
                                          key: ValueKey(
                                            'trainer_scan_duty_btn_${t.id}',
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: p.goldButton,
                                            foregroundColor: p.onAccent,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          onPressed: () =>
                                              TrainerAbsentRadarScreen
                                                  .runDutyQrCheckIn(
                                            context,
                                            state: state,
                                            trainerIndex: i,
                                          ),
                                          child: Text(
                                            'Scan Duty QR',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: p.onAccent,
                                            ),
                                          ),
                                        )
                                      else if (!t.isOnDutyToday)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                p.amber.withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            'Off Duty',
                                            style: TextStyle(
                                              color: p.amber,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accent
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            'On Duty',
                                            style: TextStyle(
                                              color: p.accent,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (!isLast)
                                  Divider(
                                    height: 1,
                                    indent: 35,
                                    endIndent: 14,
                                    color: p.border,
                                  ),
                              ],
                            );
                          }),
                        ),
                      ),

                    const SizedBox(height: 22),

                    // 2. Live At-Risk Members
                    Builder(
                      builder: (context) {
                        final churnRisks =
                            MemberIntelligenceService.evaluateChurnRisks(
                          members: state.members,
                          gymName: state.currentGym.name,
                        );
                        if (churnRisks.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'At-Risk Members',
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
                                    color: p.danger.withValues(alpha: 0.11),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    '${churnRisks.length}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: p.danger,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ...churnRisks.take(5).map((risk) {
                              final riskColor = switch (risk.level) {
                                ChurnRiskLevel.critical => p.danger,
                                ChurnRiskLevel.high => p.amber,
                                ChurnRiskLevel.moderate => p.gold,
                              };
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(15),
                                decoration: BoxDecoration(
                                  color: p.card,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: p.border),
                                  boxShadow: p.cardShadow,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  risk.member.respectfulName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14.5,
                                                    color: p.textPrimary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: riskColor.withValues(
                                                    alpha: 0.12,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  '${risk.score}% Risk',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: riskColor,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${risk.member.planTitle} · ${risk.reason}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            p.accent.withValues(alpha: 0.12),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () {
                                        HapticFeedback.mediumImpact();
                                        MemberWhatsAppService.launchMessage(
                                          context: context,
                                          phone: risk.member.phone,
                                          message:
                                              risk.suggestedWhatsAppMessage,
                                        );
                                      },
                                      child: Text(
                                        'WhatsApp',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: p.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 12),
                          ],
                        );
                      },
                    ),

                    // 3. 5-Day Absent Member Radar
                    Row(
                      children: [
                        Text(
                          '5-Day Absentees',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: p.textSecondary,
                          ),
                        ),
                        if (state.missingMembers.isNotEmpty) ...[
                          const SizedBox(width: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.11),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '${state.missingMembers.length}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: p.danger,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (state.missingMembers.isEmpty)
                      const CredEmptyState(
                        icon: Icons.verified_user_outlined,
                        label: 'No 5-day absentees.',
                      )
                    else
                      ...List.generate(state.missingMembers.length, (i) {
                        final m = state.missingMembers[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: p.card,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: p.border),
                            boxShadow: p.cardShadow,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${m.name} · ${m.daysMissing}d Absent',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${m.planName} · Last: ${m.lastMuscleTrained}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  backgroundColor: m.contacted
                                      ? p.bg
                                      : p.accent.withValues(alpha: 0.12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  HapticFeedback.mediumImpact();
                                  context
                                      .read<SmartGymBloc>()
                                      .add(RescueMissingMemberEvent(i));
                                  final matched = state.members.where(
                                    (gm) =>
                                        gm.name.trim().toLowerCase() ==
                                        m.name.trim().toLowerCase(),
                                  );
                                  if (matched.isNotEmpty) {
                                    final gm = matched.first;
                                    MemberWhatsAppService.launchMessage(
                                      context: context,
                                      phone: gm.phone,
                                      message:
                                          'Hi ${gm.respectfulName}, we missed you at *${state.currentGym.name}* (${m.daysMissing} days since your ${m.lastMuscleTrained} session). Ready for a quick comeback workout today?',
                                    );
                                  }
                                },
                                child: Text(
                                  m.contacted ? 'Pinged' : 'WhatsApp',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: m.contacted ? p.textMuted : p.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                    const SizedBox(height: 22),

                    // 4. Machine QR Video Guides Management
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Machine QRs',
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
                                  '${state.machineGuides.length}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: p.gold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (state.machineGuides.isNotEmpty)
                          TextButton.icon(
                            key: const ValueKey('machine_qr_all_btn'),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                _showBulkMachineQrSheet(context, state),
                            icon: Icon(
                              Icons.print_rounded,
                              size: 15,
                              color: p.textSecondary,
                            ),
                            label: Text(
                              'All QRs',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Material(
                          color: p.goldButton,
                          borderRadius: BorderRadius.circular(99),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: () => _showMachineGuideModal(context),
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
                                      color: p.onAccent,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (state.machineGuides.isEmpty)
                      const CredEmptyState(
                        icon: Icons.qr_code_2_rounded,
                        label: 'No machine QRs added yet.',
                      )
                    else
                      ...state.machineGuides.map((guide) {
                        final subtitleText = guide.mistakeTip.trim().isNotEmpty
                            ? '${guide.muscleSummary} · ${guide.mistakeTip.trim()}'
                            : guide.muscleSummary;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color: p.card,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => _showSingleMachineQrSheet(
                                context,
                                state,
                                guide,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: p.border),
                                  boxShadow: p.cardShadow,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.bg,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: p.gold.withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Text(
                                        guide.code,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          color: p.gold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            guide.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                          if (guide.isMultiExercise ||
                                              !guide.hasCustomVideo) ...[
                                            const SizedBox(height: 3),
                                            Wrap(
                                              spacing: 5,
                                              runSpacing: 4,
                                              children: [
                                                if (guide.isMultiExercise)
                                                  Container(
                                                    key: ValueKey(
                                                      'machine_multi_ex_badge_${guide.code}',
                                                    ),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: p.gold.withValues(
                                                        alpha: 0.12,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        6,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      '${guide.effectiveExercises.length} EX',
                                                      style: TextStyle(
                                                        fontSize: 8.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: p.gold,
                                                        letterSpacing: 0.4,
                                                      ),
                                                    ),
                                                  ),
                                                if (!guide.hasCustomVideo)
                                                  Container(
                                                    key: ValueKey(
                                                      'machine_no_video_badge_${guide.code}',
                                                    ),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: p.danger
                                                          .withValues(
                                                        alpha: 0.10,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        6,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'NO VIDEO',
                                                      style: TextStyle(
                                                        fontSize: 8.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: p.danger,
                                                        letterSpacing: 0.4,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                          const SizedBox(height: 2),
                                          Text(
                                            subtitleText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      key: ValueKey(
                                        'machine_edit_item_${guide.code}',
                                      ),
                                      tooltip: 'Edit Machine / Video',
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        backgroundColor: const Color(0xFF4F46E5)
                                            .withValues(alpha: 0.11),
                                        foregroundColor:
                                            const Color(0xFF4F46E5),
                                      ),
                                      onPressed: () => _showMachineGuideModal(
                                        context,
                                        existing: guide,
                                      ),
                                      icon: const Icon(
                                        Icons.edit_rounded,
                                        size: 17,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      key: ValueKey(
                                        'machine_delete_item_${guide.code}',
                                      ),
                                      tooltip: 'Delete Machine QR',
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        backgroundColor:
                                            p.danger.withValues(alpha: 0.10),
                                        foregroundColor: p.danger,
                                      ),
                                      onPressed: () =>
                                          _confirmDeleteMachineGuide(
                                        context,
                                        guide,
                                      ),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 17,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      key: ValueKey(
                                        'machine_qr_item_${guide.code}',
                                      ),
                                      tooltip: 'View / Print QR Sticker',
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        backgroundColor:
                                            p.gold.withValues(alpha: 0.12),
                                        foregroundColor: p.gold,
                                      ),
                                      onPressed: () =>
                                          _showSingleMachineQrSheet(
                                        context,
                                        state,
                                        guide,
                                      ),
                                      icon: const Icon(
                                        Icons.qr_code_2_rounded,
                                        size: 19,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
}
