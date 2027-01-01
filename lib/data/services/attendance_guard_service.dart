import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DailyCheckInRecord {
  final bool checkedInToday;
  final String timeLabel;
  final bool checkedOutToday;
  final String checkOutTimeLabel;
  final String dateKey;

  const DailyCheckInRecord({
    required this.checkedInToday,
    required this.timeLabel,
    this.checkedOutToday = false,
    this.checkOutTimeLabel = '',
    required this.dateKey,
  });
}

/// Enforces real-time gym attendance rules (once-per-day per member+gym,
/// persistent across app restarts, check-out decrement, plus gym hours).
class AttendanceGuardService {
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static String _todayKey() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _formatTime(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $ampm';
  }

  static String _storageKey(String gymId, String memberKey) {
    final safeGym = gymId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    final safeMember = memberKey.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    return 'smartgym_checkin_${safeGym}_${safeMember}_${_todayKey()}';
  }

  static String _checkoutKey(String gymId, String memberKey) {
    final safeGym = gymId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    final safeMember = memberKey.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    return 'smartgym_checkout_${safeGym}_${safeMember}_${_todayKey()}';
  }

  static int _toMinutes(int hour12, int min, String ampm) {
    var h = hour12 % 12;
    if (ampm.toUpperCase() == 'PM') h += 12;
    return h * 60 + min;
  }

  /// Checks whether [now] falls within the gym's configured [gymTimings]
  /// (e.g. "Mon–Sat: 5:30 AM–11:55 PM • Sun: 6:00 AM–12:00 PM" or "24/7").
  /// Falls back to 5:00 AM – 11:00 PM only when [gymTimings] has no parseable range.
  static bool isWithinGymHours({String? gymTimings, DateTime? now}) {
    final dt = now ?? DateTime.now();
    final raw = (gymTimings ?? '').trim();
    if (raw.isEmpty) {
      return dt.hour >= 5 && dt.hour < 23;
    }

    final lower = raw.toLowerCase();
    if (lower.contains('24/7') ||
        lower.contains('24 hours') ||
        lower.contains('24 hrs')) {
      return true;
    }

    final isSunday = dt.weekday == DateTime.sunday;
    final segments = raw
        .split(RegExp(r'[•|\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    String activeSegment = raw;
    if (segments.length > 1) {
      if (isSunday) {
        activeSegment = segments.firstWhere(
          (s) => RegExp(r'\bsun', caseSensitive: false).hasMatch(s),
          orElse: () => segments.first,
        );
      } else {
        activeSegment = segments.firstWhere(
          (s) =>
              RegExp(r'\b(mon|daily|weekday)', caseSensitive: false)
                  .hasMatch(s) ||
              !RegExp(r'\bsun', caseSensitive: false).hasMatch(s),
          orElse: () => segments.first,
        );
      }
    }

    if (activeSegment.toLowerCase().contains('closed')) {
      return false;
    }

    final rangePattern = RegExp(
      r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)\s*(?:[-–—]|to)\s*(\d{1,2})(?::(\d{2}))?\s*(AM|PM)',
      caseSensitive: false,
    );
    final matches = rangePattern.allMatches(activeSegment).toList();
    if (matches.isEmpty) {
      return dt.hour >= 5 && dt.hour < 23;
    }

    final nowMin = dt.hour * 60 + dt.minute;
    for (final m in matches) {
      final startH = int.parse(m.group(1)!);
      final startM = int.parse(m.group(2) ?? '0');
      final startMeridiem = m.group(3)!;
      final endH = int.parse(m.group(4)!);
      final endM = int.parse(m.group(5) ?? '0');
      final endMeridiem = m.group(6)!;

      final startMin = _toMinutes(startH, startM, startMeridiem);
      final endMin = _toMinutes(endH, endM, endMeridiem);

      if (startMin <= endMin) {
        if (nowMin >= startMin && nowMin <= endMin) return true;
      } else {
        // Overnight shift (e.g. 5:00 PM – 2:00 AM)
        if (nowMin >= startMin || nowMin <= endMin) return true;
      }
    }
    return false;
  }

  static Future<DailyCheckInRecord> getTodayStatus({
    required String gymId,
    required String memberKey,
  }) async {
    final today = _todayKey();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTime = prefs.getString(_storageKey(gymId, memberKey));
      final savedOut = prefs.getString(_checkoutKey(gymId, memberKey));
      if (savedTime != null && savedTime.isNotEmpty) {
        return DailyCheckInRecord(
          checkedInToday: true,
          timeLabel: savedTime,
          checkedOutToday: savedOut != null && savedOut.isNotEmpty,
          checkOutTimeLabel: savedOut ?? '',
          dateKey: today,
        );
      }
    } catch (_) {}
    return DailyCheckInRecord(
      checkedInToday: false,
      timeLabel: '',
      dateKey: today,
    );
  }

  static Future<DailyCheckInRecord> recordCheckInToday({
    required String gymId,
    required String memberKey,
  }) async {
    final now = DateTime.now();
    final today = _todayKey();
    final timeLabel = _formatTime(now);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey(gymId, memberKey), timeLabel);
    } catch (_) {}
    return DailyCheckInRecord(
      checkedInToday: true,
      timeLabel: timeLabel,
      dateKey: today,
    );
  }

  static Future<DailyCheckInRecord> recordCheckOutToday({
    required String gymId,
    required String memberKey,
  }) async {
    final now = DateTime.now();
    final today = _todayKey();
    final outTime = _formatTime(now);
    String inTime = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      inTime = prefs.getString(_storageKey(gymId, memberKey)) ?? '';
      await prefs.setString(_checkoutKey(gymId, memberKey), outTime);
    } catch (_) {}
    return DailyCheckInRecord(
      checkedInToday: true,
      timeLabel: inTime,
      checkedOutToday: true,
      checkOutTimeLabel: outTime,
      dateKey: today,
    );
  }

  /// Clears today's check-in & check-out state so a member/tester can re-scan freshly.
  static Future<void> clearTodayStatus({
    required String gymId,
    required String memberKey,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_storageKey(gymId, memberKey));
      await prefs.remove(_checkoutKey(gymId, memberKey));
    } catch (_) {}
    version.value++;
  }
}
