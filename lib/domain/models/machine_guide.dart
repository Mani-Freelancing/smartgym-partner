import 'package:equatable/equatable.dart';
import '../../core/config/app_config.dart';

/// A single exercise variation performed on a multi-purpose gym machine
/// (e.g. Rope Pushdown [Triceps] or Cable Curl [Biceps] on Cable Crossover).
class MachineExercise extends Equatable {
  final String name;
  final String muscle;
  final String mistakeTip;
  final String videoUrl;
  final String localVideoPath;

  const MachineExercise({
    required this.name,
    required this.muscle,
    required this.mistakeTip,
    this.videoUrl = '',
    this.localVideoPath = '',
  });

  bool get hasRemoteVideo =>
      videoUrl.trim().startsWith('https://') ||
      videoUrl.trim().startsWith('http://');

  bool get hasLocalVideo => localVideoPath.trim().isNotEmpty;

  bool get hasCustomVideo => hasRemoteVideo || hasLocalVideo;

  MachineExercise copyWith({
    String? name,
    String? muscle,
    String? mistakeTip,
    String? videoUrl,
    String? localVideoPath,
  }) {
    return MachineExercise(
      name: name ?? this.name,
      muscle: muscle ?? this.muscle,
      mistakeTip: mistakeTip ?? this.mistakeTip,
      videoUrl: videoUrl ?? this.videoUrl,
      localVideoPath: localVideoPath ?? this.localVideoPath,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'muscle': muscle.trim(),
        'mistakeTip': mistakeTip.trim(),
        if (videoUrl.trim().isNotEmpty) 'videoUrl': videoUrl.trim(),
      };

  static MachineExercise? fromDynamic(dynamic raw) {
    if (raw is! Map) return null;
    final name = (raw['name'] ?? '').toString().trim();
    final muscle = (raw['muscle'] ?? '').toString().trim();
    final tip = (raw['mistakeTip'] ?? '').toString().trim();
    final videoUrl = (raw['videoUrl'] ?? '').toString().trim();
    if (name.isEmpty && muscle.isEmpty) return null;
    return MachineExercise(
      name: name.isEmpty ? muscle : name,
      muscle: muscle.isEmpty ? 'Full Body' : muscle,
      mistakeTip: tip,
      videoUrl: videoUrl,
    );
  }

  @override
  List<Object?> get props => [
        name,
        muscle,
        mistakeTip,
        videoUrl,
        localVideoPath,
      ];
}

class MachineGuide extends Equatable {
  final String code;
  final String name;
  final String muscle;
  final String mistakeTip;
  final String videoUrl;
  final String trainerName;
  final String localVideoPath;
  final List<MachineExercise> exercises;

  const MachineGuide({
    required this.code,
    required this.name,
    required this.muscle,
    required this.mistakeTip,
    this.videoUrl = '',
    this.trainerName = '',
    this.localVideoPath = '',
    this.exercises = const [],
  });

  MachineGuide copyWith({
    String? code,
    String? name,
    String? muscle,
    String? mistakeTip,
    String? videoUrl,
    String? trainerName,
    String? localVideoPath,
    List<MachineExercise>? exercises,
  }) {
    return MachineGuide(
      code: code ?? this.code,
      name: name ?? this.name,
      muscle: muscle ?? this.muscle,
      mistakeTip: mistakeTip ?? this.mistakeTip,
      videoUrl: videoUrl ?? this.videoUrl,
      trainerName: trainerName ?? this.trainerName,
      localVideoPath: localVideoPath ?? this.localVideoPath,
      exercises: exercises ?? this.exercises,
    );
  }

  bool get hasRemoteVideo =>
      videoUrl.trim().startsWith('https://') ||
      videoUrl.trim().startsWith('http://');

  bool get hasLocalVideo => localVideoPath.trim().isNotEmpty;

  bool get hasCustomVideo =>
      hasRemoteVideo ||
      hasLocalVideo ||
      exercises.any((e) => e.hasCustomVideo);

