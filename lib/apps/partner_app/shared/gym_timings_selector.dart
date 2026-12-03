import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/gym_tenant.dart';

/// A single open/close time slot (e.g. `5:30 AM–10:00 PM`).
class GymTimingSlot {
  final TimeOfDay start;
  final TimeOfDay end;

  const GymTimingSlot(this.start, this.end);

  String formatSlot() => '${formatTime(start)}–${formatTime(end)}';

  static String formatTime(TimeOfDay t) {
    final hour12 = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour12:$min $period';
  }

  static TimeOfDay? parseTime(String raw) {
    final m = RegExp(
      r'^\s*(\d{1,2})(?::(\d{2}))?\s*(AM|PM)\s*$',
      caseSensitive: false,
    ).firstMatch(raw);
    if (m == null) return null;
    var hour = int.tryParse(m.group(1)!) ?? 0;
    final minute = int.tryParse(m.group(2) ?? '0') ?? 0;
    final period = m.group(3)!.toUpperCase();
    if (hour < 1 || hour > 12 || minute < 0 || minute > 59) return null;
    if (period == 'AM') {
      if (hour == 12) hour = 0;
    } else {
      if (hour != 12) hour += 12;
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  static GymTimingSlot? parseSlot(String raw) {
    final parts = raw.split(RegExp(r'\s*[–\-]\s*'));
    if (parts.length != 2) return null;
    final start = parseTime(parts[0]);
    final end = parseTime(parts[1]);
    if (start == null || end == null) return null;
    return GymTimingSlot(start, end);
  }
}

class ParsedGymSchedule {
  final List<GymTimingSlot> weekdaySlots;
  final bool sundayOpen;
  final List<GymTimingSlot> sundaySlots;

  const ParsedGymSchedule({
    required this.weekdaySlots,
    required this.sundayOpen,
    required this.sundaySlots,
  });
}

/// Dynamic Weekday (Mon–Sat) + Sunday slot builder for studio hours.
/// Lets owners add multiple time portions for weekdays and configure Sunday
/// as Open (with 1–3 slots) or Closed.
class GymTimingsSelector extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final String keyPrefix;

  const GymTimingsSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.keyPrefix = 'timings',
  });

  static const GymTimingSlot defaultWeekdaySlot = GymTimingSlot(
    TimeOfDay(hour: 5, minute: 30),
    TimeOfDay(hour: 22, minute: 0),
  );
  static const GymTimingSlot extraEveningSlot = GymTimingSlot(
    TimeOfDay(hour: 16, minute: 0),
    TimeOfDay(hour: 22, minute: 0),
  );
  static const GymTimingSlot defaultSundaySlot = GymTimingSlot(
    TimeOfDay(hour: 6, minute: 0),
    TimeOfDay(hour: 12, minute: 0),
  );
  static const GymTimingSlot extraSundaySlot = GymTimingSlot(
    TimeOfDay(hour: 17, minute: 0),
    TimeOfDay(hour: 21, minute: 0),
  );

  static String formatSchedule({
    required List<GymTimingSlot> weekdaySlots,
    required bool sundayOpen,
    required List<GymTimingSlot> sundaySlots,
  }) {
    final effectiveWeekdays =
        weekdaySlots.isEmpty ? const [defaultWeekdaySlot] : weekdaySlots;
    final weekdayText = effectiveWeekdays.map((s) => s.formatSlot()).join(', ');
    final String sundayText;
    if (!sundayOpen) {
      sundayText = 'Closed';
    } else {
      final effectiveSun =
          sundaySlots.isEmpty ? const [defaultSundaySlot] : sundaySlots;
      sundayText = effectiveSun.map((s) => s.formatSlot()).join(', ');
    }
    return GymTenant.normalizeTimings(
      'Mon–Sat: $weekdayText • Sun: $sundayText',
    );
  }

  static ParsedGymSchedule parseSchedule(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      return const ParsedGymSchedule(
        weekdaySlots: [defaultWeekdaySlot],
        sundayOpen: true,
        sundaySlots: [defaultSundaySlot],
      );
    }

    // Structured format: "Mon–Sat: <slots> • Sun: <slots|Closed>"
    final structured = RegExp(
      r'^Mon[–\-]Sat:\s*(.+?)\s*•\s*Sun:\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (structured != null) {
      final weekdayPart = structured.group(1)!;
      final sundayPart = structured.group(2)!.trim();
      final weekdays = weekdayPart
          .split(',')
          .map((s) => GymTimingSlot.parseSlot(s.trim()))
          .whereType<GymTimingSlot>()
          .toList();
      final isClosed = sundayPart.toLowerCase() == 'closed';
      final sundays = isClosed
          ? <GymTimingSlot>[]
          : sundayPart
              .split(',')
              .map((s) => GymTimingSlot.parseSlot(s.trim()))
              .whereType<GymTimingSlot>()
              .toList();
      return ParsedGymSchedule(
        weekdaySlots: weekdays.isEmpty ? const [defaultWeekdaySlot] : weekdays,
        sundayOpen: !isClosed,
        sundaySlots: isClosed
            ? const [defaultSundaySlot]
            : (sundays.isEmpty ? const [defaultSundaySlot] : sundays),
      );
    }

    // Legacy single-range or preset strings (e.g. "5:30 AM – 10:00 PM")
    final legacySlots = text
        .split(RegExp(r'[,•]'))
        .map((s) => GymTimingSlot.parseSlot(s.trim()))
        .whereType<GymTimingSlot>()
        .toList();
    if (legacySlots.isNotEmpty) {
      return ParsedGymSchedule(
        weekdaySlots: legacySlots,
        sundayOpen: true,
        sundaySlots: const [defaultSundaySlot],
      );
    }

    return const ParsedGymSchedule(
      weekdaySlots: [defaultWeekdaySlot],
      sundayOpen: true,
      sundaySlots: [defaultSundaySlot],
    );
  }

  @override
  State<GymTimingsSelector> createState() => _GymTimingsSelectorState();
}

