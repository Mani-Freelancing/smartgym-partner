import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../domain/models/gym_announcement.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../analytics/custom_range_bottom_sheet.dart';

/// Clean, Equinox-minimal Owner Offers & Updates screen.
/// Owners can post up to [GymAnnouncement.maxActivePosts] active offers,
/// poster images, holiday notices, or event announcements that appear
/// automatically as a sleek banner carousel in the Customer App.
class OwnerAnnouncementsScreen extends StatefulWidget {
  const OwnerAnnouncementsScreen({super.key});

  static Future<void> open(BuildContext context) {
    final bloc = context.read<SmartGymBloc>();
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: const OwnerAnnouncementsScreen(),
        ),
      ),
    );
  }

  @override
  State<OwnerAnnouncementsScreen> createState() =>
      _OwnerAnnouncementsScreenState();
}

class _OwnerAnnouncementsScreenState extends State<OwnerAnnouncementsScreen> {
  String? _pendingDeleteId;

  Future<void> _openEditor(
    BuildContext context, {
    GymAnnouncement? existing,
  }) async {
    final bloc = context.read<SmartGymBloc>();
    final activeCount =
        bloc.state.announcements.where((a) => !a.isExpired).length;
    if (existing == null && activeCount >= GymAnnouncement.maxActivePosts) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppPalette.of(context).textPrimary,
          content: const Text(
            'Maximum 5 active posts reached. Delete or edit an existing post first.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: _AnnouncementEditorDialog(existing: existing),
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
              final posts = state.announcements;
              final activeCount = posts.where((a) => !a.isExpired).length;

              return Scaffold(
                backgroundColor: p.bg,
                appBar: AppBar(
                  backgroundColor: p.bg,
                  foregroundColor: p.textPrimary,
                  surfaceTintColor: Colors.transparent,
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Offers & Updates',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: p.textPrimary,
                        ),
                      ),
                      Text(
                        '$activeCount / ${GymAnnouncement.maxActivePosts} active in Customer App',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Center(
                        child: Material(
                          color: p.goldButton,
                          borderRadius: BorderRadius.circular(99),
                          child: InkWell(
                            key: const ValueKey('announcements_add_btn'),
                            borderRadius: BorderRadius.circular(99),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _openEditor(context);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_rounded,
                                    size: 15,
                                    color: p.onAccent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'Post',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: p.onAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                body: RefreshIndicator(
                  color: p.gold,
                  backgroundColor: p.card,
                  onRefresh: () async {
                    context
                        .read<SmartGymBloc>()
                        .add(const RefreshGymDataEvent());
                    await Future<void>.delayed(
                      const Duration(milliseconds: 400),
                    );
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: ClampingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                    children: [
                      if (posts.isEmpty) ...[
                        const SizedBox(height: 48),
                        const CredEmptyState(
                          icon: Icons.campaign_outlined,
                          label: 'No offers or updates posted yet.',
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Share festival offers, posters, holiday notices or timing updates directly to all members.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: p.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Center(
                          child: FilledButton.icon(
                            key: const ValueKey('announcements_empty_add_btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: p.goldButton,
                              foregroundColor: p.onAccent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              _openEditor(context);
                            },
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text(
                              'Post First Update',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ] else ...[
                        Container(
                          decoration: BoxDecoration(
                            color: p.card,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: p.border),
                            boxShadow: p.cardShadow,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Column(
                              children: List.generate(posts.length, (idx) {
                                final post = posts[idx];
                                final isLast = idx == posts.length - 1;
                                final isConfirmingDel =
                                    _pendingDeleteId == post.id;
                                Uint8List? thumbBytes;
                                if (post.hasImage) {
                                  try {
                                    thumbBytes =
                                        base64Decode(post.imageBase64);
                                  } catch (_) {}
                                }

                                return Column(
                                  children: [
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        key: ValueKey(
                                          'announcement_row_${post.id}',
                                        ),
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          _openEditor(context, existing: post);
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            14,
                                            14,
                                            10,
                                            14,
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Container(
                                                width: 48,
                                                height: 48,
                                                decoration: BoxDecoration(
                                                  color: p.bg,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: p.border,
                                                  ),
                                                ),
                                                clipBehavior: Clip.antiAlias,
                                                child: thumbBytes != null
                                                    ? Image.memory(
                                                        thumbBytes,
                                                        fit: BoxFit.cover,
                                                      )
                                                    : Icon(
                                                        Icons.campaign_rounded,
                                                        size: 21,
                                                        color: p.gold,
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
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 7,
                                                            vertical: 2,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: p.gold
                                                                .withValues(
                                                              alpha: 0.12,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              6,
                                                            ),
                                                          ),
                                                          child: Text(
                                                            post.tag,
                                                            style: TextStyle(
                                                              fontSize: 10,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: p.gold,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Text(
                                                          post.expiryLabel(),
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: post.isExpired
                                                                ? p.danger
                                                                : p.textMuted,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      post.title.isNotEmpty
                                                          ? post.title
                                                          : (post.message
                                                                  .isNotEmpty
                                                              ? post.message
                                                              : 'Poster Banner'),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: p.textPrimary,
                                                      ),
                                                    ),
                                                    if (post.title.isNotEmpty &&
                                                        post.message
                                                            .isNotEmpty) ...[
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        post.message,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              p.textSecondary,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              if (isConfirmingDel)
                                                GestureDetector(
                                                  key: ValueKey(
                                                    'announcement_confirm_del_${post.id}',
                                                  ),
                                                  onTap: () {
                                                    HapticFeedback
                                                        .mediumImpact();
                                                    setState(
                                                      () => _pendingDeleteId =
                                                          null,
                                                    );
                                                    context
                                                        .read<SmartGymBloc>()
                                                        .add(
                                                          DeleteGymAnnouncementEvent(
                                                            post.id,
                                                          ),
                                                        );
                                                  },
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 8,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: p.danger,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        99,
                                                      ),
                                                    ),
                                                    child: const Text(
                                                      'Delete?',
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                              else
                                                IconButton(
                                                  key: ValueKey(
                                                    'announcement_del_${post.id}',
                                                  ),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  onPressed: () {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    setState(
                                                      () => _pendingDeleteId =
                                                          post.id,
                                                    );
                                                  },
                                                  icon: Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    size: 18,
                                                    color: p.textMuted,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!isLast)
                                      Divider(
                                        height: 1,
                                        indent: 74,
                                        color: p.border,
                                      ),
                                  ],
                                );
                              }),
                            ),
                          ),
                        ),
                      ],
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

class _AnnouncementEditorDialog extends StatefulWidget {
  const _AnnouncementEditorDialog({this.existing});

  final GymAnnouncement? existing;

  @override
  State<_AnnouncementEditorDialog> createState() =>
      _AnnouncementEditorDialogState();
}

class _AnnouncementEditorDialogState extends State<_AnnouncementEditorDialog> {
  late String _tag;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _messageCtrl;
  late String _imageBase64;
  /// `3`, `7`, `30`, `0` (No Expiry), or `-1` (Custom start & end date).
  int _expiryDays = 7;
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  String? _error;

  bool get _isEdit => widget.existing != null;
  bool get _isCustom => _expiryDays == -1;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _formatDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _tag = ex?.tag ?? 'Offer';
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _messageCtrl = TextEditingController(text: ex?.message ?? '');
    _imageBase64 = ex?.imageBase64 ?? '';
    if (ex != null) {
      if (ex.hasStartDate) {
        _expiryDays = -1;
        _customStartDate =
            _dateOnly(DateTime.fromMillisecondsSinceEpoch(ex.startsAtMs));
        if (ex.hasExpiry) {
          _customEndDate =
              _dateOnly(DateTime.fromMillisecondsSinceEpoch(ex.expiresAtMs));
        }
      } else if (!ex.hasExpiry) {
        _expiryDays = 0;
      } else {
        final rem = ((ex.expiresAtMs - DateTime.now().millisecondsSinceEpoch) /
                Duration.millisecondsPerDay)
            .ceil();
        if (rem <= 3) {
          _expiryDays = 3;
        } else if (rem <= 7) {
          _expiryDays = 7;
        } else {
          _expiryDays = 30;
        }
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPoster() async {
    HapticFeedback.selectionClick();
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 55,
        maxWidth: 960,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      final encoded = base64Encode(bytes);
      if (encoded.length > 680000) {
        setState(
          () => _error = 'Poster image is too large. Pick a smaller image.',
        );
        return;
      }
      setState(() {
        _imageBase64 = encoded;
        _error = null;
      });
    } catch (_) {}
  }

  Future<void> _pickCustomDateRange(BuildContext ctx) async {
    HapticFeedback.selectionClick();
    final today = _dateOnly(DateTime.now());
    final firstDate = _isEdit &&
            _customStartDate != null &&
            _customStartDate!.isBefore(today)
        ? _customStartDate!
        : today;
    final lastDate = DateTime(today.year + 2, 12, 31);
    final initialRange = (_customStartDate != null && _customEndDate != null)
        ? DateTimeRange(start: _customStartDate!, end: _customEndDate!)
        : null;

    final picked = await showCustomRangeBottomSheet(
      ctx,
      initialRange: initialRange,
      firstDate: firstDate,
      lastDate: lastDate,
      forwardMode: true,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customStartDate = _dateOnly(picked.start);
      _customEndDate = _dateOnly(picked.end);
      _error = null;
    });
  }

  void _save() {
    FocusManager.instance.primaryFocus?.unfocus();
    final title = _titleCtrl.text.trim();
    final message = _messageCtrl.text.trim();
    if (title.isEmpty && message.isEmpty && _imageBase64.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(
        () => _error = 'Add a title, message, or attach a poster image.',
      );
      return;
    }

    final now = DateTime.now();
    final today = _dateOnly(now);
    final nowMs = now.millisecondsSinceEpoch;
    int startsAtMs = 0;
    int expiresAtMs = 0;

    if (_isCustom) {
      if (_customStartDate == null || _customEndDate == null) {
        HapticFeedback.heavyImpact();
        setState(() => _error = 'Select both start date and end date.');
        return;
      }
      if (!_isEdit && _customStartDate!.isBefore(today)) {
        HapticFeedback.heavyImpact();
        setState(() => _error = 'Start date cannot be in the past.');
        return;
      }
      if (_customEndDate!.isBefore(today)) {
        HapticFeedback.heavyImpact();
        setState(() => _error = 'End date must be today or in the future.');
        return;
      }
      if (_customEndDate!.isBefore(_customStartDate!)) {
        HapticFeedback.heavyImpact();
        setState(() => _error = 'End date must be on or after start date.');
        return;
      }
      startsAtMs = DateTime(
        _customStartDate!.year,
        _customStartDate!.month,
        _customStartDate!.day,
        0,
        0,
        0,
      ).millisecondsSinceEpoch;
      expiresAtMs = DateTime(
        _customEndDate!.year,
        _customEndDate!.month,
        _customEndDate!.day,
        23,
        59,
        59,
        999,
      ).millisecondsSinceEpoch;
    } else {
      expiresAtMs = _expiryDays <= 0
          ? 0
          : nowMs + (_expiryDays * Duration.millisecondsPerDay);
    }

    final announcement = GymAnnouncement(
      id: widget.existing?.id ?? 'ann_$nowMs',
      tag: _tag,
      title: title,
      message: message,
      imageBase64: _imageBase64,
      createdAtMs: widget.existing?.createdAtMs ?? nowMs,
      startsAtMs: startsAtMs,
      expiresAtMs: expiresAtMs,
    );

    final bloc = context.read<SmartGymBloc>();
    HapticFeedback.mediumImpact();
    if (_isEdit) {
      bloc.add(UpdateGymAnnouncementEvent(announcement));
    } else {
      bloc.add(AddGymAnnouncementEvent(announcement));
    }
    Navigator.of(context).pop();
  }

  InputDecoration _inputDec(AppPalette dp, String label, {String? hint}) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: dp.textSecondary,
        ),
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: 12,
          color: dp.textMuted,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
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
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: dp.gold, width: 1.4),
        ),
        isDense: true,
      );

  Widget _sectionLabel(AppPalette dp, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: dp.textMuted,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    Uint8List? previewBytes;
    if (_imageBase64.isNotEmpty) {
      try {
        previewBytes = base64Decode(_imageBase64);
      } catch (_) {}
    }

    const expiryOptions = <(int, String)>[
      (3, '3 Days'),
      (7, '7 Days'),
      (30, '30 Days'),
      (0, 'Never'),
      (-1, 'Custom'),
    ];

    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (ctx) {
          final dp = AppPalette.of(ctx);
          final kb = MediaQuery.of(ctx).viewInsets.bottom;

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, kb + 12),
              child: Material(
                color: dp.card,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(color: dp.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.80,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 8),
                      Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          color: dp.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _isEdit
                                    ? 'Edit Offer / Update'
                                    : 'New Offer / Update',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                  color: dp.textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => Navigator.pop(ctx),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 19,
                                color: dp.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: dp.border),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _sectionLabel(dp, 'CATEGORY'),
                              SizedBox(height: 7),
                              Wrap(
                                spacing: 7,
                                runSpacing: 7,
                                children: GymAnnouncement.defaultTags.map((t) {
                                  final sel = _tag == t;
                                  return GestureDetector(
                                    key: ValueKey('announcement_tag_$t'),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _tag = t);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: sel
                                            ? dp.gold.withValues(alpha: 0.14)
                                            : dp.bg,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: sel ? dp.gold : dp.border,
                                          width: sel ? 1.2 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        t,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: sel
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: sel
                                              ? dp.gold
                                              : dp.textSecondary,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 12),

                              TextField(
                                key: const ValueKey('announcement_title_input'),
                                controller: _titleCtrl,
                                onChanged: (_) {
                                  if (_error != null) {
                                    setState(() => _error = null);
                                  }
                                },
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: dp.textPrimary,
                                ),
                                decoration: _inputDec(
                                  dp,
                                  'Title',
                                  hint: 'e.g. Pongal 30% Yearly Offer',
                                ),
                              ),
                              const SizedBox(height: 10),

                              TextField(
                                key: const ValueKey(
                                  'announcement_message_input',
                                ),
                                controller: _messageCtrl,
                                maxLines: 3,
                                minLines: 2,
                                onChanged: (_) {
                                  if (_error != null) {
                                    setState(() => _error = null);
                                  }
                                },
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: dp.textPrimary,
                                ),
                                decoration: _inputDec(
                                  dp,
                                  'Message (optional)',
                                  hint: 'Offer details, dates, or holiday notice...',
                                ),
                              ),
                              const SizedBox(height: 20),

                              _sectionLabel(dp, 'POSTER IMAGE (OPTIONAL)'),
                              SizedBox(height: 7),
                              if (previewBytes != null)
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: SizedBox(
                                        height: 112,
                                        child: Image.memory(
                                          previewBytes,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            key: const ValueKey(
                                              'announcement_pick_poster_btn',
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: dp.textPrimary,
                                              side: BorderSide(color: dp.border),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 7,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            onPressed: _pickPoster,
                                            icon: const Icon(
                                              Icons.photo_library_outlined,
                                              size: 15,
                                            ),
                                            label: const Text(
                                              'Change',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: dp.danger,
                                            side: BorderSide(
                                              color: dp.danger
                                                  .withValues(alpha: 0.4),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 7,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          onPressed: () => setState(
                                            () => _imageBase64 = '',
                                          ),
                                          child: const Text(
                                            'Remove',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                )
                              else
                                Material(
                                  color: dp.bg,
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    key: const ValueKey(
                                      'announcement_pick_poster_btn',
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: _pickPoster,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: dp.border),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 18,
                                            color: dp.gold,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              'Attach offer poster or photo',
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: dp.textSecondary,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: dp.card,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border:
                                                  Border.all(color: dp.border),
                                            ),
                                            child: Text(
                                              'Browse',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: dp.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 20),

                              _sectionLabel(dp, 'AUTO-HIDE AFTER'),
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 7,
                                runSpacing: 7,
                                children: expiryOptions.map((opt) {
                                  final sel = _expiryDays == opt.$1;
                                  return GestureDetector(
                                    key: opt.$1 == -1
                                        ? const ValueKey(
                                            'announcement_expiry_custom',
                                          )
                                        : null,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _expiryDays = opt.$1;
                                        _error = null;
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: sel
                                            ? dp.gold.withValues(alpha: 0.14)
                                            : dp.bg,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: sel ? dp.gold : dp.border,
                                          width: sel ? 1.2 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        opt.$2,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: sel
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: sel
                                              ? dp.gold
                                              : dp.textSecondary,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              if (_isCustom) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _DateFieldTile(
                                        key: const ValueKey(
                                          'announcement_start_date_btn',
                                        ),
                                        dp: dp,
                                        label: 'Start Date',
                                        value: _customStartDate != null
                                            ? _formatDate(_customStartDate!)
                                            : 'Select date',
                                        hasValue: _customStartDate != null,
                                        onTap: () => _pickCustomDateRange(ctx),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _DateFieldTile(
                                        key: const ValueKey(
                                          'announcement_end_date_btn',
                                        ),
                                        dp: dp,
                                        label: 'End Date',
                                        value: _customEndDate != null
                                            ? _formatDate(_customEndDate!)
                                            : 'Select date',
                                        hasValue: _customEndDate != null,
                                        onTap: () => _pickCustomDateRange(ctx),
                                      ),
                                    ),
                                  ],
                                ),
                              ],

                              if (_error != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                  _error!,
                                  key: const ValueKey(
                                    'announcement_modal_error',
                                  ),
                                  style: TextStyle(
                                    color: dp.danger,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),

                              SizedBox(
                                height: 44,
                                child: FilledButton(
                                  key: const ValueKey('announcement_save_btn'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: dp.goldButton,
                                    foregroundColor: dp.onAccent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: _save,
                                  child: Text(
                                    _isEdit
                                        ? 'Save Changes'
                                        : 'Publish to Members',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DateFieldTile extends StatelessWidget {
  const _DateFieldTile({
    super.key,
    required this.dp,
    required this.label,
    required this.value,
    required this.hasValue,
    required this.onTap,
  });

  final AppPalette dp;
  final String label;
  final String value;
  final bool hasValue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: dp.bg,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: hasValue ? dp.gold.withValues(alpha: 0.7) : dp.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 14,
                color: hasValue ? dp.gold : dp.textMuted,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: dp.textMuted,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            hasValue ? FontWeight.w700 : FontWeight.w500,
                        color: hasValue ? dp.textPrimary : dp.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
