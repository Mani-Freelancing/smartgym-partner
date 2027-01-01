import 'package:equatable/equatable.dart';

/// Canonical gender categories with respectful labels and salutations.
enum MemberGender {
  male(
    value: 'Male',
    label: 'Male',
    honorific: 'Mr.',
    respectfulAddress: 'Sir',
  ),
  female(
    value: 'Female',
    label: 'Female',
    honorific: 'Ms.',
    respectfulAddress: "Ma'am",
  ),
  transgender(
    value: 'Transgender',
    label: 'Transgender',
    honorific: 'Mx.',
    respectfulAddress: 'Mx.',
  );

  final String value;
  final String label;
  final String honorific;
  final String respectfulAddress;

  const MemberGender({
    required this.value,
    required this.label,
    required this.honorific,
    required this.respectfulAddress,
  });

  /// Normalizes stored or user-entered gender strings into [MemberGender].
  static MemberGender? fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) return null;
    if (normalized == 'male' ||
        normalized == 'm' ||
        normalized == 'mr' ||
        normalized == 'mr.') {
      return MemberGender.male;
    }
    if (normalized == 'female' ||
        normalized == 'f' ||
        normalized == 'ms' ||
        normalized == 'ms.' ||
        normalized == 'mrs' ||
        normalized == 'mrs.') {
      return MemberGender.female;
    }
    if (normalized == 'transgender' ||
        normalized == 'trans' ||
        normalized == 'tg' ||
        normalized == 'mx' ||
        normalized == 'mx.') {
      return MemberGender.transgender;
    }
    return null;
  }
}

class GymMember extends Equatable {
  static final _existingHonorificPattern = RegExp(
    r'^(mr|mrs|ms|miss|mx|dr)\.?\s+',
    caseSensitive: false,
  );

  static final RegExp _datedFloorPrefix = RegExp(
    r'^(\d{4}-\d{2}-\d{2})\s*•\s*(.+)$',
  );

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _dateKeyFor(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Formats [dt] as `11:24 AM`.
  static String formatClockTime(DateTime dt) {
    final hour24 = dt.hour;
    final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    final hh = hour12.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';
    return '$hh:$mm $period';
  }

  /// Formats [dt] as `28 Nov 2026`.
  static String formatDateLabel(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')} ${_monthNames[dt.month - 1]} ${dt.year}';

  /// Capitalizes the first letter of every word in [raw]
  /// (e.g. `"rahul sharma"` -> `"Rahul Sharma"`, `"mani"` -> `"Mani"`).
  static String capitalizeName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .split(RegExp(r'\s+'))
        .map((w) {
          if (w.isEmpty) return w;
          if (w.length == 1) return w.toUpperCase();
          return '${w[0].toUpperCase()}${w.substring(1)}';
        })
        .join(' ');
  }

  /// Formats [dt] as `28 Nov 2026, 11:24 AM` (21 chars, within Firestore's 40-char limit).
  static String formatDateTimeLabel(DateTime dt) =>
      '${formatDateLabel(dt)}, ${formatClockTime(dt)}';

  /// Parses an explicit calendar date (`28 Dec 2026`, `28 Nov 2026, 11:24 AM`,
  /// `2026-12-28`, or `28/12/2026`) into a UTC midnight [DateTime] for exact
  /// calendar-day math without DST drift.
  static DateTime? tryParseCalendarDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    final named = RegExp(
      r'^(\d{1,2})\s+([A-Za-z]{3,})\s+(\d{4})(?:[\s,•].*)?$',
    ).firstMatch(s);
    if (named != null) {
      final d = int.tryParse(named.group(1)!);
      final mon = named.group(2)!.substring(0, 3).toLowerCase();
      final y = int.tryParse(named.group(3)!);
      final mIdx = _monthNames.indexWhere((m) => m.toLowerCase() == mon);
      if (d != null && y != null && mIdx != -1 && d >= 1 && d <= 31) {
        return DateTime.utc(y, mIdx + 1, d);
      }
    }

    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (iso != null) {
      final y = int.tryParse(iso.group(1)!);
      final m = int.tryParse(iso.group(2)!);
      final d = int.tryParse(iso.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }

    final slash = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:[\s,•].*)?$',
    ).firstMatch(s);
    if (slash != null) {
      final d = int.tryParse(slash.group(1)!);
      final m = int.tryParse(slash.group(2)!);
      final y = int.tryParse(slash.group(3)!);
      if (y != null &&
          m != null &&
          d != null &&
          m >= 1 &&
          m <= 12 &&
          d >= 1 &&
          d <= 31) {
        return DateTime.utc(y, m, d);
      }
    }

