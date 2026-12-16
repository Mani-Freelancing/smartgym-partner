import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';
import '../../core/config/app_config.dart';

class CompressedMachineVideo {
  final File file;
  final int sizeBytes;
  final int durationSeconds;

  const CompressedMachineVideo({
    required this.file,
    required this.sizeBytes,
    required this.durationSeconds,
  });

  String get readableSize {
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1.0) return '${mb.toStringAsFixed(1)} MB';
    final kb = (sizeBytes / 1024).round();
    return '$kb KB';
  }
}

class MachineVideoUploadResult {
  final String? videoUrl;
  final String? localVideoPath;
  final String? error;
  final bool pendingR2Setup;

  const MachineVideoUploadResult({
    this.videoUrl,
    this.localVideoPath,
    this.error,
    this.pendingR2Setup = false,
  });

  bool get isSuccess => videoUrl != null && videoUrl!.isNotEmpty;
  bool get hasLocalPreview =>
      localVideoPath != null && localVideoPath!.isNotEmpty;
}

/// Captures 15-second trainer demo clips, compresses on-device to 480p (~1.5 MB),
/// and uploads to Cloudflare R2 (zero egress/streaming fees).
class MachineVideoService {
  const MachineVideoService._();

  static const int maxDurationSeconds = 15;
  static const int maxUploadBytes = 5 * 1024 * 1024; // 5 MB safety cap

  static final ImagePicker _picker = ImagePicker();
  static final Map<String, String> _localVideoCache = <String, String>{};

  @visibleForTesting
  static Future<({CompressedMachineVideo? video, String? error})> Function(
    ImageSource source,
  )? debugPickOverride;

  @visibleForTesting
  static Future<MachineVideoUploadResult> Function({
    required CompressedMachineVideo video,
    required String gymId,
    required String machineCode,
  })? debugUploadOverride;

  static String _cacheKey(String gymId, String machineCode) =>
      '${gymId.trim()}::${machineCode.trim().toLowerCase()}';

  static String _safeFileName(String gymId, String machineCode) {
    final cleanGym = gymId.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final cleanCode =
        machineCode.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${cleanGym.isEmpty ? "gym" : cleanGym}_$cleanCode.mp4';
  }

