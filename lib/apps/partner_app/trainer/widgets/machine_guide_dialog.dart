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
  int? _previewingExIdx;
  int? _pendingDeleteExIdx;
  int? _pendingDeleteVideoIdx;

  late bool _showAddForm;
  String? _addingToCategory;
  late bool _isPersisted;
  late String _savedName;

  String _existingVideoUrl = '';
  String _existingLocalVideoPath = '';
  String _existingTrainerName = '';
  bool _videoMarkedDeleted = false;

  CompressedMachineVideo? _formVideo;
  bool _processingVideo = false;
  bool _uploadingVideo = false;
  String? _videoStatus;

  String? _modalError;

  bool get _isEdit => _isPersisted;
  bool get _isNameDirty =>
      _isPersisted && _nameCtrl.text.trim() != _savedName;

  bool get _hasExistingVideo =>
      (_existingVideoUrl.isNotEmpty || _existingLocalVideoPath.isNotEmpty) &&
      !_videoMarkedDeleted;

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
    _isPersisted = existing != null;
    _savedName = existing?.name.trim() ?? '';

    // New machine opens directly with the Exercise form (1-step Save Machine QR);
    // Saved/Edit machine starts with all saved categories neatly shrunk.
    _showAddForm = !_isPersisted || _exercises.isEmpty;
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
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    setState(() {
      _processingVideo = true;
      _modalError = null;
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

  void _persistToBloc(List<MachineExercise> finalList) {
    final bloc = context.read<SmartGymBloc>();
    final code = _codeCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    if (code.isEmpty || name.isEmpty || finalList.isEmpty) return;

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

    final preservedTip =
        widget.existing != null ? widget.existing!.mistakeTip : '';

    final shouldStoreExercises = finalList.length > 1 ||
        finalList.first.name.trim().toLowerCase() != name.toLowerCase();

    if (_isPersisted) {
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

    _isPersisted = true;
    _savedName = name;
    _existingVideoUrl = topVideoUrl;
    _existingLocalVideoPath = topLocalPath;
    _existingTrainerName = trainerName;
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
    if (variation.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(
        () => _modalError = 'Enter a variation name (e.g. Rope Pushdown).',
      );
      return;
    }
    if (_formVideo == null) {
      HapticFeedback.heavyImpact();
      setState(
        () => _modalError =
            'Record or pick a 15s demo video for this exercise.',
      );
      return;
    }

    final uploaded = await _uploadVideoIfNeeded(
      _formVideo,
      _exercises.isEmpty ? '' : '_var_${_exercises.length + 1}',
    );
    if (!uploaded.ok || !mounted) return;

    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    setState(() {
      _exercises.add(
        MachineExercise(
          name: variation,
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
      // Immediately persist so pressing Back/Close never loses this exercise.
      if (_isPersisted) {
        _persistToBloc(List<MachineExercise>.from(_exercises));
      }
    });
  }

  Future<void> _submitGuide() async {
    if (_processingVideo || _uploadingVideo) return;
    FocusManager.instance.primaryFocus?.unfocus();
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
    if (!_isPersisted &&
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

    // Already persisted & no pending edits -> Done simply closes the dialog.
    if (_isPersisted && !_isNameDirty && !_showAddForm) {
      if (mounted) Navigator.pop(context);
      return;
    }

    // If the Exercise form is open, require category, variation name, AND 15s video.
    final pendingCat = _categoryCtrl.text.trim();
    final pendingVar = _variationCtrl.text.trim();
    if (_showAddForm) {
      if (pendingCat.isEmpty) {
        HapticFeedback.heavyImpact();
        setState(() {
          _modalError = 'Select or enter an exercise category.';
        });
        return;
      }
      if (pendingVar.isEmpty) {
        HapticFeedback.heavyImpact();
        setState(() {
          _modalError = 'Enter a variation name (e.g. Rope Pushdown).';
        });
        return;
      }
      if (_formVideo == null) {
        HapticFeedback.heavyImpact();
        setState(() {
          _modalError =
              'Record or pick a 15s demo video for this exercise.';
        });
        return;
      }
    }
    final hasPendingDraft = _showAddForm && pendingVar.isNotEmpty;

    if (_exercises.isEmpty && !hasPendingDraft) {
      HapticFeedback.heavyImpact();
      setState(() {
        _modalError = 'Add at least one exercise category for this machine.';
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
          name: pendingVar,
          muscle: pendingCat,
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

    final wasAlreadyPersisted = _isPersisted;
    HapticFeedback.mediumImpact();
    setState(() {
      _exercises
        ..clear()
        ..addAll(finalList);
      _variationCtrl.clear();
      _formVideo = null;
      _videoStatus = null;
      _showAddForm = false;
      _addingToCategory = null;
      _expandedCategories.clear();
      _modalError = null;
      _persistToBloc(finalList);
    });

    // When editing an existing machine's name, close cleanly after saving.
    // When creating a brand-new machine, stay open in Saved mode so the trainer
    // can immediately add more categories/variations OR tap Done (already saved).
    if (wasAlreadyPersisted && mounted) {
      Navigator.pop(context);
    }
  }

  InputDecoration _dec(
    AppPalette dp,
    String label, {
    String? hint,
    Color? fillColor,
  }) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 12, color: dp.textSecondary),
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12, color: dp.textMuted),
        filled: true,
        fillColor: fillColor ?? dp.bg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: dp.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: dp.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: dp.gold, width: 1.4),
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
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.existing != null
                                      ? 'Edit Machine QR'
                                      : 'Add Machine QR',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    color: dp.textPrimary,
                                  ),
                                ),
                              ),
                              if (_isPersisted && widget.existing == null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  key: const ValueKey('machine_saved_badge'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: dp.accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 12,
                                        color: dp.accent,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Saved',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: dp.accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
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
                          // 1. Machine Details
                          Text(
                            'Machine',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: dp.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              SizedBox(
                                width: 96,
                                child: TextField(
                                  key: const ValueKey('machine_code_input'),
                                  controller: _codeCtrl,
                                  enabled: !_isEdit,
                                  onChanged: (_) {
                                    if (_modalError != null || _isPersisted) {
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
                                    if (_modalError != null || _isPersisted) {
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

                          const SizedBox(height: 16),

                          // 2. Exercises (Expandable/Collapsible Cards + Add Form)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _exercises.isEmpty
                                      ? 'Exercises'
                                      : 'Exercises · ${_exercises.length}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                    color: dp.textSecondary,
                                  ),
                                ),
                              ),
                              if (_exercises.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Tap to view',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: dp.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),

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
                                            FocusManager.instance.primaryFocus
                                                ?.unfocus();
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
                                                      final exVideoUrl = ex
                                                              .videoUrl
                                                              .trim()
                                                              .isNotEmpty
                                                          ? ex.videoUrl.trim()
                                                          : (idx == 0 &&
                                                                  _hasExistingVideo
                                                              ? _existingVideoUrl
                                                              : '');
                                                      final exLocalPath = ex
                                                              .localVideoPath
                                                              .trim()
                                                              .isNotEmpty
                                                          ? ex.localVideoPath
                                                              .trim()
                                                          : (idx == 0 &&
                                                                  _hasExistingVideo
                                                              ? _existingLocalVideoPath
                                                              : '');
                                                      final exHasVideo =
                                                          exVideoUrl
                                                                  .isNotEmpty ||
                                                              exLocalPath
                                                                  .isNotEmpty;
                                                      final isPreviewing =
                                                          _previewingExIdx ==
                                                              idx;
                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(
                                                          bottom: 8,
                                                        ),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .stretch,
                                                          children: [
                                                            InkWell(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                10,
                                                              ),
                                                              onTap: exHasVideo
                                                                  ? () {
                                                                      HapticFeedback
                                                                          .selectionClick();
                                                                      setState(
                                                                          () {
                                                                        _previewingExIdx = isPreviewing
                                                                            ? null
                                                                            : idx;
                                                                      });
                                                                    }
                                                                  : null,
                                                              child: Padding(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  vertical: 4,
                                                                ),
                                                                child: Row(
                                                                  children: [
                                                                    Icon(
                                                                      exHasVideo
                                                                          ? (isPreviewing
                                                                              ? Icons.pause_circle_filled_rounded
                                                                              : Icons.play_circle_filled_rounded)
                                                                          : Icons.fitness_center_rounded,
                                                                      size: 17,
                                                                      color: exHasVideo
                                                                          ? dp.gold
                                                                          : dp.textMuted,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 8,
                                                                    ),
                                                                    Expanded(
                                                                      child:
                                                                          Text(
                                                                        ex.name,
                                                                        maxLines:
                                                                            1,
                                                                        overflow:
                                                                            TextOverflow.ellipsis,
                                                                        style:
                                                                            TextStyle(
                                                                          fontSize:
                                                                              13,
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                          color:
                                                                              dp.textPrimary,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    if (exHasVideo) ...[
                                                                      const SizedBox(
                                                                        width:
                                                                            6,
                                                                      ),
                                                                      Container(
                                                                        key: ValueKey(
                                                                          'machine_play_var_video_$idx',
                                                                        ),
                                                                        padding:
                                                                            const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              8,
                                                                          vertical:
                                                                              3.5,
                                                                        ),
                                                                        decoration:
                                                                            BoxDecoration(
                                                                          color: isPreviewing
                                                                              ? dp.textPrimary
                                                                              : dp.accent.withValues(
                                                                                  alpha: 0.12,
                                                                                ),
                                                                          borderRadius:
                                                                              BorderRadius.circular(
                                                                            99,
                                                                          ),
                                                                        ),
                                                                        child:
                                                                            Row(
                                                                          mainAxisSize:
                                                                              MainAxisSize.min,
                                                                          children: [
                                                                            Icon(
                                                                              isPreviewing
                                                                                  ? Icons.close_rounded
                                                                                  : Icons.play_arrow_rounded,
                                                                              size: 12,
                                                                              color: isPreviewing
                                                                                  ? dp.card
                                                                                  : dp.accent,
                                                                            ),
                                                                            const SizedBox(
                                                                              width: 3,
                                                                            ),
                                                                            Text(
                                                                              isPreviewing
                                                                                  ? 'Close'
                                                                                  : 'Watch',
                                                                              style: TextStyle(
                                                                                fontSize: 9.5,
                                                                                fontWeight: FontWeight.w800,
                                                                                color: isPreviewing
                                                                                    ? dp.card
                                                                                    : dp.accent,
                                                                              ),
                                                                            ),
                                                                          ],
                                                                        ),
                                                                      ),
                                                                    ],
                                                                    if (!isPreviewing) ...[
                                                                      const SizedBox(
                                                                        width:
                                                                            8,
                                                                      ),
                                                                      AnimatedSwitcher(
                                                                        duration:
                                                                            const Duration(
                                                                          milliseconds:
                                                                              180,
                                                                        ),
                                                                        transitionBuilder:
                                                                            (child,
                                                                                anim) =>
                                                                                FadeTransition(
                                                                          opacity:
                                                                              anim,
                                                                          child:
                                                                              SizeTransition(
                                                                            sizeFactor:
                                                                                anim,
                                                                            axis:
                                                                                Axis.horizontal,
                                                                            child:
                                                                                child,
                                                                          ),
                                                                        ),
                                                                        child: _pendingDeleteExIdx ==
                                                                                idx
                                                                            ? Row(
                                                                                key: ValueKey('machine_confirm_del_row_$idx'),
                                                                                mainAxisSize: MainAxisSize.min,
                                                                                children: [
                                                                                  GestureDetector(
                                                                                    key: ValueKey('machine_confirm_del_ex_$idx'),
                                                                                    onTap: () {
                                                                                      HapticFeedback.mediumImpact();
                                                                                      final removed = _exercises[idx];
                                                                                      final removedIdx = idx;
                                                                                      setState(() {
                                                                                        _pendingDeleteExIdx = null;
                                                                                        _exercises.removeAt(removedIdx);
                                                                                        if (_exercises.isEmpty) {
                                                                                          _showAddForm = true;
                                                                                        } else if (_isPersisted) {
                                                                                          _persistToBloc(
                                                                                            List<MachineExercise>.from(_exercises),
                                                                                          );
                                                                                        }
                                                                                      });
                                                                                      ScaffoldMessenger.of(ctx)
                                                                                        ..hideCurrentSnackBar()
                                                                                        ..showSnackBar(
                                                                                          SnackBar(
                                                                                            backgroundColor: dp.textPrimary,
                                                                                            content: Text(
                                                                                              'Removed "${removed.name}"',
                                                                                              style: TextStyle(
                                                                                                color: dp.card,
                                                                                                fontWeight: FontWeight.w700,
                                                                                              ),
                                                                                            ),
                                                                                            action: SnackBarAction(
                                                                                              label: 'Undo',
                                                                                              textColor: dp.gold,
                                                                                              onPressed: () {
                                                                                                if (!mounted) return;
                                                                                                setState(() {
                                                                                                  final insertAt = removedIdx.clamp(0, _exercises.length);
                                                                                                  _exercises.insert(insertAt, removed);
                                                                                                  _showAddForm = false;
                                                                                                  if (_isPersisted) {
                                                                                                    _persistToBloc(
                                                                                                      List<MachineExercise>.from(_exercises),
                                                                                                    );
                                                                                                  }
                                                                                                });
                                                                                              },
                                                                                            ),
                                                                                          ),
                                                                                        );
                                                                                    },
                                                                                    child: Container(
                                                                                      padding: const EdgeInsets.symmetric(
                                                                                        horizontal: 8,
                                                                                        vertical: 3.5,
                                                                                      ),
                                                                                      decoration: BoxDecoration(
                                                                                        color: dp.danger,
                                                                                        borderRadius: BorderRadius.circular(99),
                                                                                      ),
                                                                                      child: const Text(
                                                                                        'Delete?',
                                                                                        style: TextStyle(
                                                                                          fontSize: 9.5,
                                                                                          fontWeight: FontWeight.w800,
                                                                                          color: Colors.white,
                                                                                        ),
                                                                                      ),
                                                                                    ),
                                                                                  ),
                                                                                  const SizedBox(width: 4),
                                                                                  InkWell(
                                                                                    borderRadius: BorderRadius.circular(99),
                                                                                    onTap: () => setState(() => _pendingDeleteExIdx = null),
                                                                                    child: Padding(
                                                                                      padding: const EdgeInsets.all(2),
                                                                                      child: Icon(
                                                                                        Icons.close_rounded,
                                                                                        size: 14,
                                                                                        color: dp.textMuted,
                                                                                      ),
                                                                                    ),
                                                                                  ),
                                                                                ],
                                                                              )
                                                                            : InkWell(
                                                                                key: ValueKey('machine_remove_extra_ex_$idx'),
                                                                                borderRadius: BorderRadius.circular(8),
                                                                                onTap: () {
                                                                                  HapticFeedback.selectionClick();
                                                                                  setState(() {
                                                                                    _pendingDeleteExIdx = idx;
                                                                                  });
                                                                                },
                                                                                child: Padding(
                                                                                  padding: const EdgeInsets.all(2),
                                                                                  child: Icon(
                                                                                    Icons.delete_outline_rounded,
                                                                                    size: 16,
                                                                                    color: dp.textMuted,
                                                                                  ),
                                                                                ),
                                                                              ),
                                                                      ),
                                                                    ],
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                            if (isPreviewing &&
                                                                exHasVideo) ...[
                                                              const SizedBox(
                                                                height: 8,
                                                              ),
                                                              MachineInlineVideoPlayer(
                                                                key: ValueKey(
                                                                  idx == 0
                                                                      ? 'machine_edit_video_preview'
                                                                      : 'machine_var_video_preview_$idx',
                                                                ),
                                                                videoUrl:
                                                                    exVideoUrl,
                                                                localVideoPath:
                                                                    exLocalPath,
                                                                height: 140,
                                                                autoPlay: true,
                                                              ),
                                                              const SizedBox(
                                                                height: 4,
                                                              ),
                                                              Align(
                                                                alignment:
                                                                    Alignment
                                                                        .centerRight,
                                                                child:
                                                                    TextButton
                                                                        .icon(
                                                                  key: ValueKey(
                                                                    idx == 0
                                                                        ? 'machine_delete_video_btn'
                                                                        : 'machine_delete_var_video_$idx',
                                                                  ),
                                                                  style: TextButton
                                                                      .styleFrom(
                                                                    foregroundColor:
                                                                        dp.danger,
                                                                    padding: const EdgeInsets
                                                                        .symmetric(
                                                                      horizontal:
                                                                          6,
                                                                      vertical:
                                                                          2,
                                                                    ),
                                                                    minimumSize:
                                                                        Size.zero,
                                                                    tapTargetSize:
                                                                        MaterialTapTargetSize
                                                                            .shrinkWrap,
                                                                  ),
                                                                  onPressed:
                                                                      () {
                                                                    if (_pendingDeleteVideoIdx !=
                                                                        idx) {
                                                                      HapticFeedback
                                                                          .selectionClick();
                                                                      setState(
                                                                          () {
                                                                        _pendingDeleteVideoIdx =
                                                                            idx;
                                                                      });
                                                                      return;
                                                                    }
                                                                    HapticFeedback
                                                                        .mediumImpact();
                                                                    if (idx ==
                                                                            0 &&
                                                                        widget.existing !=
                                                                            null) {
                                                                      context
                                                                          .read<
                                                                              SmartGymBloc>()
                                                                          .add(
                                                                            DeleteMachineVideoEvent(
                                                                              code: widget.existing!.code,
                                                                            ),
                                                                          );
                                                                    }
                                                                    setState(
                                                                        () {
                                                                      _pendingDeleteVideoIdx =
                                                                          null;
                                                                      _exercises[
                                                                          idx] = ex
                                                                          .copyWith(
                                                                        videoUrl:
                                                                            '',
                                                                        localVideoPath:
                                                                            '',
                                                                      );
                                                                      if (idx ==
                                                                          0) {
                                                                        _videoMarkedDeleted =
                                                                            true;
                                                                        _existingVideoUrl =
                                                                            '';
                                                                        _existingLocalVideoPath =
                                                                            '';
                                                                        _existingTrainerName =
                                                                            '';
                                                                      }
                                                                      _previewingExIdx =
                                                                          null;
                                                                      _modalError =
                                                                          null;
                                                                      if (_isPersisted &&
                                                                          idx >
                                                                              0) {
                                                                        _persistToBloc(
                                                                          List<MachineExercise>.from(
                                                                            _exercises,
                                                                          ),
                                                                        );
                                                                      }
                                                                    });
                                                                    ScaffoldMessenger.of(
                                                                      ctx,
                                                                    ).showSnackBar(
                                                                      SnackBar(
                                                                        backgroundColor:
                                                                            dp.danger,
                                                                        content:
                                                                            const Text(
                                                                          'Demo video deleted.',
                                                                          style:
                                                                              TextStyle(
                                                                            color:
                                                                                Colors.white,
                                                                            fontWeight:
                                                                                FontWeight.w800,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    );
                                                                  },
                                                                  icon:
                                                                      const Icon(
                                                                    Icons
                                                                        .delete_outline_rounded,
                                                                    size: 13.5,
                                                                  ),
                                                                  label: Text(
                                                                    _pendingDeleteVideoIdx ==
                                                                            idx
                                                                        ? 'Tap again to delete'
                                                                        : 'Delete video',
                                                                    style:
                                                                        const TextStyle(
                                                                      fontSize:
                                                                          11,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w800,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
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
                                FocusManager.instance.primaryFocus?.unfocus();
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
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: dp.bg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: dp.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_exercises.isNotEmpty) ...[
                                    Text(
                                      _addingToCategory != null
                                          ? 'New variation in $_addingToCategory'
                                          : 'New exercise category',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: dp.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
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
                                      fillColor: dp.card,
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
                                      fillColor: dp.card,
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
                                            backgroundColor: dp.card,
                                            foregroundColor: dp.textPrimary,
                                            side: BorderSide(color: dp.border),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 10,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                            ),
                                          ),
                                          onPressed: _processingVideo ||
                                                  _uploadingVideo
                                              ? null
                                              : () => _captureFormVideo(
                                                    ImageSource.camera,
                                                  ),
                                          icon: Icon(
                                            Icons.videocam_rounded,
                                            size: 16,
                                            color: dp.gold,
                                          ),
                                          label: Text(
                                            _formVideo != null
                                                ? 'Replace'
                                                : 'Record 15s',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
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
                                            backgroundColor: dp.card,
                                            foregroundColor: dp.textPrimary,
                                            side: BorderSide(color: dp.border),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 10,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                            ),
                                          ),
                                          onPressed: _processingVideo ||
                                                  _uploadingVideo
                                              ? null
                                              : () => _captureFormVideo(
                                                    ImageSource.gallery,
                                                  ),
                                          icon: Icon(
                                            Icons.video_library_rounded,
                                            size: 16,
                                            color: dp.textSecondary,
                                          ),
                                          label: const Text(
                                            'Gallery',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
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
                                  if (_isPersisted) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        if (_exercises.isNotEmpty) ...[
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
                                                fontWeight: FontWeight.w700,
                                                color: dp.textSecondary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        Expanded(
                                          child: FilledButton.icon(
                                            key: const ValueKey(
                                              'machine_extra_ex_confirm_btn',
                                            ),
                                            style: FilledButton.styleFrom(
                                              backgroundColor: dp.goldButton,
                                              foregroundColor: dp.onAccent,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 14,
                                                vertical: 11,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                              ),
                                            ),
                                            onPressed: _processingVideo ||
                                                    _uploadingVideo
                                                ? null
                                                : _confirmAddExercise,
                                            icon: const Icon(
                                              Icons.check_rounded,
                                              size: 16,
                                            ),
                                            label: Text(
                                              _addingToCategory != null
                                                  ? 'Save Variation'
                                                  : 'Save Exercise',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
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
                  if (!(_isPersisted && _showAddForm))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (widget.existing != null &&
                              widget.onRequestDelete != null)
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
                          if (!_isPersisted || _isNameDirty)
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
                                : _submitGuide,
                            child: Text(
                              _uploadingVideo
                                  ? 'Uploading...'
                                  : (!_isPersisted
                                      ? 'Save Machine QR'
                                      : (_isNameDirty
                                          ? 'Save Changes'
                                          : 'Done')),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w900),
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
