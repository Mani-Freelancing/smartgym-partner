import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../theme/app_theme.dart';

/// Compact inline video player for 15-second trainer machine demo clips.
///
/// Supports both remote Cloudflare R2 URLs (`videoUrl`) and persisted on-device
/// preview clips (`localVideoPath`) before R2 is connected.
class MachineInlineVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final String localVideoPath;
  final double height;
  final bool autoPlay;

  const MachineInlineVideoPlayer({
    super.key,
    this.videoUrl = '',
    this.localVideoPath = '',
    this.height = 210,
    this.autoPlay = true,
  });

  @override
  State<MachineInlineVideoPlayer> createState() =>
      _MachineInlineVideoPlayerState();
}

class _MachineInlineVideoPlayerState extends State<MachineInlineVideoPlayer> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _failed = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  @override
  void didUpdateWidget(covariant MachineInlineVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl ||
        oldWidget.localVideoPath != widget.localVideoPath) {
      _disposeController();
      _initialized = false;
      _failed = false;
      _initPlayer();
    }
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    c?.dispose();
  }

  Future<void> _initPlayer() async {
    try {
      final remote = widget.videoUrl.trim();
      final local = widget.localVideoPath.trim();
      VideoPlayerController? controller;

      if (remote.startsWith('https://') || remote.startsWith('http://')) {
        final uri = Uri.tryParse(remote);
        if (uri != null && uri.hasScheme) {
          controller = VideoPlayerController.networkUrl(uri);
        }
      } else if (local.isNotEmpty) {
        final file = File(local);
        if (file.existsSync()) {
          controller = VideoPlayerController.file(file);
        }
      }

      if (controller == null) {
        if (mounted) setState(() => _failed = true);
        return;
      }

      _controller = controller;
      await controller.initialize();
      await controller.setLooping(true);
      if (widget.autoPlay) {
        await controller.play();
      }
      if (mounted) {
        setState(() => _initialized = true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  void _togglePlayPause() {
    final c = _controller;
    if (c == null || !_initialized) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        c.play();
      }
    });
  }

  void _toggleMute() {
    final c = _controller;
    if (c == null || !_initialized) return;
    HapticFeedback.selectionClick();
    final nextMuted = !_muted;
    c.setVolume(nextMuted ? 0.0 : 1.0);
    setState(() => _muted = nextMuted);
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: widget.height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF0A0D14),
          border: Border.all(
            color: AppTheme.trainerCyan.withValues(alpha: 0.35),
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: _failed
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.videocam_outlined,
                      color: AppTheme.trainerCyan,
                      size: 30,
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Trainer demo clip ready on mobile playback',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              )
            : !_initialized || c == null
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppTheme.trainerCyan,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Loading 15s Trainer Demo...',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  )
                : GestureDetector(
                    onTap: _togglePlayPause,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            clipBehavior: Clip.hardEdge,
                            child: SizedBox(
                              width: c.value.size.width > 0
                                  ? c.value.size.width
                                  : 320,
                              height: c.value.size.height > 0
                                  ? c.value.size.height
                                  : 180,
                              child: VideoPlayer(c),
                            ),
                          ),
                        ),
                        if (!c.value.isPlaying)
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: AppTheme.trainerCyan,
                              size: 30,
                            ),
                          ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: _toggleMute,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _muted
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: VideoProgressIndicator(
                            c,
                            allowScrubbing: true,
                            colors: const VideoProgressColors(
                              playedColor: AppTheme.trainerCyan,
                              bufferedColor: Colors.white24,
                              backgroundColor: Colors.black45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}
