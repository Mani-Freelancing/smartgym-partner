import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../domain/models/gym_class.dart';
import '../../../../domain/models/gym_member.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';

/// Clean, Equinox-minimal Group Classes & Workshops manager shared by Owner
/// and Trainer portals. Supports any custom topic, schedule, included/paid
/// pricing, member enrollment, and UPI/Cash payment screenshot confirmation.
class PartnerGroupClassesScreen extends StatefulWidget {
  const PartnerGroupClassesScreen({super.key});

  static Future<void> open(BuildContext context) {
    final bloc = context.read<SmartGymBloc>();
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: const PartnerGroupClassesScreen(),
        ),
      ),
    );
  }

  @override
  State<PartnerGroupClassesScreen> createState() =>
      _PartnerGroupClassesScreenState();
}

class _PartnerGroupClassesScreenState extends State<PartnerGroupClassesScreen> {
  String _selectedTopic = 'All';

  static IconData _iconForTopic(String topic) {
    final lower = topic.trim().toLowerCase();
    if (lower.contains('yoga') || lower.contains('pilates') || lower.contains('mobility')) {
      return Icons.self_improvement_rounded;
    }
    if (lower.contains('zumba') || lower.contains('dance')) {
      return Icons.music_note_rounded;
    }
    if (lower.contains('box') || lower.contains('mma') || lower.contains('kick')) {
      return Icons.sports_mma_rounded;
    }
    if (lower.contains('spin') || lower.contains('cycl')) {
      return Icons.directions_bike_rounded;
    }
    if (lower.contains('hiit') || lower.contains('cardio') || lower.contains('burn')) {
      return Icons.local_fire_department_rounded;
    }
    if (lower.contains('workshop') || lower.contains('clinic')) {
      return Icons.school_outlined;
    }
    return Icons.fitness_center_rounded;
  }

