import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../core/widgets/machine_inline_video_player.dart';
import '../../../../data/services/gym_location_service.dart';
import '../../../../data/services/machine_qr_export_service.dart';
import '../../../../data/services/machine_video_service.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../domain/models/machine_guide.dart';
import '../../../../domain/services/member_intelligence_service.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../../owner/screens/owner_home_quick_sheets.dart';
import '../../shared/qr_scanner_screen.dart';

class TrainerAbsentRadarScreen extends StatelessWidget {
  @visibleForTesting
  static Future<GymProximityResult> Function({
    required double gymLat,
    required double gymLng,
    required int radiusMeters,
    required String gymName,
  })? proximityVerifierForTesting;

  const TrainerAbsentRadarScreen({super.key});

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
    final isEdit = existing != null;
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    String nextAvailableCode() {
      final used = bloc.state.machineGuides
          .map((g) => g.code.trim().toLowerCase())
          .toSet();
      var n = bloc.state.machineGuides.length + 1;
      while (used.contains('qr #$n')) {
        n++;
      }
      return 'QR #$n';
    }

    final codeCtrl = TextEditingController(
      text: isEdit ? existing.code : nextAvailableCode(),
    );
    final nameCtrl = TextEditingController(text: isEdit ? existing.name : '');
    final muscleCtrl = TextEditingController(
      text: isEdit ? existing.muscle : 'Shoulders • Side Delt',
    );
    final tipCtrl = TextEditingController(
      text: isEdit
          ? existing.mistakeTip
          : 'Lead with elbows; keep traps relaxed.',
    );
    String? modalError;
    String existingVideoUrl = isEdit ? existing.videoUrl.trim() : '';
    String existingLocalVideoPath =
        isEdit ? existing.localVideoPath.trim() : '';
    String existingTrainerName = isEdit ? existing.trainerName.trim() : '';
    bool videoMarkedDeleted = false;
    bool showedNoVideoWarning = false;
    CompressedMachineVideo? compressedVideo;
    bool processingVideo = false;
    bool uploadingVideo = false;
    String? videoStatus;

