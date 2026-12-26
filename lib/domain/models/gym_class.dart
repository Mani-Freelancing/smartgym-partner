import 'package:equatable/equatable.dart';

/// A single member's booking/enrollment inside a [GymClass], including optional
/// payment proof uploaded by the Owner or Trainer so the member sees their
/// confirmed receipt in the Customer App.
class ClassEnrollment extends Equatable {
  final String memberId;
  final String memberName;
  final String memberPhone;
  /// `'confirmed'` or `'pending'` (awaiting Cash/UPI confirmation for paid classes).
  final String status;
  final int paidAmountInr;
  /// `'Included'`, `'UPI'`, or `'Cash'`.
  final String paymentMode;
  final String paymentProofBase64;
  final int enrolledAtMs;

  const ClassEnrollment({
    required this.memberId,
    required this.memberName,
    this.memberPhone = '',
    this.status = 'confirmed',
    this.paidAmountInr = 0,
    this.paymentMode = 'Included',
    this.paymentProofBase64 = '',
    required this.enrolledAtMs,
  });

  bool get isConfirmed => status == 'confirmed';
  bool get isPending => status != 'confirmed';
  bool get hasPaymentProof => paymentProofBase64.trim().isNotEmpty;

  ClassEnrollment copyWith({
    String? memberId,
    String? memberName,
    String? memberPhone,
    String? status,
    int? paidAmountInr,
    String? paymentMode,
    String? paymentProofBase64,
    int? enrolledAtMs,
  }) {
    return ClassEnrollment(
      memberId: memberId ?? this.memberId,
      memberName: memberName ?? this.memberName,
      memberPhone: memberPhone ?? this.memberPhone,
      status: status ?? this.status,
      paidAmountInr: paidAmountInr ?? this.paidAmountInr,
      paymentMode: paymentMode ?? this.paymentMode,
      paymentProofBase64: paymentProofBase64 ?? this.paymentProofBase64,
      enrolledAtMs: enrolledAtMs ?? this.enrolledAtMs,
    );
  }

  Map<String, dynamic> toMap() => {
        'memberId': memberId.trim(),
        'memberName': memberName.trim(),
        'memberPhone': memberPhone.trim(),
        'status': status.trim(),
        'paidAmountInr': paidAmountInr,
        'paymentMode': paymentMode.trim(),
        if (paymentProofBase64.trim().isNotEmpty)
          'paymentProofBase64': paymentProofBase64.trim(),
        'enrolledAtMs': enrolledAtMs,
      };

