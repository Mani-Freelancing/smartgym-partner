import 'package:equatable/equatable.dart';

/// Owner-posted gym offer, poster banner, holiday notice, or event update
/// displayed in the Customer App (max [maxActivePosts] active per gym).
class GymAnnouncement extends Equatable {
  static const int maxActivePosts = 5;

  static const List<String> defaultTags = [
    'Offer',
    'Notice',
    'Event',
    'Update',
  ];

  final String id;
  final String tag;
  final String title;
  final String message;
  final String imageBase64;
  final int createdAtMs;
  /// `0` means live immediately; otherwise epoch ms when the post starts showing.
  final int startsAtMs;
  /// `0` means no expiry; otherwise epoch ms after which it hides in Customer App.
  final int expiresAtMs;

  const GymAnnouncement({
    required this.id,
    this.tag = 'Offer',
    this.title = '',
    this.message = '',
    this.imageBase64 = '',
    required this.createdAtMs,
    this.startsAtMs = 0,
    this.expiresAtMs = 0,
  });

  bool get hasImage => imageBase64.trim().isNotEmpty;
  bool get hasStartDate => startsAtMs > 0;
  bool get hasExpiry => expiresAtMs > 0;

  bool isUpcomingAt(DateTime now) =>
      hasStartDate && now.millisecondsSinceEpoch < startsAtMs;

  bool get isUpcoming => isUpcomingAt(DateTime.now());

  bool isExpiredAt(DateTime now) =>
      hasExpiry && now.millisecondsSinceEpoch > expiresAtMs;

  bool get isExpired => isExpiredAt(DateTime.now());
  bool isActiveAt(DateTime now) => !isUpcomingAt(now) && !isExpiredAt(now);
  bool get isActive => isActiveAt(DateTime.now());

  static String _shortDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  String expiryLabel([DateTime? now]) {
    final ref = now ?? DateTime.now();
    if (isUpcomingAt(ref)) {
      final start = DateTime.fromMillisecondsSinceEpoch(startsAtMs);
      return 'Starts ${_shortDate(start)}';
    }
    if (!hasExpiry) return 'No expiry';
    final diffMs = expiresAtMs - ref.millisecondsSinceEpoch;
    if (diffMs <= 0) return 'Expired';
    final days = (diffMs / Duration.millisecondsPerDay).ceil();
    if (days <= 1) return 'Ends today';
    return 'Ends in ${days}d';
  }

  GymAnnouncement copyWith({
    String? id,
    String? tag,
    String? title,
    String? message,
    String? imageBase64,
    int? createdAtMs,
    int? startsAtMs,
    int? expiresAtMs,
  }) {
    return GymAnnouncement(
      id: id ?? this.id,
      tag: tag ?? this.tag,
      title: title ?? this.title,
      message: message ?? this.message,
      imageBase64: imageBase64 ?? this.imageBase64,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      startsAtMs: startsAtMs ?? this.startsAtMs,
      expiresAtMs: expiresAtMs ?? this.expiresAtMs,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id.trim(),
        'tag': tag.trim(),
        'title': title.trim(),
        'message': message.trim(),
        if (imageBase64.trim().isNotEmpty) 'imageBase64': imageBase64.trim(),
        'createdAtMs': createdAtMs,
        if (startsAtMs > 0) 'startsAtMs': startsAtMs,
        'expiresAtMs': expiresAtMs,
      };

  static GymAnnouncement fromMap(String docId, Map<String, dynamic> d) {
    return GymAnnouncement(
      id: (d['id'] ?? docId).toString().trim(),
      tag: (d['tag'] ?? 'Offer').toString().trim(),
      title: (d['title'] ?? '').toString().trim(),
      message: (d['message'] ?? '').toString().trim(),
      imageBase64: (d['imageBase64'] ?? '').toString().trim(),
      createdAtMs: (d['createdAtMs'] as num?)?.toInt() ?? 0,
      startsAtMs: (d['startsAtMs'] as num?)?.toInt() ?? 0,
      expiresAtMs: (d['expiresAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        id,
        tag,
        title,
        message,
        imageBase64,
        createdAtMs,
        startsAtMs,
        expiresAtMs,
      ];
}
