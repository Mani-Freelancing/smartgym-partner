import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/machine_inline_video_player.dart';
import '../../../../data/services/machine_video_service.dart';
import '../../../../domain/models/machine_guide.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';

/// Clean floating dialog (`16px` horizontal inset) for adding or editing a
/// Smart Machine QR with expandable/collapsible exercise category cards.
class MachineGuideDialog extends StatefulWidget {
  const MachineGuideDialog({
    super.key,
    this.existing,
    this.onRequestDelete,
  });

  final MachineGuide? existing;
  final VoidCallback? onRequestDelete;

  @override
  State<MachineGuideDialog> createState() => _MachineGuideDialogState();
}

class _MachineGuideDialogState extends State<MachineGuideDialog> {
  static const List<String> _muscleChoices = [
    'Triceps',
    'Biceps',
    'Chest',
    'Back',
    'Shoulders',
    'Legs',
    'Core',
  ];

  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _variationCtrl;

  late final List<MachineExercise> _exercises;
  final Set<String> _expandedCategories = <String>{};

  late bool _showAddForm;
  String? _addingToCategory;

  String _existingVideoUrl = '';
  String _existingLocalVideoPath = '';
  String _existingTrainerName = '';
  bool _videoMarkedDeleted = false;

  CompressedMachineVideo? _formVideo;
  bool _processingVideo = false;
  bool _uploadingVideo = false;
  String? _videoStatus;

  bool _showedNoVideoWarning = false;
  String? _modalError;

  bool get _isEdit => widget.existing != null;

  bool get _hasExistingVideo =>
      (_existingVideoUrl.isNotEmpty || _existingLocalVideoPath.isNotEmpty) &&
      !_videoMarkedDeleted;

  bool get _hasAnyVideo =>
      _formVideo != null ||
      _hasExistingVideo ||
      _exercises.any((e) => e.hasCustomVideo);