  static ClassEnrollment? fromDynamic(dynamic raw) {
    if (raw is! Map) return null;
    final memberId = (raw['memberId'] ?? '').toString().trim();
    final memberName = (raw['memberName'] ?? '').toString().trim();
    if (memberId.isEmpty && memberName.isEmpty) return null;
    return ClassEnrollment(
      memberId: memberId.isEmpty ? memberName : memberId,
      memberName: memberName.isEmpty ? 'Member' : memberName,
      memberPhone: (raw['memberPhone'] ?? '').toString().trim(),
      status: (raw['status'] ?? 'confirmed').toString().trim(),
      paidAmountInr: (raw['paidAmountInr'] as num?)?.toInt() ?? 0,
      paymentMode: (raw['paymentMode'] ?? 'Included').toString().trim(),
      paymentProofBase64: (raw['paymentProofBase64'] ?? '').toString().trim(),
      enrolledAtMs: (raw['enrolledAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        memberId,
        memberName,
        memberPhone,
        status,
        paidAmountInr,
        paymentMode,
        paymentProofBase64,
        enrolledAtMs,
      ];
}

/// Optional group class or workshop offered by a gym (e.g. Zumba, Yoga, HIIT,
/// Boxing, CrossFit, Spin, or a special weekend workshop).
class GymClass extends Equatable {
  static const List<String> defaultTopics = [
    'Zumba',
    'Yoga',
    'HIIT',
    'Boxing',
    'CrossFit',
    'Spin',
    'Pilates',
    'Workshop',
  ];

  static const List<String> weekDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  final String id;
  final String topic;
  final String title;
  final String coachName;
  final List<String> days;
  final String timeLabel;
  final int durationMinutes;
  final bool isPaid;
  final int priceInr;
  /// `'monthly'` or `'session'`.
  final String billingType;
  /// `0` means unlimited spots.
  final int maxSpots;
  final String notes;
  final List<ClassEnrollment> enrollments;

  const GymClass({
    required this.id,
    required this.topic,
    required this.title,
    this.coachName = '',
    this.days = const ['Mon', 'Wed', 'Fri'],
    this.timeLabel = '7:00 AM',
    this.durationMinutes = 45,
    this.isPaid = false,
    this.priceInr = 0,
    this.billingType = 'monthly',
    this.maxSpots = 0,
    this.notes = '',
    this.enrollments = const [],
  });

  int get confirmedCount => enrollments.where((e) => e.isConfirmed).length;
  int get pendingCount => enrollments.where((e) => e.isPending).length;
  int get totalBooked => enrollments.length;
  bool get hasSpotLimit => maxSpots > 0;
  bool get isFull => hasSpotLimit && totalBooked >= maxSpots;
  int get spotsRemaining =>
      hasSpotLimit ? (maxSpots - totalBooked).clamp(0, maxSpots) : 999;

  String get daysSummary {
    if (days.isEmpty) return 'Flexible';
    if (days.length == 7) return 'Daily';
    if (days.length == 6 && !days.contains('Sun')) return 'Mon–Sat';
    if (days.length == 5 && !days.contains('Sat') && !days.contains('Sun')) {
      return 'Mon–Fri';
    }
    return days.join(' · ');
  }

  String get priceSummary {
    if (!isPaid || priceInr <= 0) return 'Included';
    return billingType == 'session' ? '₹$priceInr/session' : '₹$priceInr/mo';
  }

  String get scheduleSummary {
    final parts = <String>[daysSummary];
    if (timeLabel.trim().isNotEmpty) parts.add(timeLabel.trim());
    if (durationMinutes > 0) parts.add('${durationMinutes}m');
    return parts.join(' · ');
  }

  bool runsOnWeekday(int dartWeekday) {
    if (days.isEmpty) return true;
    const map = <int, String>{
      DateTime.monday: 'Mon',
      DateTime.tuesday: 'Tue',
      DateTime.wednesday: 'Wed',
      DateTime.thursday: 'Thu',
      DateTime.friday: 'Fri',
      DateTime.saturday: 'Sat',
      DateTime.sunday: 'Sun',
    };
    final today = map[dartWeekday] ?? '';
    return days.any((d) => d.trim().toLowerCase() == today.toLowerCase());
  }

  GymClass copyWith({
    String? id,
    String? topic,
    String? title,
    String? coachName,
    List<String>? days,
    String? timeLabel,
    int? durationMinutes,
    bool? isPaid,
    int? priceInr,
    String? billingType,
    int? maxSpots,
    String? notes,
    List<ClassEnrollment>? enrollments,
  }) {
    return GymClass(
      id: id ?? this.id,
      topic: topic ?? this.topic,
      title: title ?? this.title,
      coachName: coachName ?? this.coachName,
      days: days ?? this.days,
      timeLabel: timeLabel ?? this.timeLabel,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      isPaid: isPaid ?? this.isPaid,
      priceInr: priceInr ?? this.priceInr,
      billingType: billingType ?? this.billingType,
      maxSpots: maxSpots ?? this.maxSpots,
      notes: notes ?? this.notes,
      enrollments: enrollments ?? this.enrollments,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id.trim(),
        'topic': topic.trim(),
        'title': title.trim(),
        'coachName': coachName.trim(),
        'days': days.map((d) => d.trim()).where((d) => d.isNotEmpty).toList(),
        'timeLabel': timeLabel.trim(),
        'durationMinutes': durationMinutes,
        'isPaid': isPaid,
        'priceInr': isPaid ? priceInr : 0,
        'billingType': billingType.trim(),
        'maxSpots': maxSpots,
        'notes': notes.trim(),
        'enrollments': enrollments.map((e) => e.toMap()).toList(),
      };

  static GymClass fromMap(String docId, Map<String, dynamic> d) {
    final rawDays = d['days'];
    final parsedDays = rawDays is List
        ? rawDays
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];
    final rawEnroll = d['enrollments'];
    final parsedEnrollments = rawEnroll is List
        ? rawEnroll
            .map(ClassEnrollment.fromDynamic)
            .whereType<ClassEnrollment>()
            .toList()
        : const <ClassEnrollment>[];

    return GymClass(
      id: (d['id'] ?? docId).toString().trim(),
      topic: (d['topic'] ?? 'Class').toString().trim(),
      title: (d['title'] ?? '').toString().trim(),
      coachName: (d['coachName'] ?? '').toString().trim(),
      days: parsedDays,
      timeLabel: (d['timeLabel'] ?? '').toString().trim(),
      durationMinutes: (d['durationMinutes'] as num?)?.toInt() ?? 45,
      isPaid: d['isPaid'] == true,
      priceInr: (d['priceInr'] as num?)?.toInt() ?? 0,
      billingType: (d['billingType'] ?? 'monthly').toString().trim(),
      maxSpots: (d['maxSpots'] as num?)?.toInt() ?? 0,
      notes: (d['notes'] ?? '').toString().trim(),
      enrollments: parsedEnrollments,
    );
  }

  @override
  List<Object?> get props => [
        id,
        topic,
        title,
        coachName,
        days,
        timeLabel,
        durationMinutes,
        isPaid,
        priceInr,
        billingType,
        maxSpots,
        notes,
        enrollments,
      ];
}