class _GymTimingsSelectorState extends State<GymTimingsSelector> {
  late List<GymTimingSlot> _weekdaySlots;
  late bool _sundayOpen;
  late List<GymTimingSlot> _sundaySlots;

  @override
  void initState() {
    super.initState();
    _applyParsed(GymTimingsSelector.parseSchedule(widget.value));
  }

  @override
  void didUpdateWidget(covariant GymTimingsSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      final currentFormatted = GymTimingsSelector.formatSchedule(
        weekdaySlots: _weekdaySlots,
        sundayOpen: _sundayOpen,
        sundaySlots: _sundaySlots,
      );
      if (widget.value.trim() != currentFormatted) {
        _applyParsed(GymTimingsSelector.parseSchedule(widget.value));
      }
    }
  }

  void _applyParsed(ParsedGymSchedule parsed) {
    _weekdaySlots = List<GymTimingSlot>.from(parsed.weekdaySlots);
    _sundayOpen = parsed.sundayOpen;
    _sundaySlots = List<GymTimingSlot>.from(parsed.sundaySlots);
  }

  void _emitChange() {
    widget.onChanged(
      GymTimingsSelector.formatSchedule(
        weekdaySlots: _weekdaySlots,
        sundayOpen: _sundayOpen,
        sundaySlots: _sundaySlots,
      ),
    );
  }

  Future<void> _pickSlotTime({
    required bool isSunday,
    required int index,
    required bool isStart,
  }) async {
    HapticFeedback.selectionClick();
    final list = isSunday ? _sundaySlots : _weekdaySlots;
    if (index < 0 || index >= list.length) return;
    final slot = list[index];
    final initial = isStart ? slot.start : slot.end;
    final picked = await _showCleanTimePickerSheet(
      context,
      initialTime: initial,
      title: isStart ? 'Opening Time' : 'Closing Time',
      mustBeAfter: isStart ? null : slot.start,
      mustBeBefore: isStart ? const TimeOfDay(hour: 23, minute: 55) : null,
    );
    if (picked == null || !mounted) return;
    if (!isStart && _timeToMinutes(picked) <= _timeToMinutes(slot.start)) {
      return;
    }
    setState(() {
      if (isStart) {
        final pickedMins = _timeToMinutes(picked);
        final endMins = _timeToMinutes(slot.end);
        final adjustedEnd = pickedMins >= endMins
            ? _minutesToTime((pickedMins + 60).clamp(0, 23 * 60 + 55))
            : slot.end;
        list[index] = GymTimingSlot(picked, adjustedEnd);
      } else {
        list[index] = GymTimingSlot(slot.start, picked);
      }
    });
    _emitChange();
  }

  void _addSlot({required bool isSunday}) {
    HapticFeedback.selectionClick();
    setState(() {
      if (isSunday) {
        if (_sundaySlots.length >= 3) return;
        _sundayOpen = true;
        _sundaySlots.add(
          _sundaySlots.isEmpty
              ? GymTimingsSelector.defaultSundaySlot
              : GymTimingsSelector.extraSundaySlot,
        );
      } else {
        if (_weekdaySlots.length >= 4) return;
        _weekdaySlots.add(GymTimingsSelector.extraEveningSlot);
      }
    });
    _emitChange();
  }

  void _removeSlot({required bool isSunday, required int index}) {
    HapticFeedback.selectionClick();
    setState(() {
      final list = isSunday ? _sundaySlots : _weekdaySlots;
      if (list.length <= 1 || index < 0 || index >= list.length) return;
      list.removeAt(index);
    });
    _emitChange();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final formattedPreview = GymTimingsSelector.formatSchedule(
      weekdaySlots: _weekdaySlots,
      sundayOpen: _sundayOpen,
      sundaySlots: _sundaySlots,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Gym Timings',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 7),

        // Weekdays (Mon – Sat) Card
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: p.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Mon – Sat (Weekdays)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (_weekdaySlots.length < 4)
                    InkWell(
                      key: ValueKey('${widget.keyPrefix}_weekday_add_slot'),
                      onTap: () => _addSlot(isSunday: false),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF6E5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          '+ Add Slot',
                          style: TextStyle(
                            color: p.gold,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _weekdaySlots.length; i++) ...[
                if (i > 0) const SizedBox(height: 7),
                _SlotRow(
                  p: p,
                  slot: _weekdaySlots[i],
                  showSlotLabel: _weekdaySlots.length > 1,
                  slotIndex: i,
                  canRemove: _weekdaySlots.length > 1,
                  startKey: ValueKey('${widget.keyPrefix}_weekday_${i}_start'),
                  endKey: ValueKey('${widget.keyPrefix}_weekday_${i}_end'),
                  removeKey:
                      ValueKey('${widget.keyPrefix}_weekday_${i}_remove'),
                  onTapStart: () =>
                      _pickSlotTime(isSunday: false, index: i, isStart: true),
                  onTapEnd: () =>
                      _pickSlotTime(isSunday: false, index: i, isStart: false),
                  onRemove: () => _removeSlot(isSunday: false, index: i),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Sunday Card
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: p.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sunday',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  _SundayStatusChip(
                    chipKey: ValueKey('${widget.keyPrefix}_sunday_open'),
                    label: 'Open',
                    selected: _sundayOpen,
                    activeColor: p.gold,
                    p: p,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (_sundayOpen) return;
                      setState(() {
                        _sundayOpen = true;
                        if (_sundaySlots.isEmpty) {
                          _sundaySlots = [GymTimingsSelector.defaultSundaySlot];
                        }
                      });
                      _emitChange();
                    },
                  ),
                  const SizedBox(width: 6),
                  _SundayStatusChip(
                    chipKey: ValueKey('${widget.keyPrefix}_sunday_closed'),
                    label: 'Closed',
                    selected: !_sundayOpen,
                    activeColor: p.danger,
                    p: p,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (!_sundayOpen) return;
                      setState(() => _sundayOpen = false);
                      _emitChange();
                    },
                  ),
                ],
              ),
              if (!_sundayOpen) ...[
                const SizedBox(height: 6),
                Text(
                  'Gym closed on Sundays',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ] else ...[
                const SizedBox(height: 8),
                for (var i = 0; i < _sundaySlots.length; i++) ...[
                  if (i > 0) const SizedBox(height: 7),
                  _SlotRow(
                    p: p,
                    slot: _sundaySlots[i],
                    showSlotLabel: _sundaySlots.length > 1,
                    slotIndex: i,
                    canRemove: _sundaySlots.length > 1,
                    startKey: ValueKey('${widget.keyPrefix}_sunday_${i}_start'),
                    endKey: ValueKey('${widget.keyPrefix}_sunday_${i}_end'),
                    removeKey:
                        ValueKey('${widget.keyPrefix}_sunday_${i}_remove'),
                    onTapStart: () =>
                        _pickSlotTime(isSunday: true, index: i, isStart: true),
                    onTapEnd: () =>
                        _pickSlotTime(isSunday: true, index: i, isStart: false),
                    onRemove: () => _removeSlot(isSunday: true, index: i),
                  ),
                ],
                if (_sundaySlots.length < 3) ...[
                  const SizedBox(height: 7),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      key: ValueKey('${widget.keyPrefix}_sunday_add_slot'),
                      onTap: () => _addSlot(isSunday: true),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF6E5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: p.gold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          '+ Add Slot',
                          style: TextStyle(
                            color: p.gold,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1.5),
              child: Icon(Icons.schedule_rounded, size: 13, color: p.gold),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                formattedPreview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SlotRow extends StatelessWidget {
  final AppPalette p;
  final GymTimingSlot slot;
  final bool showSlotLabel;
  final int slotIndex;
  final bool canRemove;
  final Key startKey;
  final Key endKey;
  final Key removeKey;
  final VoidCallback onTapStart;
  final VoidCallback onTapEnd;
  final VoidCallback onRemove;

  const _SlotRow({
    required this.p,
    required this.slot,
    required this.showSlotLabel,
    required this.slotIndex,
    required this.canRemove,
    required this.startKey,
    required this.endKey,
    required this.removeKey,
    required this.onTapStart,
    required this.onTapEnd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showSlotLabel) ...[
          Text(
            'Slot ${slotIndex + 1}',
            style: TextStyle(
              color: p.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: _TimePill(
            pillKey: startKey,
            label: GymTimingSlot.formatTime(slot.start),
            p: p,
            onTap: onTapStart,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            'to',
            style: TextStyle(
              color: p.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: _TimePill(
            pillKey: endKey,
            label: GymTimingSlot.formatTime(slot.end),
            p: p,
            onTap: onTapEnd,
          ),
        ),
        if (canRemove) ...[
          const SizedBox(width: 4),
          InkWell(
            key: removeKey,
            onTap: onRemove,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: p.textMuted,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TimePill extends StatelessWidget {
  final Key pillKey;
  final String label;
  final AppPalette p;
  final VoidCallback onTap;

  const _TimePill({
    required this.pillKey,
    required this.label,
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: pillKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: p.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _SundayStatusChip extends StatelessWidget {
  final Key chipKey;
  final String label;
  final bool selected;
  final Color activeColor;
  final AppPalette p;
  final VoidCallback onTap;

  const _SundayStatusChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: chipKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: selected ? activeColor.withValues(alpha: 0.12) : p.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? activeColor : p.border,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? activeColor : p.textSecondary,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

int _timeToMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

TimeOfDay _minutesToTime(int mins) =>
    TimeOfDay(hour: mins ~/ 60, minute: mins % 60);

Future<TimeOfDay?> _showCleanTimePickerSheet(
  BuildContext context, {
  required TimeOfDay initialTime,
  required String title,
  TimeOfDay? mustBeAfter,
  TimeOfDay? mustBeBefore,
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _CleanTimePickerSheet(
      initialTime: initialTime,
      title: title,
      mustBeAfter: mustBeAfter,
      mustBeBefore: mustBeBefore,
    ),
  );
}

class _CleanTimePickerSheet extends StatefulWidget {
  final TimeOfDay initialTime;
  final String title;
  final TimeOfDay? mustBeAfter;
  final TimeOfDay? mustBeBefore;

  const _CleanTimePickerSheet({
    required this.initialTime,
    required this.title,
    this.mustBeAfter,
    this.mustBeBefore,
  });

  @override
  State<_CleanTimePickerSheet> createState() => _CleanTimePickerSheetState();
}

class _CleanTimePickerSheetState extends State<_CleanTimePickerSheet> {
  static const List<int> _hours12 = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
  static const List<int> _minutes5 = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55];

  late final FixedExtentScrollController _hourCtrl;
  late final FixedExtentScrollController _minuteCtrl;
  late int _hour12;
  late int _minute;
  late bool _isPm;

  @override
  void initState() {
    super.initState();
    final periodHour = widget.initialTime.hourOfPeriod == 0
        ? 12
        : widget.initialTime.hourOfPeriod;
    final hourIdx = _hours12.indexOf(periodHour).clamp(0, 11);
    final minIdx = (widget.initialTime.minute / 5).round() % _minutes5.length;

    _hour12 = _hours12[hourIdx];
    _minute = _minutes5[minIdx];
    _isPm = widget.initialTime.period == DayPeriod.pm;

    _hourCtrl = FixedExtentScrollController(initialItem: hourIdx);
    _minuteCtrl = FixedExtentScrollController(initialItem: minIdx);
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    super.dispose();
  }

  TimeOfDay get _currentTime {
    final hour24 = _isPm
        ? (_hour12 == 12 ? 12 : _hour12 + 12)
        : (_hour12 == 12 ? 0 : _hour12);
    return TimeOfDay(hour: hour24, minute: _minute);
  }

  String? _validateSelection(TimeOfDay candidate) {
    final mins = _timeToMinutes(candidate);
    if (widget.mustBeAfter != null && mins <= _timeToMinutes(widget.mustBeAfter!)) {
      return 'Closing time must be after ${GymTimingSlot.formatTime(widget.mustBeAfter!)}';
    }
    if (widget.mustBeBefore != null && mins >= _timeToMinutes(widget.mustBeBefore!)) {
      return 'Opening time must be before ${GymTimingSlot.formatTime(widget.mustBeBefore!)}';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    const p = AppPalette.light;
    final candidate = _currentTime;
    final formatted = GymTimingSlot.formatTime(candidate);
    final validationError = _validateSelection(candidate);
    final isInvalid = validationError != null;

    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: p.border)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isInvalid
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFFFF6E5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (isInvalid ? p.danger : p.gold)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    formatted,
                    style: TextStyle(
                      color: isInvalid ? p.danger : p.gold,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 168,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF6E5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: p.gold.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 68,
                        child: ListWheelScrollView.useDelegate(
                          controller: _hourCtrl,
                          itemExtent: 44,
                          perspective: 0.003,
                          diameterRatio: 1.5,
                          physics: const FixedExtentScrollPhysics(),
                          onSelectedItemChanged: (idx) {
                            final norm = ((idx % 12) + 12) % 12;
                            setState(() => _hour12 = _hours12[norm]);
                          },
                          childDelegate: ListWheelChildLoopingListDelegate(
                            children: [
                              for (final h in _hours12)
                                Center(
                                  child: Text(
                                    h.toString(),
                                    style: TextStyle(
                                      color: h == _hour12
                                          ? p.textPrimary
                                          : p.textMuted,
                                      fontSize: h == _hour12 ? 22 : 17,
                                      fontWeight: h == _hour12
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          ':',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 68,
                        child: ListWheelScrollView.useDelegate(
                          controller: _minuteCtrl,
                          itemExtent: 44,
                          perspective: 0.003,
                          diameterRatio: 1.5,
                          physics: const FixedExtentScrollPhysics(),
                          onSelectedItemChanged: (idx) {
                            final norm = ((idx % 12) + 12) % 12;
                            setState(() => _minute = _minutes5[norm]);
                          },
                          childDelegate: ListWheelChildLoopingListDelegate(
                            children: [
                              for (final m in _minutes5)
                                Center(
                                  child: Text(
                                    m.toString().padLeft(2, '0'),
                                    style: TextStyle(
                                      color: m == _minute
                                          ? p.textPrimary
                                          : p.textMuted,
                                      fontSize: m == _minute ? 22 : 17,
                                      fontWeight: m == _minute
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _PeriodToggleButton(
                            buttonKey: const ValueKey('time_picker_am'),
                            label: 'AM',
                            selected: !_isPm,
                            p: p,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _isPm = false);
                            },
                          ),
                          const SizedBox(height: 8),
                          _PeriodToggleButton(
                            buttonKey: const ValueKey('time_picker_pm'),
                            label: 'PM',
                            selected: _isPm,
                            p: p,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _isPm = true);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (validationError != null) ...[
              Row(
                key: const ValueKey('time_picker_error'),
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 15,
                    color: p.danger,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      validationError,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                key: const ValueKey('time_picker_set_btn'),
                onPressed: isInvalid
                    ? null
                    : () => Navigator.of(context).pop(candidate),
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.goldButton,
                  foregroundColor: p.onAccent,
                  disabledBackgroundColor: p.border,
                  disabledForegroundColor: p.textMuted,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'SET TIME',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodToggleButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool selected;
  final AppPalette p;
  final VoidCallback onTap;

  const _PeriodToggleButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.p,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 58,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF6E5) : p.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? p.gold : p.border,
            width: selected ? 2.0 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? p.gold : p.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}