  @override
  void initState() {
    super.initState();
    final bloc = context.read<SmartGymBloc>();
    final existing = widget.existing;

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

    _codeCtrl = TextEditingController(
      text: existing != null ? existing.code : nextAvailableCode(),
    );
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _categoryCtrl = TextEditingController(text: 'Triceps');
    _variationCtrl = TextEditingController();

    _exercises = existing != null
        ? List<MachineExercise>.from(existing.effectiveExercises)
        : <MachineExercise>[];

    _existingVideoUrl = existing?.videoUrl.trim() ?? '';
    _existingLocalVideoPath = existing?.localVideoPath.trim() ?? '';
    _existingTrainerName = existing?.trainerName.trim() ?? '';

    // New machine opens directly with the Add Exercise form;
    // Edit machine starts with all saved categories neatly shrunk.
    _showAddForm = _exercises.isEmpty;
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _variationCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureFormVideo(ImageSource source) async {
    if (_processingVideo || _uploadingVideo) return;
    HapticFeedback.selectionClick();
    setState(() {
      _processingVideo = true;
      _modalError = null;
      _showedNoVideoWarning = false;
      _videoStatus = source == ImageSource.camera
          ? 'Recording & compressing 15s clip...'
          : 'Compressing 15s clip to 480p...';
    });
    try {
      final res = await MachineVideoService.pickAndCompress15sVideo(
        source: source,
      );
      if (!mounted) return;
      setState(() {
        _processingVideo = false;
        if (res.error != null) {
          _modalError = res.error;
          _videoStatus = null;
        } else if (res.video != null) {
          _formVideo = res.video;
          _videoMarkedDeleted = false;
          _videoStatus =
              '${res.video!.durationSeconds}s • ${res.video!.readableSize} • Ready';
        } else {
          _videoStatus = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _processingVideo = false;
        _videoStatus = null;
        _modalError = 'Video error: $e';
      });
    }
  }

  Future<({String videoUrl, String localPath, bool ok})> _uploadVideoIfNeeded(
    CompressedMachineVideo? video,
    String suffix,
  ) async {
    if (video == null) {
      return (videoUrl: '', localPath: '', ok: true);
    }
    final bloc = context.read<SmartGymBloc>();
    final messenger = ScaffoldMessenger.of(context);
    final dp = AppPalette.of(context);

    setState(() {
      _uploadingVideo = true;
      _modalError = null;
      _videoStatus = 'Uploading 480p clip...';
    });

    final upload = await MachineVideoService.uploadToCloudflareR2(
      video: video,
      gymId: bloc.state.currentGym.id,
      machineCode: '${_codeCtrl.text.trim()}$suffix',
    );
    if (!mounted) return (videoUrl: '', localPath: '', ok: false);

    if (upload.isSuccess) {
      setState(() {
        _uploadingVideo = false;
        _videoStatus = null;
      });
      return (videoUrl: upload.videoUrl!, localPath: '', ok: true);
    }
    if (upload.pendingR2Setup) {
      setState(() {
        _uploadingVideo = false;
        _videoStatus = null;
      });
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: dp.gold,
          content: Text(
            '15s clip saved on this phone! Connect Cloudflare R2 later to stream to all members.',
            style: TextStyle(
              color: dp.onAccent,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
      return (
        videoUrl: '',
        localPath: upload.localVideoPath ?? '',
        ok: true,
      );
    }
    setState(() {
      _uploadingVideo = false;
      _videoStatus = null;
      _modalError = upload.error ?? 'Video upload failed. Please try again.';
    });
    return (videoUrl: '', localPath: '', ok: false);
  }

  Future<void> _confirmAddExercise() async {
    if (_processingVideo || _uploadingVideo) return;
    final cat = _categoryCtrl.text.trim();
    final variation = _variationCtrl.text.trim();
    if (cat.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _modalError = 'Select or enter an exercise category.');
      return;
    }
    final resolvedVariation = variation.isNotEmpty
        ? variation
        : (_nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : cat);

    final uploaded = await _uploadVideoIfNeeded(
      _formVideo,
      _exercises.isEmpty ? '' : '_var_${_exercises.length + 1}',
    );
    if (!uploaded.ok || !mounted) return;

    HapticFeedback.selectionClick();
    setState(() {
      _exercises.add(
        MachineExercise(
          name: resolvedVariation,
          muscle: cat,
          mistakeTip: '',
          videoUrl: uploaded.videoUrl,
          localVideoPath: uploaded.localPath,
        ),
      );
      _variationCtrl.clear();
      _formVideo = null;
      _videoStatus = null;
      _showAddForm = false;
      _addingToCategory = null;
      // Shrink all added categories so the trainer sees a clean compact list.
      _expandedCategories.clear();
      _modalError = null;
      _showedNoVideoWarning = false;
    });
  }

  Future<void> _submitGuide({required bool allowWithoutVideo}) async {
    if (_processingVideo || _uploadingVideo) return;
    final bloc = context.read<SmartGymBloc>();
    final code = _codeCtrl.text.trim();
    final name = _nameCtrl.text.trim();

    if (code.isEmpty || name.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() {
        _modalError = 'Enter both a QR code and machine name.';
      });
      return;
    }
    if (!_isEdit &&
        bloc.state.machineGuides.any(
          (g) => g.code.trim().toLowerCase() == code.toLowerCase(),
        )) {
      HapticFeedback.heavyImpact();
      setState(() {
        _modalError =
            'QR code "$code" already exists. Use a new code or edit it.';
      });
      return;
    }

    // If the Add Exercise form is open with input, include it automatically so
    // tapping Save Machine QR works in 1 step without losing typed fields.
    final pendingCat = _categoryCtrl.text.trim();
    final pendingVar = _variationCtrl.text.trim();
    final hasPendingDraft = _showAddForm &&
        (pendingVar.isNotEmpty ||
            _formVideo != null ||
            (_exercises.isEmpty && pendingCat.isNotEmpty));

    if (_exercises.isEmpty && !hasPendingDraft) {
      HapticFeedback.heavyImpact();
      setState(() {
        _modalError = 'Add at least one exercise category for this machine.';
      });
      return;
    }

    if (!_hasAnyVideo && !allowWithoutVideo) {
      HapticFeedback.heavyImpact();
      setState(() {
        _showedNoVideoWarning = true;
        _modalError =
            'No 15s demo video added. Record/pick a clip, or tap "Save Without Video".';
      });
      return;
    }

    final finalList = List<MachineExercise>.from(_exercises);
    if (hasPendingDraft) {
      final uploaded = await _uploadVideoIfNeeded(
        _formVideo,
        finalList.isEmpty ? '' : '_var_${finalList.length + 1}',
      );
      if (!uploaded.ok || !mounted) return;
      finalList.add(
        MachineExercise(
          name: pendingVar.isNotEmpty ? pendingVar : name,
          muscle: pendingCat.isNotEmpty ? pendingCat : 'Full Body',
          mistakeTip: '',
          videoUrl: uploaded.videoUrl,
          localVideoPath: uploaded.localPath,
        ),
      );
    }

    // Apply video deletion to the first exercise if user tapped Delete Video.
    if (_videoMarkedDeleted && finalList.isNotEmpty) {
      final first = finalList.first;
      finalList[0] = first.copyWith(videoUrl: '', localVideoPath: '');
    }

    final primary = finalList.first;
    final topVideoUrl = primary.videoUrl.isNotEmpty
        ? primary.videoUrl
        : (_hasExistingVideo ? _existingVideoUrl : '');
    final topLocalPath = primary.localVideoPath.isNotEmpty
        ? primary.localVideoPath
        : (_hasExistingVideo ? _existingLocalVideoPath : '');
    final hasAnySavedVideo = topVideoUrl.isNotEmpty ||
        topLocalPath.isNotEmpty ||
        finalList.any((e) => e.hasCustomVideo);
    final trainerName = !hasAnySavedVideo
        ? ''
        : (_existingTrainerName.isNotEmpty
            ? _existingTrainerName
            : bloc.state.loggedInTrainerName);

    final preservedTip = _isEdit ? widget.existing!.mistakeTip : '';

    // Store exercises list whenever there are multiple exercises OR the single
    // exercise has a custom variation name distinct from the machine name.
    final shouldStoreExercises = finalList.length > 1 ||
        finalList.first.name.trim().toLowerCase() != name.toLowerCase();

    if (_isEdit) {
      bloc.add(
        UpdateMachineGuideEvent(
          code: code,
          name: name,
          muscle: primary.muscle,
          mistakeTip: preservedTip,
          videoUrl: topVideoUrl,
          trainerName: trainerName,
          localVideoPath: topLocalPath,
          exercises: shouldStoreExercises ? finalList : const [],
        ),
      );
    } else {
      bloc.add(
        AddMachineGuideEvent(
          code: code,
          name: name,
          muscle: primary.muscle,
          mistakeTip: preservedTip,
          videoUrl: topVideoUrl,
          trainerName: trainerName,
          localVideoPath: topLocalPath,
          exercises: shouldStoreExercises ? finalList : const [],
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  InputDecoration _dec(AppPalette dp, String label, {String? hint}) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 12, color: dp.textSecondary),
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12, color: dp.textMuted),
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

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (ctx) {
          final dp = AppPalette.of(ctx);
          final grouped = <String, List<MapEntry<int, MachineExercise>>>{};
          for (var i = 0; i < _exercises.length; i++) {
            final ex = _exercises[i];
            final cat =
                ex.muscle.trim().isEmpty ? 'General' : ex.muscle.trim();
            grouped.putIfAbsent(cat, () => []).add(MapEntry(i, ex));
          }

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            backgroundColor: dp.card,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: dp.border),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.86,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: dp.cardSubtle,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: dp.gold.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Icon(
                            Icons.qr_code_2_rounded,
                            size: 18,
                            color: dp.gold,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _isEdit ? 'Edit Machine QR' : 'Add Machine QR',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: dp.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _uploadingVideo
                              ? null
                              : () => Navigator.pop(ctx),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: dp.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: dp.border),

                  // Scrollable Body
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. MACHINE
                          Text(
                            'MACHINE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              color: dp.gold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              SizedBox(
                                width: 96,
                                child: TextField(
                                  key: const ValueKey('machine_code_input'),
                                  controller: _codeCtrl,
                                  enabled: !_isEdit,
                                  onChanged: (_) {
                                    if (_modalError != null) {
                                      setState(() => _modalError = null);
                                    }
                                  },
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: _isEdit
                                        ? dp.textMuted
                                        : dp.textPrimary,
                                  ),
                                  decoration: _dec(dp, 'QR Code'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('machine_name_input'),
                                  controller: _nameCtrl,
                                  onChanged: (_) {
                                    if (_modalError != null) {
                                      setState(() => _modalError = null);
                                    }
                                  },
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: dp.textPrimary,
                                  ),
                                  decoration: _dec(
                                    dp,
                                    'Machine Name',
                                    hint: 'e.g. Cable Crossover',
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Existing video preview in Edit mode
                          if (_isEdit && _hasExistingVideo) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: dp.bg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: dp.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MachineInlineVideoPlayer(
                                    key: const ValueKey(
                                      'machine_edit_video_preview',
                                    ),
                                    videoUrl: _existingVideoUrl,
                                    localVideoPath: _existingLocalVideoPath,
                                    height: 140,
                                    autoPlay: false,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.play_circle_fill_rounded,
                                        size: 16,
                                        color: dp.cyan,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          _existingVideoUrl.isEmpty &&
                                                  _existingLocalVideoPath
                                                      .isNotEmpty
                                              ? 'Saved on phone • Tap to play'
                                              : (_existingTrainerName.isNotEmpty
                                                  ? 'Video • $_existingTrainerName'
                                                  : 'Demo video attached'),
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
                                          context.read<SmartGymBloc>().add(
                                                DeleteMachineVideoEvent(
                                                  code: widget.existing!.code,
                                                ),
                                              );
                                          setState(() {
                                            _videoMarkedDeleted = true;
                                            _existingVideoUrl = '';
                                            _existingLocalVideoPath = '';
                                            _existingTrainerName = '';
                                            _showedNoVideoWarning = false;
                                            _modalError = null;
                                          });
                                          ScaffoldMessenger.of(ctx)
                                              .showSnackBar(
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
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),

                          // 2. EXERCISES (Expandable/Collapsible Cards + Add Form)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _exercises.isEmpty
                                      ? 'ADD EXERCISE'
                                      : 'EXERCISES (${_exercises.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.2,
                                    color: dp.gold,
                                  ),
                                ),
                              ),
                              if (_exercises.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Tap to expand',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: dp.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Added Categories — Shrink & Expand Accordion Cards
                          if (grouped.isNotEmpty) ...[
                            Container(
                              key: const ValueKey(
                                'machine_extra_exercises_section',
                              ),
                              child: Column(
                                children: grouped.entries.map((group) {
                                  final cat = group.key;
                                  final items = group.value;
                                  final isExpanded =
                                      _expandedCategories.contains(cat);
                                  final hasCatVideo = items
                                      .any((e) => e.value.hasCustomVideo);
                                  final varCountLabel = items.length == 1
                                      ? '1 variation'
                                      : '${items.length} variations';

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    decoration: BoxDecoration(
                                      color: dp.bg,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isExpanded
                                            ? dp.gold.withValues(alpha: 0.45)
                                            : dp.border,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        InkWell(
                                          key: ValueKey(
                                            'machine_cat_toggle_$cat',
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              if (isExpanded) {
                                                _expandedCategories.remove(cat);
                                              } else {
                                                _expandedCategories.add(cat);
                                              }
                                            });
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 11,
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    color: dp.gold,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    cat,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: dp.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  varCountLabel,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: dp.textSecondary,
                                                  ),
                                                ),
                                                if (hasCatVideo) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: dp.accent
                                                          .withValues(
                                                        alpha: 0.14,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        5,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      'VIDEO',
                                                      style: TextStyle(
                                                        fontSize: 8.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: dp.accent,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(width: 4),
                                                Icon(
                                                  isExpanded
                                                      ? Icons
                                                          .keyboard_arrow_up_rounded
                                                      : Icons
                                                          .keyboard_arrow_down_rounded,
                                                  size: 20,
                                                  color: dp.textMuted,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        AnimatedCrossFade(
                                          duration:
                                              const Duration(milliseconds: 180),
                                          crossFadeState: isExpanded
                                              ? CrossFadeState.showSecond
                                              : CrossFadeState.showFirst,
                                          firstChild: const SizedBox.shrink(),
                                          secondChild: Column(
                                            children: [
                                              Divider(
                                                height: 1,
                                                color: dp.border,
                                              ),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                  12,
                                                  10,
                                                  12,
                                                  10,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    ...items.map((entry) {
                                                      final idx = entry.key;
                                                      final ex = entry.value;
                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                          bottom: 8,
                                                        ),
                                                        child: Row(
                                                          children: [
                                                            Icon(
                                                              Icons
                                                                  .fitness_center_rounded,
                                                              size: 13,
                                                              color: dp.cyan,
                                                            ),
                                                            const SizedBox(
                                                              width: 8,
                                                            ),
                                                            Expanded(
                                                              child: Text(
                                                                ex.name,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    TextStyle(
                                                                  fontSize:
                                                                      12.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color: dp
                                                                      .textPrimary,
                                                                ),
                                                              ),
                                                            ),
                                                            if (ex
                                                                .hasCustomVideo) ...[
                                                              const SizedBox(
                                                                width: 6,
                                                              ),
                                                              Container(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  horizontal: 5,
                                                                  vertical: 1.5,
                                                                ),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: dp
                                                                      .accent
                                                                      .withValues(
                                                                    alpha: 0.12,
                                                                  ),
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                    5,
                                                                  ),
                                                                ),
                                                                child: Text(
                                                                  'VIDEO',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize: 8,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w900,
                                                                    color: dp
                                                                        .accent,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                            const SizedBox(
                                                              width: 6,
                                                            ),
                                                            InkWell(
                                                              key: ValueKey(
                                                                'machine_remove_extra_ex_$idx',
                                                              ),
                                                              onTap: () =>
                                                                  setState(() {
                                                                _exercises
                                                                    .removeAt(
                                                                  idx,
                                                                );
                                                                if (_exercises
                                                                    .isEmpty) {
                                                                  _showAddForm =
                                                                      true;
                                                                }
                                                              }),
                                                              child: Icon(
                                                                Icons
                                                                    .close_rounded,
                                                                size: 16,
                                                                color:
                                                                    dp.danger,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      );
                                                    }),
                                                    Align(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      child: TextButton.icon(
                                                        key: ValueKey(
                                                          'machine_add_variation_$cat',
                                                        ),
                                                        style: TextButton
                                                            .styleFrom(
                                                          foregroundColor:
                                                              dp.gold,
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                          minimumSize:
                                                              Size.zero,
                                                          tapTargetSize:
                                                              MaterialTapTargetSize
                                                                  .shrinkWrap,
                                                        ),
                                                        onPressed: () {
                                                          HapticFeedback
                                                              .selectionClick();
                                                          setState(() {
                                                            _addingToCategory =
                                                                cat;
                                                            _categoryCtrl.text =
                                                                cat;
                                                            _variationCtrl
                                                                .clear();
                                                            _formVideo = null;
                                                            _videoStatus = null;
                                                            _showAddForm = true;
                                                            _modalError = null;
                                                          });
                                                        },
                                                        icon: const Icon(
                                                          Icons.add_rounded,
                                                          size: 15,
                                                        ),
                                                        label: Text(
                                                          'Add Variation in $cat',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],

                          // "+ Add New Category" button (shown once ≥1 exercise is added)
                          if (_exercises.isNotEmpty && !_showAddForm)
                            OutlinedButton.icon(
                              key: const ValueKey('machine_add_exercise_btn'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: dp.gold,
                                side: BorderSide(
                                  color: dp.gold.withValues(alpha: 0.45),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _addingToCategory = null;
                                  _categoryCtrl.text = 'Triceps';
                                  _variationCtrl.clear();
                                  _formVideo = null;
                                  _videoStatus = null;
                                  _expandedCategories.clear();
                                  _showAddForm = true;
                                  _modalError = null;
                                });
                              },
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                size: 17,
                              ),
                              label: const Text(
                                'Add New Category',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),

                          // Inline Add Exercise / Category / Variation Form
                          if (_showAddForm) ...[
                            if (_exercises.isNotEmpty)
                              const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: dp.bg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: dp.gold.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_exercises.isNotEmpty) ...[
                                    Text(
                                      _addingToCategory != null
                                          ? 'NEW VARIATION IN ${_addingToCategory!.toUpperCase()}'
                                          : 'NEW EXERCISE CATEGORY',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.0,
                                        color: dp.cyan,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: _muscleChoices.map((m) {
                                        final sel = _categoryCtrl.text
                                                .trim()
                                                .toLowerCase() ==
                                            m.toLowerCase();
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: GestureDetector(
                                            key: ValueKey(
                                              'machine_extra_muscle_$m',
                                            ),
                                            onTap: () => setState(() {
                                              _categoryCtrl.text = m;
                                              _modalError = null;
                                            }),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: sel
                                                    ? dp.goldButton
                                                    : dp.card,
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                                border: Border.all(
                                                  color: sel
                                                      ? dp.goldButton
                                                      : dp.border,
                                                ),
                                              ),
                                              child: Text(
                                                m,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: sel
                                                      ? dp.onAccent
                                                      : dp.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    key: ValueKey(
                                      _exercises.isEmpty
                                          ? 'machine_muscle_input'
                                          : 'machine_extra_category_input',
                                    ),
                                    controller: _categoryCtrl,
                                    onChanged: (_) => setState(() {
                                      if (_modalError != null) {
                                        _modalError = null;
                                      }
                                    }),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: dp.textPrimary,
                                    ),
                                    decoration: _dec(
                                      dp,
                                      'Exercise Category',
                                      hint: 'e.g. Triceps, Biceps, Chest',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    key: ValueKey(
                                      _exercises.isEmpty
                                          ? 'machine_variation_input'
                                          : 'machine_extra_ex_name_input',
                                    ),
                                    controller: _variationCtrl,
                                    onChanged: (_) {
                                      if (_modalError != null) {
                                        setState(() => _modalError = null);
                                      }
                                    },
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: dp.textPrimary,
                                    ),
                                    decoration: _dec(
                                      dp,
                                      'Variation Name',
                                      hint: 'e.g. Rope Pushdown / Cable Fly',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          key: ValueKey(
                                            _exercises.isEmpty
                                                ? 'machine_record_video_btn'
                                                : 'machine_extra_record_video_btn',
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: dp.gold,
                                            side: BorderSide(
                                              color: dp.gold.withValues(
                                                alpha: 0.45,
                                              ),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 9,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          onPressed: _processingVideo ||
                                                  _uploadingVideo
                                              ? null
                                              : () => _captureFormVideo(
                                                    ImageSource.camera,
                                                  ),
                                          icon: const Icon(
                                            Icons.videocam_rounded,
                                            size: 16,
                                          ),
                                          label: Text(
                                            _formVideo != null
                                                ? 'Replace'
                                                : 'Record 15s',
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
                                          key: ValueKey(
                                            _exercises.isEmpty
                                                ? 'machine_pick_video_btn'
                                                : 'machine_extra_gallery_video_btn',
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: dp.cyan,
                                            side: BorderSide(
                                              color: dp.cyan.withValues(
                                                alpha: 0.45,
                                              ),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 9,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          onPressed: _processingVideo ||
                                                  _uploadingVideo
                                              ? null
                                              : () => _captureFormVideo(
                                                    ImageSource.gallery,
                                                  ),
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
                                  if (_processingVideo || _uploadingVideo) ...[
                                    const SizedBox(height: 10),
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
                                            _videoStatus ?? 'Processing...',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: dp.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ] else if (_formVideo != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: dp.accent.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: dp.accent.withValues(
                                            alpha: 0.35,
                                          ),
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
                                              '${_formVideo!.durationSeconds}s • ${_formVideo!.readableSize} • Ready',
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
                                            onTap: () => setState(() {
                                              _formVideo = null;
                                              _videoStatus = null;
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
                                  ],
                                  const SizedBox(height: 12),
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (_exercises.isNotEmpty)
                                        TextButton(
                                          onPressed: _processingVideo ||
                                                  _uploadingVideo
                                              ? null
                                              : () => setState(() {
                                                    _showAddForm = false;
                                                    _addingToCategory = null;
                                                    _variationCtrl.clear();
                                                    _formVideo = null;
                                                    _videoStatus = null;
                                                  }),
                                          child: Text(
                                            'Cancel',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: dp.textSecondary,
                                            ),
                                          ),
                                        ),
                                      FilledButton.icon(
                                        key: ValueKey(
                                          _exercises.isEmpty
                                              ? 'machine_confirm_first_exercise_btn'
                                              : 'machine_extra_ex_confirm_btn',
                                        ),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: dp.cyan,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 9,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: _processingVideo ||
                                                _uploadingVideo
                                            ? null
                                            : _confirmAddExercise,
                                        icon: const Icon(
                                          Icons.check_rounded,
                                          size: 15,
                                        ),
                                        label: Text(
                                          _addingToCategory != null
                                              ? 'Add Variation'
                                              : 'Add Exercise',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // Sticky Footer (with Always-Visible Error Banner!)
                  Divider(height: 1, color: dp.border),
                  if (_modalError != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: dp.danger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: dp.danger.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Text(
                        _modalError!,
                        key: const ValueKey('machine_modal_error'),
                        style: TextStyle(
                          color: dp.danger,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_isEdit && widget.onRequestDelete != null)
                          TextButton.icon(
                            key: const ValueKey('machine_modal_delete_btn'),
                            style: TextButton.styleFrom(
                              foregroundColor: dp.danger,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: _uploadingVideo
                                ? null
                                : widget.onRequestDelete,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                            ),
                            label: const Text(
                              'Delete',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        TextButton(
                          onPressed: _uploadingVideo
                              ? null
                              : () => Navigator.pop(ctx),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: dp.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_showedNoVideoWarning && !_hasAnyVideo)
                          TextButton(
                            key: const ValueKey(
                              'machine_save_without_video_btn',
                            ),
                            onPressed: _processingVideo || _uploadingVideo
                                ? null
                                : () => _submitGuide(allowWithoutVideo: true),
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _processingVideo || _uploadingVideo
                              ? null
                              : () => _submitGuide(
                                    allowWithoutVideo: _videoMarkedDeleted,
                                  ),
                          child: Text(
                            _uploadingVideo
                                ? 'Uploading...'
                                : (_isEdit
                                    ? 'Save Changes'
                                    : 'Save Machine QR'),
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