  static Future<Directory?> _localVideosDir() async {
    if (kIsWeb) return null;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/machine_videos');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// Copies the compressed clip into persistent app storage so the trainer and
  /// member previews work immediately on-device even before Cloudflare R2 is connected.
  static Future<String> saveLocalVideo({
    required CompressedMachineVideo video,
    required String gymId,
    required String machineCode,
  }) async {
    final key = _cacheKey(gymId, machineCode);
    final dir = await _localVideosDir();
    if (dir == null) {
      final fallback = video.file.path;
      _localVideoCache[key] = fallback;
      return fallback;
    }
    final target = File('${dir.path}/${_safeFileName(gymId, machineCode)}');
    try {
      await video.file.copy(target.path);
      _localVideoCache[key] = target.path;
      return target.path;
    } catch (_) {
      _localVideoCache[key] = video.file.path;
      return video.file.path;
    }
  }

  /// Fast synchronous lookup for a cached on-device preview clip.
  static String findCachedLocalVideoPath(String gymId, String machineCode) {
    return _localVideoCache[_cacheKey(gymId, machineCode)] ?? '';
  }

  /// Checks disk for a persisted local clip (survives app restarts) and caches it.
  static Future<String> findLocalVideoPath({
    required String gymId,
    required String machineCode,
  }) async {
    final key = _cacheKey(gymId, machineCode);
    final cached = _localVideoCache[key];
    if (cached != null && cached.isNotEmpty) {
      if (await File(cached).exists()) return cached;
      _localVideoCache.remove(key);
    }
    final dir = await _localVideosDir();
    if (dir == null) return '';
    final target = File('${dir.path}/${_safeFileName(gymId, machineCode)}');
    if (await target.exists()) {
      _localVideoCache[key] = target.path;
      return target.path;
    }
    return '';
  }

  /// Removes any locally persisted clip for [machineCode].
  static Future<void> deleteLocalVideo({
    required String gymId,
    required String machineCode,
  }) async {
    final key = _cacheKey(gymId, machineCode);
    final cached = _localVideoCache.remove(key);
    if (cached != null && cached.isNotEmpty) {
      try {
        final f = File(cached);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    final dir = await _localVideosDir();
    if (dir == null) return;
    try {
      final target = File('${dir.path}/${_safeFileName(gymId, machineCode)}');
      if (await target.exists()) await target.delete();
    } catch (_) {}
  }

  /// Records (Camera) or selects (Gallery) a clip capped at 15 seconds, then
  /// compresses it to 480p MediumQuality (~1.5 MB).
  static Future<({CompressedMachineVideo? video, String? error})>
      pickAndCompress15sVideo({required ImageSource source}) async {
    if (debugPickOverride != null) {
      return debugPickOverride!(source);
    }
    try {
      final picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: maxDurationSeconds),
      );
      if (picked == null) return (video: null, error: null);

      final compressed = await compressTo15s480p(File(picked.path));
      if (compressed == null) {
        return (
          video: null,
          error: 'Could not compress video. Please try a shorter 15s clip.',
        );
      }
      if (compressed.sizeBytes > maxUploadBytes) {
        return (
          video: null,
          error:
              'Clip is ${compressed.readableSize} (max 5 MB). Record a shorter 15s clip.',
        );
      }
      return (video: compressed, error: null);
    } catch (e) {
      return (video: null, error: 'Could not record/pick video: $e');
    }
  }

  /// Compresses [rawFile] on-device to 480p / max 15 seconds (~1.5 MB).
  ///
  /// Handles Android `video_compress` edge cases cleanly:
  /// - Cancels any stale in-flight compression state before starting.
  /// - Only passes `startTime: 0` + `duration` when the clip is actually >15s
  ///   (passing `duration` alone or > clip length throws on Android).
  /// - Retries with `DefaultQuality` and falls back to [rawFile] if the
  ///   device MediaCodec refuses transcoding and the raw clip is within 5 MB.
  static Future<CompressedMachineVideo?> compressTo15s480p(File rawFile) async {
    if (kIsWeb) return null;
    if (!await rawFile.exists()) return null;

    try {
      if (VideoCompress.isCompressing) {
        await VideoCompress.cancelCompression();
      }
    } catch (_) {}

    double? rawDurationMs;
    try {
      final meta = await VideoCompress.getMediaInfo(rawFile.path);
      rawDurationMs = meta.duration;
    } catch (_) {}

    final needsTrim =
        rawDurationMs != null && rawDurationMs > (maxDurationSeconds * 1000);

    Future<MediaInfo?> runCompress(
      VideoQuality quality, {
      required bool trim,
    }) {
      return VideoCompress.compressVideo(
        rawFile.path,
        quality: quality,
        deleteOrigin: false,
        includeAudio: true,
        startTime: trim ? 0 : null,
        duration: trim ? maxDurationSeconds : null,
      );
    }

    MediaInfo? info;
    try {
      info = await runCompress(VideoQuality.MediumQuality, trim: needsTrim);
    } catch (e) {
      debugPrint('[VIDEO_COMPRESS] MediumQuality failed: $e -> retrying');
      try {
        if (VideoCompress.isCompressing) {
          await VideoCompress.cancelCompression();
        }
        info = await runCompress(VideoQuality.DefaultQuality, trim: false);
      } catch (e2) {
        debugPrint('[VIDEO_COMPRESS] DefaultQuality retry failed: $e2');
        info = null;
      }
    }

    final outFile = info?.file;
    if (outFile != null && await outFile.exists()) {
      final size = await outFile.length();
      final durationSec =
          (((info?.duration ?? rawDurationMs ?? 0) / 1000).round())
              .clamp(1, maxDurationSeconds);
      return CompressedMachineVideo(
        file: outFile,
        sizeBytes: size,
        durationSeconds: durationSec,
      );
    }

    // Fallback: if device MediaCodec failed to transcode, use raw MP4 if small enough.
    final rawSize = await rawFile.length();
    if (rawSize > 0 && rawSize <= maxUploadBytes) {
      final durationSec =
          (((rawDurationMs ?? 0) / 1000).round()).clamp(1, maxDurationSeconds);
      return CompressedMachineVideo(
        file: rawFile,
        sizeBytes: rawSize,
        durationSeconds: durationSec,
      );
    }
    return null;
  }

  /// Uploads [video] to the configured Cloudflare R2 Worker endpoint.
  ///
  /// When [AppConfig.r2VideoUploadEndpoint] is not yet configured (e.g. before
  /// connecting your Cloudflare R2 Worker & domain), returns [pendingR2Setup: true]
  /// so the machine guide still saves cleanly with zero crash.
  static Future<MachineVideoUploadResult> uploadToCloudflareR2({
    required CompressedMachineVideo video,
    required String gymId,
    required String machineCode,
  }) async {
    if (debugUploadOverride != null) {
      return debugUploadOverride!(
        video: video,
        gymId: gymId,
        machineCode: machineCode,
      );
    }
    final endpoint = AppConfig.r2VideoUploadEndpoint;
    if (!AppConfig.isR2VideoUploadConfigured) {
      final savedPath = await saveLocalVideo(
        video: video,
        gymId: gymId,
        machineCode: machineCode,
      );
      return MachineVideoUploadResult(
        localVideoPath: savedPath,
        pendingR2Setup: true,
        error:
            'Saved on this phone! Connect R2_VIDEO_UPLOAD_ENDPOINT later to stream to all members.',
      );
    }

    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      return const MachineVideoUploadResult(
        error: 'Please sign in to upload machine demo videos.',
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final baseUri = Uri.parse(endpoint);
      final targetUri = baseUri.replace(
        queryParameters: {
          ...baseUri.queryParameters,
          'gymId': gymId.trim(),
          'code': machineCode.trim(),
        },
      );
      final bytes = await video.file.readAsBytes();
      final req = await client.putUrl(targetUri).timeout(
            const Duration(seconds: 25),
          );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
      req.headers.set(HttpHeaders.contentTypeHeader, 'video/mp4');
      req.contentLength = bytes.length;
      req.add(bytes);

      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(body);
        if (decoded is Map && decoded['videoUrl'] is String) {
          return MachineVideoUploadResult(
            videoUrl: (decoded['videoUrl'] as String).trim(),
          );
        }
        return const MachineVideoUploadResult(
          error: 'Upload succeeded but server did not return videoUrl.',
        );
      }
      return MachineVideoUploadResult(
        error: 'Video upload failed (HTTP ${res.statusCode}).',
      );
    } on TimeoutException {
      return const MachineVideoUploadResult(
        error: 'Video upload timed out. Check internet and try again.',
      );
    } catch (e) {
      return MachineVideoUploadResult(error: 'Video upload failed: $e');
    } finally {
      client.close(force: true);
    }
  }
}