    showDialog(
      context: context,
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) {
            final dp = AppPalette.of(ctx);
            final hasExistingVideo = (existingVideoUrl.isNotEmpty ||
                    existingLocalVideoPath.isNotEmpty) &&
                !videoMarkedDeleted;
            final hasAnyVideo = compressedVideo != null || hasExistingVideo;

            Future<void> captureVideo(ImageSource source) async {
              if (processingVideo || uploadingVideo) return;
              HapticFeedback.selectionClick();
              setDialogState(() {
                processingVideo = true;
                modalError = null;
                showedNoVideoWarning = false;
                videoStatus = 'Compressing 15s clip to 480p...';
              });
              final res = await MachineVideoService.pickAndCompress15sVideo(
                source: source,
              );
              if (!ctx.mounted) return;
              setDialogState(() {
                processingVideo = false;
                if (res.error != null) {
                  modalError = res.error;
                  videoStatus = null;
                } else if (res.video != null) {
                  compressedVideo = res.video;
                  videoMarkedDeleted = false;
                  videoStatus =
                      '${res.video!.durationSeconds}s • ${res.video!.readableSize} • Ready';
                } else {
                  videoStatus = null;
                }
              });
            }

            Future<void> submitGuide({required bool allowWithoutVideo}) async {
              final code = codeCtrl.text.trim();
              final name = nameCtrl.text.trim();
              final muscle = muscleCtrl.text.trim();
              final tip = tipCtrl.text.trim();

              if (code.isEmpty || name.isEmpty) {
                HapticFeedback.heavyImpact();
                setDialogState(() {
                  modalError = 'Enter both a sticker code and machine name.';
                });
                return;
              }
              if (!isEdit &&
                  bloc.state.machineGuides.any(
                    (g) => g.code.trim().toLowerCase() == code.toLowerCase(),
                  )) {
                HapticFeedback.heavyImpact();
                setDialogState(() {
                  modalError =
                      'Sticker code "$code" already exists. Use a new code or edit it.';
                });
                return;
              }
              if (muscle.isEmpty) {
                HapticFeedback.heavyImpact();
                setDialogState(() {
                  modalError = 'Enter the target muscle group.';
                });
                return;
              }
              if (tip.isEmpty) {
                HapticFeedback.heavyImpact();
                setDialogState(() {
                  modalError = 'Enter a short trainer posture tip.';
                });
                return;
              }
              if (!hasAnyVideo && !allowWithoutVideo) {
                HapticFeedback.heavyImpact();
                setDialogState(() {
                  showedNoVideoWarning = true;
                  modalError =
                      'No 15s demo video added. Record/pick a clip above, or tap "Save Without Video" below.';
                });
                return;
              }

              String finalVideoUrl =
                  hasExistingVideo ? existingVideoUrl : '';
              String finalLocalVideoPath =
                  hasExistingVideo ? existingLocalVideoPath : '';
              String finalTrainerName = hasExistingVideo
                  ? existingTrainerName
                  : '';

              if (compressedVideo != null) {
                setDialogState(() {
                  uploadingVideo = true;
                  modalError = null;
                  videoStatus = 'Uploading 480p clip...';
                });
                final upload = await MachineVideoService.uploadToCloudflareR2(
                  video: compressedVideo!,
                  gymId: bloc.state.currentGym.id,
                  machineCode: code,
                );
                if (!ctx.mounted) return;
                if (upload.isSuccess) {
                  finalVideoUrl = upload.videoUrl!;
                  finalLocalVideoPath = '';
                  finalTrainerName = bloc.state.loggedInTrainerName;
                } else if (upload.pendingR2Setup) {
                  if (upload.hasLocalPreview) {
                    finalLocalVideoPath = upload.localVideoPath!;
                    finalTrainerName = bloc.state.loggedInTrainerName;
                  }
                  messenger.showSnackBar(
                    SnackBar(
                      backgroundColor: dp.gold,
                      content: Text(
                        'Machine QR & 15s clip saved on this phone! Connect Cloudflare R2 later to stream to all members.',
                        style: TextStyle(
                          color: dp.onAccent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                } else {
                  setDialogState(() {
                    uploadingVideo = false;
                    videoStatus = null;
                    modalError = upload.error ??
                        'Video upload failed. Please try again.';
                  });
                  return;
                }
              }

              if (isEdit) {
                bloc.add(
                  UpdateMachineGuideEvent(
                    code: code,
                    name: name,
                    muscle: muscle,
                    mistakeTip: tip,
                    videoUrl: finalVideoUrl,
                    trainerName: finalTrainerName,
                    localVideoPath: finalLocalVideoPath,
                  ),
                );
              } else {
                bloc.add(
                  AddMachineGuideEvent(
                    code: code,
                    name: name,
                    muscle: muscle,
                    mistakeTip: tip,
                    videoUrl: finalVideoUrl,
                    trainerName: finalTrainerName,
                    localVideoPath: finalLocalVideoPath,
                  ),
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
            }

            InputDecoration dec(String label, {String? hint}) =>
                InputDecoration(
                  labelText: label,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    color: dp.textSecondary,
                  ),
                  hintText: hint,
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: dp.textMuted,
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
                );
            return AlertDialog(
              backgroundColor: dp.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: dp.border),
              ),
              title: Text(
                isEdit
                    ? 'Edit Machine QR Video Guide'
                    : 'Add Machine QR Video Guide',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: dp.textPrimary,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('machine_code_input'),
                      controller: codeCtrl,
                      enabled: !isEdit,
                      onChanged: (_) {
                        if (modalError != null) {
                          setDialogState(() => modalError = null);
                        }
                      },
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isEdit ? dp.textMuted : dp.textPrimary,
                      ),
                      decoration: dec(
                        isEdit
                            ? 'Sticker Code (Locked)'
                            : 'Sticker Code (e.g. QR #18)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('machine_name_input'),
                      controller: nameCtrl,
                      onChanged: (_) {
                        if (modalError != null) {
                          setDialogState(() => modalError = null);
                        }
                      },
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: dp.textPrimary,
                      ),
                      decoration: dec(
                        'Machine Name',
                        hint: 'e.g. Cable Lateral Raise',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('machine_muscle_input'),
                      controller: muscleCtrl,
                      onChanged: (_) {
                        if (modalError != null) {
                          setDialogState(() => modalError = null);
                        }
                      },
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: dp.textPrimary,
                      ),
                      decoration: dec('Target Muscle'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('machine_tip_input'),
                      controller: tipCtrl,
                      onChanged: (_) {
                        if (modalError != null) {
                          setDialogState(() => modalError = null);
                        }
                      },
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: dp.textPrimary,
                      ),
                      decoration: dec('Trainer Posture Tip'),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: dp.bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: showedNoVideoWarning && !hasAnyVideo
                              ? dp.danger.withValues(alpha: 0.7)
                              : dp.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TRAINER 15s DEMO VIDEO',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                              color: dp.textMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const ValueKey(
                                    'machine_record_video_btn',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: dp.gold,
                                    side: BorderSide(
                                      color: dp.gold.withValues(alpha: 0.45),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: processingVideo || uploadingVideo
                                      ? null
                                      : () => captureVideo(ImageSource.camera),
                                  icon: const Icon(
                                    Icons.videocam_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    hasAnyVideo ? 'Replace' : 'Record 15s',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const ValueKey('machine_pick_video_btn'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: dp.cyan,
                                    side: BorderSide(
                                      color: dp.cyan.withValues(alpha: 0.45),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: processingVideo || uploadingVideo
                                      ? null
                                      : () => captureVideo(ImageSource.gallery),
                                  icon: const Icon(
                                    Icons.video_library_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Gallery',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (processingVideo || uploadingVideo) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: dp.gold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    videoStatus ?? 'Processing video...',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: dp.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ] else if (compressedVideo != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: dp.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: dp.accent.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 15,
                                    color: dp.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Compressed: ${compressedVideo!.durationSeconds}s • ${compressedVideo!.readableSize} • Ready',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: dp.accent,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    key: const ValueKey(
                                      'machine_remove_recorded_video_btn',
                                    ),
                                    onTap: () => setDialogState(() {
                                      compressedVideo = null;
                                      videoStatus = null;
                                    }),
                                    child: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 17,
                                      color: dp.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else if (hasExistingVideo) ...[
                            const SizedBox(height: 8),
                            MachineInlineVideoPlayer(
                              key: const ValueKey(
                                'machine_edit_video_preview',
                              ),
                              videoUrl: existingVideoUrl,
                              localVideoPath: existingLocalVideoPath,
                              height: 145,
                              autoPlay: false,
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: dp.cyan.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: dp.cyan.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.play_circle_fill_rounded,
                                    size: 16,
                                    color: dp.cyan,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      existingVideoUrl.isEmpty &&
                                              existingLocalVideoPath.isNotEmpty
                                          ? 'Saved on phone • Tap video to play'
                                          : (existingTrainerName.isNotEmpty
                                              ? 'Video attached • $existingTrainerName'
                                              : 'Trainer demo video attached'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: dp.cyan,
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    key: const ValueKey(
                                      'machine_delete_video_btn',
                                    ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: dp.danger,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () {
                                      HapticFeedback.mediumImpact();
                                      bloc.add(
                                        DeleteMachineVideoEvent(
                                          code: existing!.code,
                                        ),
                                      );
                                      setDialogState(() {
                                        videoMarkedDeleted = true;
                                        existingVideoUrl = '';
                                        existingLocalVideoPath = '';
                                        existingTrainerName = '';
                                        showedNoVideoWarning = false;
                                        modalError = null;
                                      });
                                      messenger.showSnackBar(
                                        SnackBar(
                                          backgroundColor: dp.danger,
                                          content: const Text(
                                            'Trainer demo video deleted.',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 14,
                                    ),
                                    label: const Text(
                                      'Delete',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 5),
                            Text(
                              videoMarkedDeleted
                                  ? 'Video deleted. Record a new 15s clip or save without video.'
                                  : 'Auto-compressed to 480p (~1.5 MB). Recommended for every machine QR.',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: dp.textMuted,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (modalError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        modalError!,
                        key: const ValueKey('machine_modal_error'),
                        style: TextStyle(
                          color: dp.danger,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (isEdit)
                  TextButton.icon(
                    key: const ValueKey('machine_modal_delete_btn'),
                    style: TextButton.styleFrom(foregroundColor: dp.danger),
                    onPressed: uploadingVideo
                        ? null
                        : () => _confirmDeleteMachineGuide(
                              context,
                              existing,
                              onDeleted: () {
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                            ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text(
                      'Delete',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                TextButton(
                  onPressed: uploadingVideo ? null : () => Navigator.pop(ctx),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      color: dp.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (showedNoVideoWarning && !hasAnyVideo)
                  TextButton(
                    key: const ValueKey('machine_save_without_video_btn'),
                    onPressed: processingVideo || uploadingVideo
                        ? null
                        : () => submitGuide(allowWithoutVideo: true),
                    child: Text(
                      'Save Without Video',
                      style: TextStyle(
                        color: dp.gold,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                FilledButton(
                  key: const ValueKey('machine_save_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: dp.goldButton,
                    foregroundColor: dp.onAccent,
                  ),
                  onPressed: processingVideo || uploadingVideo
                      ? null
                      : () => submitGuide(
                            allowWithoutVideo: videoMarkedDeleted,
                          ),
                  child: Text(
                    uploadingVideo
                        ? 'Uploading...'
                        : (isEdit ? 'Save Changes' : 'Save Machine QR'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
          },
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
                      '${guide.code} • ${guide.muscle}',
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
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 32),
                  children: [
                    // 0. Live Gym Floor Occupancy Card (Opens Live Floor Bottom Sheet)
                    Builder(
                      builder: (context) {
                        final maxCap = state.currentGym.maxCapacity <= 0
                            ? 60
                            : state.currentGym.maxCapacity;
                        final ratio =
                            (state.liveCrowd / maxCap).clamp(0.0, 1.0);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: InkWell(
                            key: const ValueKey('trainer_live_floor_card'),
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => showLiveFloorSheet(context),
                            child: CredMetalCard(
                              glowColor: p.accent,
                              padding: const EdgeInsets.all(16),
                              borderRadius: 18,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: p.accent
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          Icons.sensors_rounded,
                                          size: 18,
                                          color: p.accent,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'LIVE IN FLOOR • ${state.liveCrowd} / $maxCap',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w900,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${state.membersInFloor.length} checked-in member(s) • ${state.trainersOnFloor.length} coach(es) on duty',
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
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.accent
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          'View Floor →',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w900,
                                            color: p.accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: ratio,
                                      minHeight: 6,
                                      backgroundColor: p.border,
                                      valueColor:
                                          AlwaysStoppedAnimation<Color>(
                                        ratio > 0.85 ? p.amber : p.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                    // 1. Trainer Morning Duty Check-In
                    Text(
                      'TRAINER DUTY ATTENDANCE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...List.generate(state.trainers.length, (i) {
                      final t = state.trainers[i];
                      final hasIdentifiedTrainer =
                          state.loggedInTrainerProfile != null ||
                              (state.partnerRole.name == 'trainer' &&
                                  (state.authenticatedPhone.isNotEmpty ||
                                      state.loggedInTrainerName.isNotEmpty));
                      final isSelf = state.isCurrentTrainerProfile(t);
                      final showScanButton = !t.isOnDutyToday &&
                          (!hasIdentifiedTrainer || isSelf);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CredMetalCard(
                          glowColor: t.isOnDutyToday ? p.accent : p.amber,
                          padding: const EdgeInsets.all(16),
                          borderRadius: 18,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14.5,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      t.radarDutySubtitle,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: t.isOnDutyToday
                                            ? p.accent
                                            : p.amber,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (showScanButton)
                                FilledButton.tonal(
                                  key: ValueKey('trainer_scan_duty_btn_${t.id}'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: p.goldButton,
                                    foregroundColor: p.onAccent,
                                  ),
                                  onPressed: () async {
                                    HapticFeedback.mediumImpact();
                                    final bloc = context.read<SmartGymBloc>();
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    final navigator = Navigator.of(context);
                                    final gym = state.currentGym;

                                    // 1. Open QR scanner immediately (zero GPS lag on tap)
                                    if (bloc.firestoreService != null) {
                                      final raw = await navigator.push<String>(
                                        MaterialPageRoute(
                                          builder: (_) => QrScannerScreen(
                                            title: 'Duty QR Check-In',
                                            subtitle:
                                                'Scan the Reception Duty QR at your gym desk.',
                                            accentColor: p.gold,
                                          ),
                                        ),
                                      );
                                      if (raw == null || !context.mounted) {
                                        return;
                                      }
                                      final uri = Uri.tryParse(raw);
                                      final scannedGymId =
                                          uri?.queryParameters['gymId'] ?? '';
                                      final isValidDutyQr =
                                          uri?.scheme == 'smartgym' &&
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
                                            TrainerAbsentRadarScreen
                                                    .proximityVerifierForTesting !=
                                                null);
                                    if (enforceGps) {
                                      final verifier = TrainerAbsentRadarScreen
                                              .proximityVerifierForTesting ??
                                          GymLocationService.verifyInsideGym;
                                      final showDialogSpinner =
                                          TrainerAbsentRadarScreen
                                                  .proximityVerifierForTesting ==
                                              null;
                                      if (showDialogSpinner &&
                                          context.mounted) {
                                        showDialog<void>(
                                          context: context,
                                          barrierDismissible: false,
                                          builder: (_) => PopScope(
                                            canPop: false,
                                            child: Center(
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 20,
                                                  vertical: 16,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.card,
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    SizedBox(
                                                      width: 18,
                                                      height: 18,
                                                      child:
                                                          CircularProgressIndicator(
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
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        decoration:
                                                            TextDecoration.none,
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
                                        if (showDialogSpinner &&
                                            context.mounted) {
                                          Navigator.of(
                                            context,
                                            rootNavigator: true,
                                          ).pop();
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
                                          await Geolocator
                                              .openLocationSettings();
                                        } else if (prox.openAppSettings) {
                                          await Geolocator.openAppSettings();
                                        }
                                        return;
                                      }
                                    }

                                    bloc.add(MarkTrainerDutyCheckInEvent(i));
                                  },
                                  child: Text(
                                    'Scan Duty QR',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      color: p.onAccent,
                                    ),
                                  ),
                                )
                              else if (!t.isOnDutyToday)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.amber.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'OFF DUTY',
                                    style: TextStyle(
                                      color: p.amber,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const SizedBox(height: 16),

                    // 2. Live Churn Risk & 5-Day Absent Member Radar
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
                            Text(
                              'CHURN SHIELD • LIVE AT-RISK MEMBERS (${churnRisks.length})',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.4,
                                color: p.textMuted,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ...churnRisks.take(5).map((risk) {
                              final riskColor = switch (risk.level) {
                                ChurnRiskLevel.critical => p.danger,
                                ChurnRiskLevel.high => p.amber,
                                ChurnRiskLevel.moderate => p.gold,
                              };
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: CredMetalCard(
                                  glowColor: riskColor,
                                  padding: const EdgeInsets.all(16),
                                  borderRadius: 18,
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
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 14.5,
                                                      color: p.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: riskColor.withValues(
                                                      alpha: 0.14,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      6,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'RISK ${risk.score}%',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: riskColor,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${risk.member.planTitle} • ${risk.reason}',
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
                                          backgroundColor: p.accent
                                              .withValues(alpha: 0.12),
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
                                            fontWeight: FontWeight.w900,
                                            color: p.accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                            const SizedBox(height: 10),
                          ],
                        );
                      },
                    ),

                    // 3. 5-Day Absent Member Radar
                    Text(
                      '5-DAY ABSENT MEMBER RADAR',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: p.textMuted,
                      ),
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
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CredMetalCard(
                          glowColor: p.danger,
                          padding: const EdgeInsets.all(16),
                          borderRadius: 18,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${m.name}  •  ${m.daysMissing}d Absent',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14.5,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${m.planName} • Last: ${m.lastMuscleTrained}',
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
                                  backgroundColor: m.contacted
                                      ? p.bg
                                      : p.accent.withValues(alpha: 0.12),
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
                                    fontWeight: FontWeight.w900,
                                    color: m.contacted ? p.textMuted : p.accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const SizedBox(height: 18),

                    // 4. Machine QR Video Guides Management
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'SMART MACHINE QR VIDEOS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: p.textMuted,
                            ),
                          ),
                        ),
                        if (state.machineGuides.isNotEmpty)
                          TextButton.icon(
                            key: const ValueKey('machine_qr_all_btn'),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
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
                              color: p.cyan,
                            ),
                            label: Text(
                              'All QRs',
                              style: TextStyle(
                                color: p.cyan,
                                fontWeight: FontWeight.w800,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _showMachineGuideModal(context),
                          icon: Icon(
                            Icons.add_circle_outline_rounded,
                            size: 16,
                            color: p.gold,
                          ),
                          label: Text(
                            'Add',
                            style: TextStyle(
                              color: p.gold,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (state.machineGuides.isEmpty)
                      const CredEmptyState(
                        icon: Icons.qr_code_2_rounded,
                        label: 'No machine QRs added yet.',
                      )
                    else
                      ...state.machineGuides.map((guide) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CredMetalCard(
                          glowColor: p.gold,
                          padding: const EdgeInsets.all(14),
                          borderRadius: 18,
                          onTap: () =>
                              _showSingleMachineQrSheet(context, state, guide),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: p.cardSubtle,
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
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              guide.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 14,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                          ),
                                          if (!guide.hasCustomVideo) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              key: ValueKey(
                                                'machine_no_video_badge_${guide.code}',
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: p.danger
                                                    .withValues(alpha: 0.10),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: p.danger
                                                      .withValues(alpha: 0.30),
                                                ),
                                              ),
                                              child: Text(
                                                'NO VIDEO',
                                                style: TextStyle(
                                                  fontSize: 8.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: p.danger,
                                                  letterSpacing: 0.4,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        '${guide.muscle} • ${guide.mistakeTip}',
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
                              const SizedBox(width: 4),
                              IconButton(
                                key: ValueKey(
                                  'machine_edit_item_${guide.code}',
                                ),
                                tooltip: 'Edit Machine / Video',
                                visualDensity: VisualDensity.compact,
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      p.cyan.withValues(alpha: 0.12),
                                  foregroundColor: p.cyan,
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
                                    _confirmDeleteMachineGuide(context, guide),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                key: ValueKey('machine_qr_item_${guide.code}'),
                                tooltip: 'View / Print QR Sticker',
                                visualDensity: VisualDensity.compact,
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      p.gold.withValues(alpha: 0.12),
                                  foregroundColor: p.gold,
                                ),
                                onPressed: () => _showSingleMachineQrSheet(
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
