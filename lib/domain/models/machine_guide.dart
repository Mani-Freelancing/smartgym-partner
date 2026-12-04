import 'package:equatable/equatable.dart';
import '../../core/config/app_config.dart';

class MachineGuide extends Equatable {
  final String code;
  final String name;
  final String muscle;
  final String mistakeTip;
  final String videoUrl;
  final String trainerName;
  final String localVideoPath;

  const MachineGuide({
    required this.code,
    required this.name,
    required this.muscle,
    required this.mistakeTip,
    this.videoUrl = '',
    this.trainerName = '',
    this.localVideoPath = '',
  });

  MachineGuide copyWith({
    String? code,
    String? name,
    String? muscle,
    String? mistakeTip,
    String? videoUrl,
    String? trainerName,
    String? localVideoPath,
  }) {
    return MachineGuide(
      code: code ?? this.code,
      name: name ?? this.name,
      muscle: muscle ?? this.muscle,
      mistakeTip: mistakeTip ?? this.mistakeTip,
      videoUrl: videoUrl ?? this.videoUrl,
      trainerName: trainerName ?? this.trainerName,
      localVideoPath: localVideoPath ?? this.localVideoPath,
    );
  }

  bool get hasRemoteVideo =>
      videoUrl.trim().startsWith('https://') ||
      videoUrl.trim().startsWith('http://');

  bool get hasLocalVideo => localVideoPath.trim().isNotEmpty;

  bool get hasCustomVideo => hasRemoteVideo || hasLocalVideo;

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

  @override
  List<Object?> get props => [
        code,
        name,
        muscle,
        mistakeTip,
        videoUrl,
        trainerName,
        localVideoPath,
      ];
}
