import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import '../../services/api_service.dart';

/// Vertical 9:16 Live Darshan Video Preview / Live Generating Dialog for Flutter Create Custom Jap.
class CustomDarshanVideoPreviewDialog extends StatefulWidget {
  final File localImageFile;
  final String status; // 'generating' | 'ready' | 'failed'
  final String videoUrl;
  final int slotNumber;

  const CustomDarshanVideoPreviewDialog({
    super.key,
    required this.localImageFile,
    required this.status,
    required this.videoUrl,
    required this.slotNumber,
  });

  static Future<void> show(
    BuildContext context, {
    required File localImageFile,
    required String status,
    required String videoUrl,
    required int slotNumber,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (_) => CustomDarshanVideoPreviewDialog(
        localImageFile: localImageFile,
        status: status,
        videoUrl: videoUrl,
        slotNumber: slotNumber,
      ),
    );
  }

  @override
  State<CustomDarshanVideoPreviewDialog> createState() =>
      _CustomDarshanVideoPreviewDialogState();
}

class _CustomDarshanVideoPreviewDialogState
    extends State<CustomDarshanVideoPreviewDialog> {
  static const List<String> _stages = [
    'Preserving deity face, crown & ornaments',
    'Animating natural blink, smile & Abhaya Mudra',
    'Adding golden divine aura, petals & diyas',
    'Saving 9:16 HD video to Live Darshan DB',
  ];

  VideoPlayerController? _controller;
  bool _videoReady = false;
  int _elapsedSec = 0;
  Timer? _elapsedTimer;

  @override
  void initState() {
    super.initState();
    if (widget.status == 'ready' && widget.videoUrl.isNotEmpty) {
      _initVideo();
    } else if (widget.status == 'generating') {
      _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsedSec++);
      });
    }
  }

  Future<void> _initVideo() async {
    try {
      final resolved = ApiService.resolveImageUrl(widget.videoUrl);
      final sep = resolved.contains('?') ? '&' : '?';
      final url = '$resolved${sep}v=${DateTime.now().millisecondsSinceEpoch}';
      final ctrl = VideoPlayerController.networkUrl(Uri.parse(url));
      _controller = ctrl;
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.play();
      if (mounted) setState(() => _videoReady = true);
    } catch (e) {
      debugPrint('[CustomDarshanVideoPreview] video init error: $e');
    }
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isReady = widget.status == 'ready' && widget.videoUrl.isNotEmpty;
    final bool isFailed = widget.status == 'failed';
    final int activeStage = (_elapsedSec ~/ 14).clamp(0, _stages.length - 1);
    final String mins = '${_elapsedSec ~/ 60}';
    final String secs = '${_elapsedSec % 60}'.padLeft(2, '0');

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 330),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.45)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFF111827),
              child: Row(
                children: [
                  const Icon(Icons.movie_filter_rounded, color: Color(0xFFFBBF24), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Live Darshan Video #${widget.slotNumber}',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFFDE68A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isReady
                          ? Colors.green.withValues(alpha: 0.2)
                          : Colors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isReady ? 'Ready' : (isFailed ? 'Failed' : 'Generating'),
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isReady ? Colors.greenAccent : Colors.amberAccent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                  ),
                ],
              ),
            ),

            // 9:16 Stage
            AspectRatio(
              aspectRatio: 9 / 16,
              child: isReady
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_videoReady && _controller != null)
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: _controller!.value.size.width,
                              height: _controller!.value.size.height,
                              child: VideoPlayer(_controller!),
                            ),
                          )
                        else ...[
                          Image.file(widget.localImageFile, fit: BoxFit.cover),
                          const Center(
                            child: CircularProgressIndicator(color: Color(0xFFFF9933)),
                          ),
                        ],
                      ],
                    )
                  : isFailed
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 42),
                                const SizedBox(height: 10),
                                Text(
                                  'Video Generation Failed',
                                  style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Please remove and re-upload this photo to try again.',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            Opacity(
                              opacity: 0.35,
                              child: Image.file(widget.localImageFile, fit: BoxFit.cover),
                            ),
                            Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.7),
                                    const Color(0xFF451A03).withValues(alpha: 0.55),
                                    Colors.black.withValues(alpha: 0.9),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                                    ),
                                    child: Text(
                                      '✨ Gemini AI Living Darshan',
                                      style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFFDE68A)),
                                    ),
                                  ),
                                  Column(
                                    children: [
                                      const SizedBox(
                                        width: 54,
                                        height: 54,
                                        child: CircularProgressIndicator(
                                          color: Color(0xFFFBBF24),
                                          strokeWidth: 3,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        'Creating Live Darshan Video',
                                        style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Elapsed: $mins:$secs • Usually ~55s',
                                        style: GoogleFonts.outfit(fontSize: 11.5, color: const Color(0xFFFDE68A)),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: Colors.amber.withValues(alpha: 0.25)),
                                    ),
                                    child: Column(
                                      children: List.generate(_stages.length, (i) {
                                        final done = i < activeStage;
                                        final active = i == activeStage;
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 3),
                                          child: Row(
                                            children: [
                                              Icon(
                                                done
                                                    ? Icons.check_circle_rounded
                                                    : (active ? Icons.autorenew_rounded : Icons.circle_outlined),
                                                size: 14,
                                                color: done
                                                    ? Colors.greenAccent
                                                    : (active ? Colors.amberAccent : Colors.white38),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  _stages[i],
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 10.5,
                                                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                                    color: done
                                                        ? Colors.greenAccent
                                                        : (active ? const Color(0xFFFDE68A) : Colors.white54),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