  /// All exercises configured for this machine. Falls back cleanly to a
  /// single synthesized exercise for legacy single-exercise machine guides.
  List<MachineExercise> get effectiveExercises {
    if (exercises.isNotEmpty) return exercises;
    return [
      MachineExercise(
        name: name,
        muscle: muscle,
        mistakeTip: mistakeTip,
        videoUrl: videoUrl,
        localVideoPath: localVideoPath,
      ),
    ];
  }

  bool get isMultiExercise => effectiveExercises.length > 1;

  /// Unique muscle categories targeted on this machine (e.g. Triceps, Biceps).
  List<String> get distinctMuscles {
    final seen = <String>{};
    final out = <String>[];
    for (final ex in effectiveExercises) {
      final clean = ex.muscle.split('•').first.trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        out.add(clean);
      }
    }
    return out;
  }

  /// Concise muscle summary shown on cards (e.g. `Triceps • Biceps • Chest`).
  String get muscleSummary {
    if (exercises.isEmpty) return muscle;
    final list = distinctMuscles;
    return list.isEmpty ? muscle : list.join(' • ');
  }

  /// Returns true if this machine or any of its exercises matches [filter].
  bool matchesMuscleFilter(String filter) {
    final f = filter.trim().toLowerCase();
    if (f.isEmpty || f == 'all') return true;
    bool matchesText(String raw) {
      final m = raw.toLowerCase();
      if (m.contains(f)) return true;
      if (f == 'arms') {
        return m.contains('bicep') ||
            m.contains('tricep') ||
            m.contains('forearm');
      }
      return false;
    }

    if (matchesText(muscle)) return true;
    return exercises.any(
      (ex) => matchesText(ex.muscle) || matchesText(ex.name),
    );
  }

  /// Deep-link or HTTPS URL encoded in the printable machine QR sticker.
  ///
  /// When [AppConfig.publicWebBaseUrl] is configured (e.g. `https://smartgymos.in`),
  /// generates `https://smartgymos.in/m/<gymId>/<code>` so BOTH normal phone cameras
  /// (web viewer) and the SmartGym Member App work seamlessly.
  String qrPayloadForGym(String gymId) {
    final base = AppConfig.publicWebBaseUrl;
    if (base.isNotEmpty) {
      return '$base/m/${Uri.encodeComponent(gymId.trim())}'
          '/${Uri.encodeComponent(code.trim())}';
    }
    return 'smartgym://machine?gymId=${Uri.encodeComponent(gymId.trim())}'
        '&code=${Uri.encodeComponent(code.trim())}';
  }

  /// Extracts the machine sticker code from either:
  /// - `https://smartgymos.in/m/<gymId>/<code>`
  /// - `smartgym://machine?gymId=<gymId>&code=<code>`
  /// - raw sticker code text (e.g. `QR #18`)
  static String parseCodeFromScannedQr(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri != null) {
      final qp = (uri.queryParameters['code'] ?? '').trim();
      if (qp.isNotEmpty) return qp;
      final segs = uri.pathSegments;
      if (segs.length >= 3 && segs[0].toLowerCase() == 'm') {
        return Uri.decodeComponent(segs[2]).trim();
      }
    }
    return trimmed;
  }

  /// Zero-upload YouTube form demo video search URI fallback when no
  /// trainer-recorded clip is attached yet.
  Uri get formVideoUri {
    final query = '${name.trim()} gym machine proper form shorts'.trim();
    return Uri.https('www.youtube.com', '/results', {'search_query': query});
  }

  Uri formVideoUriFor(MachineExercise ex) {
    final sameName =
        ex.name.trim().toLowerCase() == name.trim().toLowerCase();
    final query = sameName
        ? '${name.trim()} gym machine proper form shorts'
        : '${name.trim()} ${ex.name.trim()} proper form shorts';
    return Uri.https('www.youtube.com', '/results', {'search_query': query});
  }

  @override
  List<Object?> get props => [
        code,
        name,
        muscle,
        mistakeTip,
        videoUrl,
        trainerName,
        localVideoPath,
        exercises,
      ];
}