  Future<void> _openClassEditor(
    BuildContext context, {
    GymClass? existing,
  }) async {
    final bloc = context.read<SmartGymBloc>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: _GymClassEditorDialog(existing: existing),
      ),
    );
  }

  Future<void> _openClassRoster(
    BuildContext context,
    GymClass gymClass,
  ) async {
    final bloc = context.read<SmartGymBloc>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.lightCardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: _ClassRosterSheet(
          classId: gymClass.id,
          onEditClass: (latest) {
            Navigator.of(context).pop();
            _openClassEditor(context, existing: latest);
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
              final allClasses = state.gymClasses;
              final topicSet = <String>{
                for (final c in allClasses)
                  if (c.topic.trim().isNotEmpty) c.topic.trim(),
              };
              final topics = ['All', ...topicSet];
              if (!topics.contains(_selectedTopic)) {
                _selectedTopic = 'All';
              }
              final visibleClasses = _selectedTopic == 'All'
                  ? allClasses
                  : allClasses
                      .where(
                        (c) =>
                            c.topic.trim().toLowerCase() ==
                            _selectedTopic.toLowerCase(),
                      )
                      .toList();

              return Scaffold(
                backgroundColor: p.bg,
                appBar: AppBar(
                  backgroundColor: p.bg,
                  foregroundColor: p.textPrimary,
                  surfaceTintColor: Colors.transparent,
                  title: Text(
                    'Group Classes',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: p.textPrimary,
                    ),
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Center(
                        child: Material(
                          color: p.goldButton,
                          borderRadius: BorderRadius.circular(99),
                          child: InkWell(
                            key: const ValueKey('group_classes_add_btn'),
                            borderRadius: BorderRadius.circular(99),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _openClassEditor(context);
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
                                    'Add Class',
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
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                    children: [
                      if (topics.length > 2) ...[
                        SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: topics.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, idx) {
                              final t = topics[idx];
                              final selected = t == _selectedTopic;
                              return GestureDetector(
                                key: ValueKey('class_topic_filter_$t'),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _selectedTopic = t);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected ? p.goldButton : p.card,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color:
                                          selected ? p.goldButton : p.border,
                                    ),
                                  ),
                                  child: Text(
                                    t,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? p.onAccent
                                          : p.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (visibleClasses.isEmpty) ...[
                        const SizedBox(height: 48),
                        const CredEmptyState(
                          icon: Icons.self_improvement_rounded,
                          label: 'No group classes added yet.',
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Optional — add Zumba, Yoga, HIIT, Boxing or weekend workshops.',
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
                            key: const ValueKey('group_classes_empty_add_btn'),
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
                              _openClassEditor(context);
                            },
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text(
                              'Add First Class',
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
                              children: List.generate(visibleClasses.length,
                                  (idx) {
                                final item = visibleClasses[idx];
                                final isLast =
                                    idx == visibleClasses.length - 1;
                                final coachPart =
                                    item.coachName.trim().isNotEmpty
                                        ? ' · ${item.coachName.trim()}'
                                        : '';
                                final spotsPart = item.hasSpotLimit
                                    ? '${item.totalBooked}/${item.maxSpots} booked'
                                    : '${item.totalBooked} booked';

                                return Column(
                                  children: [
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        key: ValueKey(
                                          'group_class_row_${item.id}',
                                        ),
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          _openClassRoster(context, item);
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            14,
                                            14,
                                            12,
                                            14,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 42,
                                                height: 42,
                                                decoration: BoxDecoration(
                                                  color: p.bg,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: p.border,
                                                  ),
                                                ),
                                                child: Icon(
                                                  _iconForTopic(item.topic),
                                                  size: 20,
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
                                                        Flexible(
                                                          child: Text(
                                                            item.title,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 14.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              letterSpacing:
                                                                  -0.2,
                                                              color:
                                                                  p.textPrimary,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Text(
                                                          item.topic,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: p.textMuted,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      '${item.scheduleSummary}$coachPart',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: p.textSecondary,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Row(
                                                      children: [
                                                        Text(
                                                          item.priceSummary,
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: item.isPaid
                                                                ? p.gold
                                                                : p.accent,
                                                          ),
                                                        ),
                                                        Text(
                                                          ' · $spotsPart',
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w500,
                                                            color:
                                                                p.textSecondary,
                                                          ),
                                                        ),
                                                        if (item.pendingCount >
                                                            0) ...[
                                                          Text(
                                                            ' · ${item.pendingCount} pending',
                                                            style: TextStyle(
                                                              fontSize: 11.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: p.amber,
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Icon(
                                                Icons.chevron_right_rounded,
                                                size: 20,
                                                color: p.textMuted,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (!isLast)
                                      Divider(
                                        height: 1,
                                        indent: 68,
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

/// Clean floating dialog (`16px` horizontal inset) for creating or editing a
/// [GymClass] with custom topics, titles, coach, schedule, and Included/Paid pricing.
class _GymClassEditorDialog extends StatefulWidget {
  const _GymClassEditorDialog({this.existing});

  final GymClass? existing;

  @override
  State<_GymClassEditorDialog> createState() => _GymClassEditorDialogState();
}

class _GymClassEditorDialogState extends State<_GymClassEditorDialog> {
  late final TextEditingController _topicCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _coachCtrl;
  late final TextEditingController _timeCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _spotsCtrl;
  late final Set<String> _selectedDays;
  late int _durationMinutes;
  late bool _isPaid;
  late String _billingType;
  bool _pendingDeleteConfirm = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _topicCtrl = TextEditingController(text: ex?.topic ?? 'Zumba');
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _coachCtrl = TextEditingController(text: ex?.coachName ?? '');
    _timeCtrl = TextEditingController(text: ex?.timeLabel ?? '7:00 AM');
    _priceCtrl = TextEditingController(
      text: ex != null && ex.priceInr > 0 ? '${ex.priceInr}' : '',
    );
    _spotsCtrl = TextEditingController(
      text: ex != null && ex.maxSpots > 0 ? '${ex.maxSpots}' : '',
    );
    _selectedDays = Set<String>.from(
      ex != null && ex.days.isNotEmpty
          ? ex.days
          : const ['Mon', 'Wed', 'Fri'],
    );
    _durationMinutes = ex?.durationMinutes ?? 45;
    _isPaid = ex?.isPaid ?? false;
    _billingType = ex?.billingType ?? 'monthly';
  }

  @override
  void dispose() {
    _topicCtrl.dispose();
    _titleCtrl.dispose();
    _coachCtrl.dispose();
    _timeCtrl.dispose();
    _priceCtrl.dispose();
    _spotsCtrl.dispose();
    super.dispose();
  }

  InputDecoration _dec(AppPalette dp, String label, {String? hint}) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 11.5, color: dp.textSecondary),
        hintText: hint,
        hintStyle: TextStyle(fontSize: 11.5, color: dp.textMuted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        filled: true,
        fillColor: dp.bg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: dp.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: dp.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: dp.gold, width: 1.3),
        ),
        isDense: true,
      );

  void _save() {
    FocusManager.instance.primaryFocus?.unfocus();
    final topic = _topicCtrl.text.trim();
    final title = _titleCtrl.text.trim();
    if (topic.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _error = 'Select or enter a class topic.');
      return;
    }
    if (title.isEmpty) {
      HapticFeedback.heavyImpact();
      setState(() => _error = 'Enter a class title (e.g. Morning Power Yoga).');
      return;
    }
    int parsedPrice = 0;
    if (_isPaid) {
      parsedPrice = int.tryParse(_priceCtrl.text.trim()) ?? 0;
      if (parsedPrice <= 0) {
        HapticFeedback.heavyImpact();
        setState(() => _error = 'Enter a valid price in ₹ for a paid class.');
        return;
      }
    }
    final parsedSpots = int.tryParse(_spotsCtrl.text.trim()) ?? 0;
    final orderedDays = GymClass.weekDays
        .where((d) => _selectedDays.contains(d))
        .toList();

    final bloc = context.read<SmartGymBloc>();
    final id = widget.existing?.id ??
        'cls_${DateTime.now().millisecondsSinceEpoch}';
    final gymClass = GymClass(
      id: id,
      topic: topic,
      title: title,
      coachName: _coachCtrl.text.trim(),
      days: orderedDays,
      timeLabel: _timeCtrl.text.trim().isEmpty
          ? '7:00 AM'
          : _timeCtrl.text.trim(),
      durationMinutes: _durationMinutes,
      isPaid: _isPaid,
      priceInr: parsedPrice,
      billingType: _billingType,
      maxSpots: parsedSpots.clamp(0, 500),
      enrollments: widget.existing?.enrollments ?? const [],
    );

    HapticFeedback.mediumImpact();
    if (_isEdit) {
      bloc.add(UpdateGymClassEvent(gymClass));
    } else {
      bloc.add(AddGymClassEvent(gymClass));
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (ctx) {
          final dp = AppPalette.of(ctx);
          final trainers = ctx.read<SmartGymBloc>().state.trainers;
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
                        padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                        child: Row(
                          children: [
                            Icon(
                              Icons.self_improvement_rounded,
                              size: 18,
                              color: dp.gold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _isEdit ? 'Edit Class' : 'Add Group Class',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: dp.textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => Navigator.pop(ctx),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: dp.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                  Divider(height: 1, color: dp.border),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Topic & Title',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: dp.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: GymClass.defaultTopics.map((t) {
                                final sel = _topicCtrl.text
                                        .trim()
                                        .toLowerCase() ==
                                    t.toLowerCase();
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: GestureDetector(
                                    key: ValueKey('class_topic_chip_$t'),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _topicCtrl.text = t;
                                        _error = null;
                                      });
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 5.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: sel ? dp.goldButton : dp.bg,
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color:
                                              sel ? dp.goldButton : dp.border,
                                        ),
                                      ),
                                      child: Text(
                                        t,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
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
                            key: const ValueKey('class_topic_input'),
                            controller: _topicCtrl,
                            onChanged: (_) => setState(() => _error = null),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: dp.textPrimary,
                            ),
                            decoration: _dec(
                              dp,
                              'Topic / Category',
                              hint: 'e.g. Zumba, Yoga, Boxing',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('class_title_input'),
                            controller: _titleCtrl,
                            onChanged: (_) {
                              if (_error != null) setState(() => _error = null);
                            },
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: dp.textPrimary,
                            ),
                            decoration: _dec(
                              dp,
                              'Class Title',
                              hint: 'e.g. Morning Power Yoga',
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Coach & Schedule',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: dp.textSecondary,
                            ),
                          ),
                          if (trainers.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: trainers.map((t) {
                                  final sel = _coachCtrl.text
                                          .trim()
                                          .toLowerCase() ==
                                      t.name.trim().toLowerCase();
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _coachCtrl.text = t.name);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: sel ? dp.goldButton : dp.bg,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                          border: Border.all(
                                            color: sel
                                                ? dp.goldButton
                                                : dp.border,
                                          ),
                                        ),
                                        child: Text(
                                          t.name,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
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
                          ],
                          const SizedBox(height: 10),
                          TextField(
                            key: const ValueKey('class_coach_input'),
                            controller: _coachCtrl,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: dp.textPrimary,
                            ),
                            decoration: _dec(
                              dp,
                              'Instructor / Coach (Optional)',
                              hint: 'Pick above or enter guest coach',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: GymClass.weekDays.map((d) {
                              final sel = _selectedDays.contains(d);
                              return GestureDetector(
                                key: ValueKey('class_day_$d'),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    if (sel) {
                                      _selectedDays.remove(d);
                                    } else {
                                      _selectedDays.add(d);
                                    }
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sel ? dp.goldButton : dp.bg,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: sel ? dp.goldButton : dp.border,
                                    ),
                                  ),
                                  child: Text(
                                    d,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: sel
                                          ? dp.onAccent
                                          : dp.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('class_time_input'),
                                  controller: _timeCtrl,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: dp.textPrimary,
                                  ),
                                  decoration: _dec(
                                    dp,
                                    'Time',
                                    hint: '7:00 AM',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('class_spots_input'),
                                  controller: _spotsCtrl,
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: dp.textPrimary,
                                  ),
                                  decoration: _dec(
                                    dp,
                                    'Max Spots',
                                    hint: 'Unlimited',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [30, 45, 60, 90].map((mins) {
                              final sel = _durationMinutes == mins;
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _durationMinutes = mins);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? dp.gold.withValues(alpha: 0.14)
                                        : dp.bg,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: sel ? dp.gold : dp.border,
                                    ),
                                  ),
                                  child: Text(
                                    '$mins min',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: sel
                                          ? dp.gold
                                          : dp.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Pricing',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: dp.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: dp.bg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: dp.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    key: const ValueKey(
                                      'class_pricing_free_btn',
                                    ),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _isPaid = false;
                                        _error = null;
                                      });
                                    },
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: !_isPaid
                                            ? dp.card
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Text(
                                        'Included (Free)',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: !_isPaid
                                              ? dp.textPrimary
                                              : dp.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    key: const ValueKey(
                                      'class_pricing_paid_btn',
                                    ),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      setState(() {
                                        _isPaid = true;
                                        _error = null;
                                      });
                                    },
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _isPaid
                                            ? dp.card
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Text(
                                        'Paid Add-On',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _isPaid
                                              ? dp.gold
                                              : dp.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_isPaid) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const ValueKey('class_price_input'),
                                    controller: _priceCtrl,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) {
                                      if (_error != null) {
                                        setState(() => _error = null);
                                      }
                                    },
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: dp.textPrimary,
                                    ),
                                    decoration: _dec(
                                      dp,
                                      'Price (₹)',
                                      hint: 'e.g. 999',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ToggleButtons(
                                  isSelected: [
                                    _billingType == 'monthly',
                                    _billingType == 'session',
                                  ],
                                  onPressed: (i) {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _billingType =
                                          i == 0 ? 'monthly' : 'session';
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(11),
                                  selectedColor: dp.onAccent,
                                  fillColor: dp.goldButton,
                                  color: dp.textSecondary,
                                  borderColor: dp.border,
                                  selectedBorderColor: dp.goldButton,
                                  constraints: const BoxConstraints(
                                    minHeight: 40,
                                    minWidth: 66,
                                  ),
                                  children: const [
                                    Text(
                                      '/ mo',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '/ session',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: dp.border),
                  if (_error != null)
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
                        _error!,
                        key: const ValueKey('class_modal_error'),
                        style: TextStyle(
                          color: dp.danger,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Row(
                      children: [
                        if (_isEdit)
                          TextButton.icon(
                            key: const ValueKey('class_modal_delete_btn'),
                            style: TextButton.styleFrom(
                              foregroundColor: dp.danger,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            onPressed: () {
                              if (!_pendingDeleteConfirm) {
                                HapticFeedback.selectionClick();
                                setState(() => _pendingDeleteConfirm = true);
                                return;
                              }
                              HapticFeedback.mediumImpact();
                              ctx.read<SmartGymBloc>().add(
                                    DeleteGymClassEvent(widget.existing!.id),
                                  );
                              Navigator.pop(ctx);
                            },
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _pendingDeleteConfirm ? 'Confirm?' : 'Delete',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: dp.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton(
                          key: const ValueKey('class_save_btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: dp.goldButton,
                            foregroundColor: dp.onAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _save,
                          child: Text(
                            _isEdit ? 'Save Changes' : 'Save Class',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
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

/// Bottom sheet showing a class's enrolled members, quick `+ Enroll Member`,
/// and Cash/UPI payment confirmation with optional payment screenshot proof.
class _ClassRosterSheet extends StatefulWidget {
  const _ClassRosterSheet({
    required this.classId,
    required this.onEditClass,
  });

  final String classId;
  final ValueChanged<GymClass> onEditClass;

  @override
  State<_ClassRosterSheet> createState() => _ClassRosterSheetState();
}

class _ClassRosterSheetState extends State<_ClassRosterSheet> {
  String? _pendingRemoveMemberId;

  Future<void> _openEnrollOrConfirmPayment(
    BuildContext context, {
    required GymClass gymClass,
    GymMember? memberToEnroll,
    ClassEnrollment? pendingEnrollment,
  }) async {
    final bloc = context.read<SmartGymBloc>();
    await showDialog<void>(
      context: context,
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: _ClassPaymentProofDialog(
          gymClass: gymClass,
          memberToEnroll: memberToEnroll,
          pendingEnrollment: pendingEnrollment,
        ),
      ),
    );
  }

  void _openMemberPicker(BuildContext context, GymClass gymClass) {
    final bloc = context.read<SmartGymBloc>();
    final state = bloc.state;
    final alreadyIds = gymClass.enrollments.map((e) => e.memberId).toSet();
    final available =
        state.members.where((m) => !alreadyIds.contains(m.id)).toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.lightCardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: Builder(
          builder: (ctx) {
            final p = AppPalette.of(ctx);
            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.65,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                      child: Row(
                        children: [
                          Text(
                            'Enroll Member',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            gymClass.priceSummary,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: gymClass.isPaid ? p.gold : p.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: p.border),
                    if (available.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          'All gym members are already enrolled.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: available.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, indent: 18, color: p.border),
                          itemBuilder: (_, idx) {
                            final m = available[idx];
                            return ListTile(
                              key: ValueKey('class_pick_member_${m.id}'),
                              title: Text(
                                m.name,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: p.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                m.phone,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.textSecondary,
                                ),
                              ),
                              trailing: Icon(
                                Icons.add_circle_outline_rounded,
                                color: p.gold,
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                if (!gymClass.isPaid) {
                                  HapticFeedback.selectionClick();
                                  bloc.add(
                                    EnrollMemberInClassEvent(
                                      classId: gymClass.id,
                                      enrollment: ClassEnrollment(
                                        memberId: m.id,
                                        memberName: m.name,
                                        memberPhone: m.phone,
                                        status: 'confirmed',
                                        paidAmountInr: 0,
                                        paymentMode: 'Included',
                                        enrolledAtMs: DateTime.now()
                                            .millisecondsSinceEpoch,
                                      ),
                                    ),
                                  );
                                } else {
                                  _openEnrollOrConfirmPayment(
                                    context,
                                    gymClass: gymClass,
                                    memberToEnroll: m,
                                  );
                                }
                              },
                            );
                          },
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

  void _previewProof(BuildContext context, ClassEnrollment e) {
    final p = AppPalette.of(context);
    try {
      final bytes = base64Decode(e.paymentProofBase64);
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: p.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${e.memberName} · ₹${e.paidAmountInr} (${e.paymentMode})',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(ctx),
                      icon: Icon(Icons.close_rounded, color: p.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    bytes,
                    height: 320,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (ctx) {
          final p = AppPalette.of(ctx);
          return BlocBuilder<SmartGymBloc, SmartGymState>(
            builder: (ctx, state) {
              final match = state.gymClasses
                  .where((c) => c.id == widget.classId)
                  .toList();
              if (match.isEmpty) {
                return const SizedBox.shrink();
              }
              final gymClass = match.first;
              return SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.80,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: p.border,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    gymClass.title,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${gymClass.topic} · ${gymClass.scheduleSummary}'
                                    '${gymClass.coachName.isNotEmpty ? ' · ${gymClass.coachName}' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              key: const ValueKey('class_roster_edit_btn'),
                              style: TextButton.styleFrom(
                                foregroundColor: p.gold,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => widget.onEditClass(gymClass),
                              icon: const Icon(Icons.edit_outlined, size: 15),
                              label: const Text(
                                'Edit',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Text(
                              'Enrolled Members · ${gymClass.totalBooked}'
                              '${gymClass.hasSpotLimit ? '/${gymClass.maxSpots}' : ''}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: p.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            FilledButton.icon(
                              key: const ValueKey('class_enroll_member_btn'),
                              style: FilledButton.styleFrom(
                                backgroundColor: p.goldButton,
                                foregroundColor: p.onAccent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              onPressed: gymClass.isFull
                                  ? null
                                  : () => _openMemberPicker(ctx, gymClass),
                              icon: const Icon(Icons.person_add_alt_1_rounded,
                                  size: 14),
                              label: Text(
                                gymClass.isFull ? 'Full' : 'Enroll',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (gymClass.enrollments.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 22),
                            child: Text(
                              'No members enrolled yet. Tap Enroll to add a member.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: gymClass.enrollments.length,
                              separatorBuilder: (_, _) =>
                                  Divider(height: 1, color: p.border),
                              itemBuilder: (_, idx) {
                                final e = gymClass.enrollments[idx];
                                final isConfirmingDel =
                                    _pendingRemoveMemberId == e.memberId;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              e.memberName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              e.isPending
                                                  ? 'Pending payment confirmation'
                                                  : (e.paidAmountInr > 0
                                                      ? 'Paid ₹${e.paidAmountInr} · ${e.paymentMode}'
                                                      : 'Confirmed · Included'),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: e.isPending
                                                    ? p.amber
                                                    : p.accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (e.hasPaymentProof)
                                        IconButton(
                                          tooltip: 'View payment proof',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              _previewProof(ctx, e),
                                          icon: Icon(
                                            Icons.receipt_long_rounded,
                                            size: 18,
                                            color: p.gold,
                                          ),
                                        ),
                                      if (e.isPending)
                                        TextButton(
                                          key: ValueKey(
                                            'class_confirm_pay_${e.memberId}',
                                          ),
                                          style: TextButton.styleFrom(
                                            foregroundColor: p.gold,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                          ),
                                          onPressed: () =>
                                              _openEnrollOrConfirmPayment(
                                            ctx,
                                            gymClass: gymClass,
                                            pendingEnrollment: e,
                                          ),
                                          child: const Text(
                                            'Confirm',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      if (isConfirmingDel)
                                        GestureDetector(
                                          onTap: () {
                                            HapticFeedback.mediumImpact();
                                            setState(
                                              () =>
                                                  _pendingRemoveMemberId = null,
                                            );
                                            ctx.read<SmartGymBloc>().add(
                                                  RemoveClassEnrollmentEvent(
                                                    classId: gymClass.id,
                                                    memberId: e.memberId,
                                                  ),
                                                );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: dpColorDanger(p),
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                            ),
                                            child: const Text(
                                              'Remove?',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        )
                                      else
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            HapticFeedback.selectionClick();
                                            setState(
                                              () => _pendingRemoveMemberId =
                                                  e.memberId,
                                            );
                                          },
                                          icon: Icon(
                                            Icons.delete_outline_rounded,
                                            size: 17,
                                            color: p.textMuted,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Color dpColorDanger(AppPalette p) => p.danger;
}

/// Floating dialog to confirm Cash/UPI payment + optional payment screenshot
/// proof when enrolling a member into a paid class.
class _ClassPaymentProofDialog extends StatefulWidget {
  const _ClassPaymentProofDialog({
    required this.gymClass,
    this.memberToEnroll,
    this.pendingEnrollment,
  });

  final GymClass gymClass;
  final GymMember? memberToEnroll;
  final ClassEnrollment? pendingEnrollment;

  @override
  State<_ClassPaymentProofDialog> createState() =>
      _ClassPaymentProofDialogState();
}

class _ClassPaymentProofDialogState extends State<_ClassPaymentProofDialog> {
  late final TextEditingController _amountCtrl;
  String _mode = 'UPI';
  String _proofBase64 = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.gymClass.priceInr > 0 ? '${widget.gymClass.priceInr}' : '',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    HapticFeedback.selectionClick();
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 60,
        maxWidth: 900,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      setState(() {
        _proofBase64 = base64Encode(bytes);
        _error = null;
      });
    } catch (_) {}
  }

  void _confirm() {
    FocusManager.instance.primaryFocus?.unfocus();
    final amt = int.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amt <= 0) {
      setState(() => _error = 'Enter paid amount in ₹.');
      return;
    }
    final bloc = context.read<SmartGymBloc>();
    HapticFeedback.mediumImpact();
    if (widget.pendingEnrollment != null) {
      bloc.add(
        ConfirmClassEnrollmentPaymentEvent(
          classId: widget.gymClass.id,
          memberId: widget.pendingEnrollment!.memberId,
          paidAmountInr: amt,
          paymentMode: _mode,
          paymentProofBase64: _proofBase64,
        ),
      );
    } else if (widget.memberToEnroll != null) {
      final m = widget.memberToEnroll!;
      bloc.add(
        EnrollMemberInClassEvent(
          classId: widget.gymClass.id,
          enrollment: ClassEnrollment(
            memberId: m.id,
            memberName: m.name,
            memberPhone: m.phone,
            status: 'confirmed',
            paidAmountInr: amt,
            paymentMode: _mode,
            paymentProofBase64: _proofBase64,
            enrolledAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        ),
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final targetName =
        widget.memberToEnroll?.name ?? widget.pendingEnrollment?.memberName ?? '';
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (ctx) {
          final p = AppPalette.of(ctx);
          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 16),
            backgroundColor: p.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(color: p.border),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Confirm Class Payment',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$targetName · ${widget.gymClass.title}',
                    style: TextStyle(
                      fontSize: 12,
                      color: p.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const ValueKey('class_pay_amount_input'),
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Amount Paid (₹)',
                      filled: true,
                      fillColor: p.bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: p.border),
                      ),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: ['UPI', 'Cash'].map((mode) {
                      final sel = _mode == mode;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: mode == 'UPI' ? 8 : 0,
                          ),
                          child: GestureDetector(
                            onTap: () => setState(() => _mode = mode),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: sel ? p.goldButton : p.bg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: sel ? p.goldButton : p.border,
                                ),
                              ),
                              child: Text(
                                mode,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: sel ? p.onAccent : p.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('class_upload_proof_btn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _pickScreenshot,
                    icon: Icon(
                      _proofBase64.isNotEmpty
                          ? Icons.check_circle_rounded
                          : Icons.upload_file_rounded,
                      size: 16,
                      color: _proofBase64.isNotEmpty ? p.accent : p.gold,
                    ),
                    label: Text(
                      _proofBase64.isNotEmpty
                          ? 'Payment Screenshot Attached'
                          : 'Attach Payment Screenshot (Optional)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        key: const ValueKey('class_confirm_pay_submit_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.goldButton,
                          foregroundColor: p.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        onPressed: _confirm,
                        child: const Text(
                          'Confirm & Enroll',
                          style: TextStyle(fontWeight: FontWeight.w800),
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
}