    return null;
  }

  /// Dynamically computes live remaining days relative to [now] (defaults to
  /// `DateTime.now()`), using [expiryDate] when available or subtracting elapsed
  /// days since [joinedDate] / [recordCreatedAt] from [storedDaysLeft].
  static int computeDynamicDaysLeft({
    required String expiryDate,
    required String joinedDate,
    required int storedDaysLeft,
    DateTime? recordCreatedAt,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final todayUtc = DateTime.utc(current.year, current.month, current.day);

    final expiryUtc = tryParseCalendarDate(expiryDate);
    if (expiryUtc != null) {
      return expiryUtc.difference(todayUtc).inDays.clamp(-3650, 3650);
    }

    final joinedUtc = tryParseCalendarDate(joinedDate) ??
        (recordCreatedAt != null
            ? DateTime.utc(
                recordCreatedAt.year,
                recordCreatedAt.month,
                recordCreatedAt.day,
              )
            : null);
    if (joinedUtc != null) {
      final elapsedDays = todayUtc.difference(joinedUtc).inDays;
      if (elapsedDays > 0) {
        return (storedDaysLeft - elapsedDays).clamp(-3650, 3650);
      }
    }

    return storedDaysLeft;
  }

  static (int, int)? _tryParseClock12h(String raw) {
    final m = RegExp(
      r'(\d{1,2}):(\d{2})\s*(AM|PM)',
      caseSensitive: false,
    ).firstMatch(raw);
    if (m == null) return null;
    final h12 = int.tryParse(m.group(1)!);
    final min = int.tryParse(m.group(2)!);
    final period = m.group(3)!.toUpperCase();
    if (h12 == null || min == null || h12 < 1 || h12 > 12 || min > 59) {
      return null;
    }
    var h24 = h12 % 12;
    if (period == 'PM') h24 += 12;
    return (h24, min);
  }

  static int? _extractEpochMsFromId(String rawId) {
    final match = RegExp(r'_(\d{10,15})(?:_\d+)?$').firstMatch(rawId.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Parses [joinedDate] (including optional `hh:mm AM/PM` clock time and
  /// sub-minute epoch tie-breaking from [id]) into epoch milliseconds so
  /// members can be sorted newest-joined first.
  int? joinedTimestampMs([DateTime? now]) {
    final current = now ?? DateTime.now();
    final s = joinedDate.trim();
    final lower = s.toLowerCase();
    final clock = _tryParseClock12h(s);
    final hh = clock?.$1 ?? 0;
    final mm = clock?.$2 ?? 0;
    final idEpoch = _extractEpochMsFromId(id);

    DateTime? parsedLocal;

    if (lower.startsWith('today') ||
        lower == 'just now' ||
        lower == 'converted today') {
      parsedLocal = DateTime(current.year, current.month, current.day, hh, mm);
    } else if (lower.startsWith('yesterday')) {
      final yest = DateTime(
        current.year,
        current.month,
        current.day,
      ).subtract(const Duration(days: 1));
      parsedLocal = DateTime(yest.year, yest.month, yest.day, hh, mm);
    } else {
      final fullCal = tryParseCalendarDate(s);
      if (fullCal != null) {
        parsedLocal = DateTime(fullCal.year, fullCal.month, fullCal.day, hh, mm);
      } else {
        // Short date without year (e.g. `01 Nov`)
        final shortNamed = RegExp(
          r'^(\d{1,2})\s+([A-Za-z]{3,})(?:[\s,•].*)?$',
        ).firstMatch(s);
        if (shortNamed != null) {
          final d = int.tryParse(shortNamed.group(1)!);
          final mon = shortNamed.group(2)!.substring(0, 3).toLowerCase();
          final mIdx = _monthNames.indexWhere((m) => m.toLowerCase() == mon);
          if (d != null && mIdx != -1 && d >= 1 && d <= 31) {
            var candidate = DateTime(current.year, mIdx + 1, d, hh, mm);
            if (candidate.isAfter(current.add(const Duration(days: 14)))) {
              candidate = DateTime(current.year - 1, mIdx + 1, d, hh, mm);
            }
            parsedLocal = candidate;
          }
        }
      }
    }

    if (parsedLocal != null) {
      final parsedMs = parsedLocal.millisecondsSinceEpoch;
      // If member ID embeds exact creation milliseconds within the same minute,
      // prefer idEpoch for sub-minute precision.
      if (idEpoch != null && (idEpoch - parsedMs).abs() < 60000) {
        return idEpoch;
      }
      return parsedMs;
    }

    return idEpoch;
  }

  /// Stable sort ordering members from **most recently joined/paid** (newest
  /// date & clock time first) down to oldest.
  static List<GymMember> sortNewestJoinedFirst(
    List<GymMember> list, {
    DateTime? now,
  }) {
    if (list.length <= 1) return List<GymMember>.from(list);
    final current = now ?? DateTime.now();
    final indexed = List.generate(
      list.length,
      (i) => (
        member: list[i],
        index: i,
        ts: list[i].joinedTimestampMs(current),
        idEpoch: _extractEpochMsFromId(list[i].id),
      ),
    );
    indexed.sort((a, b) {
      final aTs = a.ts;
      final bTs = b.ts;
      if (aTs != null && bTs != null && aTs != bTs) {
        return bTs.compareTo(aTs);
      }
      if (aTs != null && bTs == null) return -1;
      if (aTs == null && bTs != null) return 1;
      if (a.idEpoch != null && b.idEpoch != null && a.idEpoch != b.idEpoch) {
        return b.idEpoch!.compareTo(a.idEpoch!);
      }
      return a.index.compareTo(b.index);
    });
    return indexed.map((e) => e.member).toList();
  }

  final String id;
  final String name;
  final String gender;
  final String phone;
  final String planTitle;
  final int feePaid;
  final int ptFeePaid;
  final int dueAmount;
  final String joinedDate;
  final String expiryDate;
  final int daysLeft;
  final String? assignedTrainer;
  final bool isPtClient;
  final String addedByTrainer;
  final double currentWeightKg;
  final String paymentMode;
  final String paymentReference;
  final String paymentProofBase64;
  final bool isInFloor;
  final String floorCheckInTime;
  final int totalVisits;

  const GymMember({
    required this.id,
    required this.name,
    this.gender = '',
    required this.phone,
    required this.planTitle,
    required this.feePaid,
    this.ptFeePaid = 0,
    this.dueAmount = 0,
    required this.joinedDate,
    required this.expiryDate,
    required this.daysLeft,
    this.assignedTrainer,
    required this.isPtClient,
    required this.addedByTrainer,
    this.currentWeightKg = 74.0,
    this.paymentMode = 'Cash',
    this.paymentReference = '',
    this.paymentProofBase64 = '',
    this.isInFloor = false,
    this.floorCheckInTime = '',
    this.totalVisits = 0,
  });

  bool get isExpired => daysLeft <= 0;
  bool get isExpiringSoon => daysLeft > 0 && daysLeft <= 5;
  bool get hasDue => dueAmount > 0;

  /// Returns a copy with [daysLeft] recomputed dynamically against [now].
  GymMember withLiveDaysLeft([DateTime? now]) {
    final live = computeDynamicDaysLeft(
      expiryDate: expiryDate,
      joinedDate: joinedDate,
      storedDaysLeft: daysLeft,
      now: now,
    );
    return live == daysLeft ? this : copyWith(daysLeft: live);
  }

  /// Human-readable check-in time (e.g. `06:30 AM`) without `YYYY-MM-DD • `.
  String get displayFloorCheckInTime {
    final raw = floorCheckInTime.trim();
    if (raw.isEmpty) return '';
    final match = _datedFloorPrefix.firstMatch(raw);
    return match != null ? match.group(2)!.trim() : raw;
  }

  /// True when this member is checked in on the gym floor for [now]'s date.
  bool isInFloorToday([DateTime? now]) {
    if (!isInFloor) return false;
    final raw = floorCheckInTime.trim();
    final match = _datedFloorPrefix.firstMatch(raw);
    if (match != null) {
      return match.group(1) == _dateKeyFor(now ?? DateTime.now());
    }
    return true;
  }

  MemberGender? get memberGender => MemberGender.fromString(gender);
  String get genderLabel => memberGender?.label ?? '';
  String get honorific => memberGender?.honorific ?? '';

  /// Member's name with the first letter of every word capitalized.
  String get displayName => capitalizeName(name);

  /// Returns the member's capitalized name prefixed with a respectful honorific when known.
  String get respectfulName {
    final formatted = displayName;
    if (formatted.isEmpty) return '';
    if (honorific.isEmpty || _existingHonorificPattern.hasMatch(formatted)) {
      return formatted;
    }
    return '$honorific $formatted';
  }

  GymMember copyWith({
    String? name,
    String? gender,
    String? phone,
    String? planTitle,
    int? feePaid,
    int? ptFeePaid,
    int? dueAmount,
    String? joinedDate,
    String? expiryDate,
    int? daysLeft,
    String? assignedTrainer,
    bool clearAssignedTrainer = false,
    bool? isPtClient,
    double? currentWeightKg,
    String? paymentMode,
    String? paymentReference,
    String? paymentProofBase64,
    bool? isInFloor,
    String? floorCheckInTime,
    int? totalVisits,
  }) {
    return GymMember(
      id: id,
      name: name ?? this.name,
      gender: gender ?? this.gender,
      phone: phone ?? this.phone,
      planTitle: planTitle ?? this.planTitle,
      feePaid: feePaid ?? this.feePaid,
      ptFeePaid: ptFeePaid ?? this.ptFeePaid,
      dueAmount: dueAmount ?? this.dueAmount,
      joinedDate: joinedDate ?? this.joinedDate,
      expiryDate: expiryDate ?? this.expiryDate,
      daysLeft: daysLeft ?? this.daysLeft,
      assignedTrainer: clearAssignedTrainer
          ? null
          : (assignedTrainer ?? this.assignedTrainer),
      isPtClient: isPtClient ?? this.isPtClient,
      addedByTrainer: addedByTrainer,
      currentWeightKg: currentWeightKg ?? this.currentWeightKg,
      paymentMode: paymentMode ?? this.paymentMode,
      paymentReference: paymentReference ?? this.paymentReference,
      paymentProofBase64: paymentProofBase64 ?? this.paymentProofBase64,
      isInFloor: isInFloor ?? this.isInFloor,
      floorCheckInTime: floorCheckInTime ?? this.floorCheckInTime,
      totalVisits: totalVisits ?? this.totalVisits,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        gender,
        phone,
        planTitle,
        feePaid,
        ptFeePaid,
        dueAmount,
        joinedDate,
        expiryDate,
        daysLeft,
        assignedTrainer,
        isPtClient,
        addedByTrainer,
        currentWeightKg,
        paymentMode,
        paymentReference,
        paymentProofBase64,
        isInFloor,
        floorCheckInTime,
        totalVisits,
      ];
}
