import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Parsed lyric line with optional exact start/end timestamps (supports LRC [mm:ss.xx] or auto-distributed timing).
class SyncedLyricLine {
  const SyncedLyricLine({
    required this.primaryText,
    this.secondaryText = '',
    required this.startSec,
    required this.endSec,
  });

  final String primaryText;
  final String secondaryText;
  final double startSec;
  final double endSec;
}

/// Parses raw bhajan lyrics (Devanagari, English, LRC-timestamped, or interleaved Hindi+English pairs)
/// into timed [SyncedLyricLine] entries synced to [totalDurationSec].
List<SyncedLyricLine> parseSyncedBhajanLyrics(
  String rawLyrics,
  double totalDurationSec,
) {
  final cleaned = rawLyrics.trim();
  if (cleaned.isEmpty ||
      cleaned.toLowerCase().contains('lyrics are not available')) {
    return const [];
  }

  final dur = totalDurationSec > 5.0 ? totalDurationSec : 240.0;
  final rawLines = cleaned
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (rawLines.isEmpty) return const [];

  // 1. Check for LRC timestamps: [mm:ss.xx] Line text
  final lrcRegex = RegExp(r'^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)$');
  final lrcEntries = <({double sec, String text})>[];
  for (final line in rawLines) {
    final m = lrcRegex.firstMatch(line);
    if (m != null) {
      final min = int.tryParse(m.group(1) ?? '0') ?? 0;
      final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
      final fracStr = (m.group(3) ?? '0').padRight(3, '0');
      final ms = int.tryParse(fracStr.substring(0, 3)) ?? 0;
      final text = (m.group(4) ?? '').trim();
      if (text.isNotEmpty) {
        lrcEntries.add((sec: min * 60.0 + sec + ms / 1000.0, text: text));
      }
    }
  }

  if (lrcEntries.length >= 2) {
    final out = <SyncedLyricLine>[];
    for (int i = 0; i < lrcEntries.length; i++) {
      final start = lrcEntries[i].sec;
      final end = (i + 1 < lrcEntries.length)
          ? math.max(start + 0.8, lrcEntries[i + 1].sec)
          : math.max(start + 2.0, dur);
      final rawText = lrcEntries[i].text;
      String primary = rawText;
      String secondary = '';
      if (rawText.contains('||')) {
        final parts = rawText.split('||');
        primary = parts[0].trim();
        secondary = parts.sublist(1).join(' ').trim();
      }
      out.add(
        SyncedLyricLine(
          primaryText: primary,
          secondaryText: secondary,
          startSec: start,
          endSec: end,
        ),
      );
    }
    return out;
  }

  // 2. Pair Devanagari/Gujarati lines with immediately following Latin transliteration line (T-Series style)
  bool hasIndic(String s) =>
      s.runes.any((r) => (r >= 0x0900 && r <= 0x097F) || (r >= 0x0A80 && r <= 0x0AFF));
  bool isLatin(String s) => !hasIndic(s) && RegExp(r'[A-Za-z]').hasMatch(s);

  final paired = <({String primary, String secondary})>[];
  for (int i = 0; i < rawLines.length; i++) {
    final cur = rawLines[i];
    if (hasIndic(cur) && i + 1 < rawLines.length && isLatin(rawLines[i + 1])) {
      paired.add((primary: cur, secondary: rawLines[i + 1]));
      i++;
    } else {
      paired.add((primary: cur, secondary: ''));
    }
  }

  // Reserve brief musical intro (5% up to 12s) and outro (4% up to 10s) for natural singing alignment
  final introSec = math.min(10.0, dur * 0.05);
  final outroSec = math.min(8.0, dur * 0.04);
  final singingSpan = math.max(10.0, dur - introSec - outroSec);

  final weights = paired
      .map((p) => math.max(10, p.primary.length).toDouble())
      .toList();
  final totalW = weights.fold<double>(0.0, (a, b) => a + b);

  double cursor = introSec;
  final result = <SyncedLyricLine>[];
  for (int i = 0; i < paired.length; i++) {
    final segDur = (weights[i] / totalW) * singingSpan;
    final start = cursor;
    final end = (i == paired.length - 1) ? dur : (cursor + segDur);
    cursor += segDur;
    result.add(
      SyncedLyricLine(
        primaryText: paired[i].primary,
        secondaryText: paired[i].secondary,
        startSec: start,
        endSec: end,
      ),
    );
  }
  return result;
}

/// T-Series Bhakti Sagar inspired smooth left-to-right ink-wipe karaoke text.
/// Unsung ink = warm antique gold-brown (#9A6010); Sung ink = deep temple espresso (#1D0A02).
class KaraokeWipeText extends StatelessWidget {
  const KaraokeWipeText({
    super.key,
    required this.text,
    required this.progress, // 0.0 = unsung, 0.0..1.0 = sweeping left-to-right, 1.0 = fully sung
    required this.style,
    this.textAlign = TextAlign.center,
    this.sungColor = const Color(0xFF1D0A02),
    this.unsungColor = const Color(0xFF9E6414),
  });

  final String text;
  final double progress;
  final TextStyle style;
  final TextAlign textAlign;
  final Color sungColor;
  final Color unsungColor;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.001) {
      return Text(
        text,
        textAlign: textAlign,
        style: style.copyWith(color: unsungColor),
      );
    }
    if (p >= 0.999) {
      return Text(
        text,
        textAlign: textAlign,
        style: style.copyWith(color: sungColor),
      );
    }

    // Smooth ShaderMask ink-wipe sweep from left to right
    final feather = 0.06;
    final stop1 = (p - feather).clamp(0.0, 1.0);
    final stop2 = (p + feather).clamp(0.0, 1.0);

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [sungColor, sungColor, unsungColor, unsungColor],
          stops: [0.0, stop1, stop2, 1.0],
        ).createShader(bounds);
      },
      child: Text(
        text,
        textAlign: textAlign,
        style: style.copyWith(color: Colors.white),
      ),
    );
  }
}

/// CustomPainter for the Royal Golden Sunburst (28 rotating sun rays) + Faint Mandala + Floating Divine Sparkles.
class _RoyalBhajanAmbientPainter extends CustomPainter {
  _RoyalBhajanAmbientPainter({
    required this.rotationProgress,
    required this.particleProgress,
    required this.pulseProgress,
    required this.sunCenterFraction,
  });

  final double rotationProgress;
  final double particleProgress;
  final double pulseProgress;
  final Offset sunCenterFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final sunCenter = Offset(
      size.width * sunCenterFraction.dx,
      size.height * sunCenterFraction.dy,
    );

    // 1. Soft radial golden glow behind the sun
    final glowRadius = size.width * (0.42 + 0.04 * math.sin(pulseProgress * math.pi * 2));
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFF8DC).withValues(alpha: 0.72),
          const Color(0xFFFFE082).withValues(alpha: 0.30),
          const Color(0xFFF5B041).withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: sunCenter, radius: glowRadius));
    canvas.drawCircle(sunCenter, glowRadius, glowPaint);

    // 2. Rotating 28-point T-Series style Sunburst Rays
    canvas.save();
    canvas.translate(sunCenter.dx, sunCenter.dy);
    canvas.rotate(rotationProgress * math.pi * 2);

    const int rays = 28;
    final double innerR = size.width * 0.145;
    final double outerR = size.width * (0.245 + 0.012 * math.sin(pulseProgress * math.pi * 2));
    final path = Path();
    for (int i = 0; i < rays * 2; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = (i * math.pi) / rays;
      final x = math.cos(angle) * r;
      final y = math.sin(angle) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final sunPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFFDF0).withValues(alpha: 0.92),
          const Color(0xFFFFF1C1).withValues(alpha: 0.70),
          const Color(0xFFF6C667).withValues(alpha: 0.18),
        ],
        stops: const [0.0, 0.65, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: outerR));
    canvas.drawPath(path, sunPaint);
    canvas.restore();

    // 3. Subtle sacred mandala rings in parchment background
    final mandalaCenter = Offset(size.width * 0.55, size.height * 0.52);
    final mandalaPaint = Paint()
      ..color = const Color(0xFF8C5312).withValues(alpha: 0.065)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.save();
    canvas.translate(mandalaCenter.dx, mandalaCenter.dy);
    canvas.rotate(-rotationProgress * math.pi * 2 * 0.4);
    for (final r in [size.width * 0.22, size.width * 0.34, size.width * 0.46]) {
      canvas.drawCircle(Offset.zero, r, mandalaPaint);
    }
    for (int i = 0; i < 16; i++) {
      final a = (i * math.pi * 2) / 16;
      canvas.drawLine(
        Offset(math.cos(a) * size.width * 0.22, math.sin(a) * size.width * 0.22),
        Offset(math.cos(a) * size.width * 0.46, math.sin(a) * size.width * 0.46),
        mandalaPaint,
      );
    }
    canvas.restore();

    // 4. Gently floating golden diya-light particles
    final particlePaint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 18; i++) {
      final seed = i * 37.3;
      final baseX = ((math.sin(seed) * 0.5 + 0.5) * size.width);
      final driftX = math.sin((particleProgress * 2 * math.pi) + seed) * 14;
      final rawY = 1.0 - ((particleProgress + (i / 18.0)) % 1.0);
      final y = rawY * size.height;
      final alpha = math.sin(rawY * math.pi).clamp(0.0, 1.0) * 0.55;
      final radius = 1.6 + (i % 3) * 1.1;
      particlePaint.color = const Color(0xFFFFF7D6).withValues(alpha: alpha);
      canvas.drawCircle(Offset(baseX + driftX, y), radius, particlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RoyalBhajanAmbientPainter oldDelegate) => true;
}

/// CustomPainter for the Left Folded Golden Diamond-Quilted Brocade Scroll Spine (T-Series look).
class _GoldenBrocadeSpinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFFC4821A),
          Color(0xFFF7D469),
          Color(0xFFE6A935),
          Color(0xFF9C5E0C),
        ],
        stops: [0.0, 0.35, 0.78, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    // Diamond quilt lattice
    final linePaint = Paint()
      ..color = const Color(0xFF8A4F07).withValues(alpha: 0.32)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;
    final dotPaint = Paint()
      ..color = const Color(0xFFFFF3C4).withValues(alpha: 0.65)
      ..style = PaintingStyle.fill;

    const step = 18.0;
    for (double y = -step; y < size.height + step; y += step) {
      final path = Path()
        ..moveTo(size.width * 0.5, y)
        ..lineTo(size.width, y + step * 0.5)
        ..lineTo(size.width * 0.5, y + step)
        ..lineTo(0, y + step * 0.5)
        ..close();
      canvas.drawPath(path, linePaint);
      canvas.drawCircle(Offset(size.width * 0.5, y + step * 0.5), 1.6, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Animated Music-Reactive Golden Equalizer Bars (alive while playing).
class _GoldenEqualizerBars extends StatelessWidget {
  const _GoldenEqualizerBars({
    required this.pulseProgress,
    required this.isPlaying,
  });

  final double pulseProgress;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(7, (i) {
        final phase = (pulseProgress * math.pi * 2) + (i * 0.95);
        final h = isPlaying ? (5.0 + 13.0 * (0.5 + 0.5 * math.sin(phase))) : 4.5;
        return Container(
          width: 3.2,
          height: h,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: const LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xFF7C2D12), Color(0xFFD97706), Color(0xFFFFE082)],
            ),
          ),
        );
      }),
    );
  }
}

/// CustomPainter for full-page Royal Golden Diamond-Quilted Brocade Cover (T-Series Intro Slide look).
class _RoyalCoverQuiltPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -0.15),
        radius: 1.1,
        colors: [
          Color(0xFFFFE58F),
          Color(0xFFF3BF48),
          Color(0xFFD9951E),
          Color(0xFFB56E0C),
        ],
        stops: [0.0, 0.35, 0.72, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    // Ornate diamond quilt pattern across the entire cover
    final linePaint = Paint()
      ..color = const Color(0xFF7C4406).withValues(alpha: 0.24)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    final buttonPaint = Paint()
      ..color = const Color(0xFFFFF5CC).withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;
    final innerDot = Paint()
      ..color = const Color(0xFF8C4E07).withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;

    const double step = 36.0;
    for (double y = -step; y < size.height + step; y += step) {
      for (double x = -step; x < size.width + step; x += step) {
        final path = Path()
          ..moveTo(x + step * 0.5, y)
          ..lineTo(x + step, y + step * 0.5)
          ..lineTo(x + step * 0.5, y + step)
          ..lineTo(x, y + step * 0.5)
          ..close();
        canvas.drawPath(path, linePaint);
        canvas.drawCircle(Offset(x + step * 0.5, y), 2.3, buttonPaint);
        canvas.drawCircle(Offset(x + step * 0.5, y), 1.0, innerDot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Full T-Series Bhakti Sagar inspired Royal Golden Book Stage with 3D Page-Flip Animation:
/// - Page 0: Animated Royal Golden Brocade Cover Page (Sunburst, Floating Particles, Deity, Title — NO song lyrics!)
/// - Pages 1..N: 4-Line Stanza Golden Parchment Pages with T-Series Karaoke Ink-Wipe Highlight
/// - Realistic 3D Book Page-Turn Animation around the left spine whenever a stanza completes (or on manual swipe!)
class RoyalScrollBhajanStage extends StatefulWidget {
  const RoyalScrollBhajanStage({
    super.key,
    required this.title,
    required this.singer,
    required this.imagePath,
    required this.lyricsLines,
    required this.positionSec,
    required this.durationSec,
    required this.isPlaying,
    this.onSeekToSecond,
  });

  final String title;
  final String singer;
  final String imagePath;
  final List<SyncedLyricLine> lyricsLines;
  final double positionSec;
  final double durationSec;
  final bool isPlaying;
  final ValueChanged<double>? onSeekToSecond;

  @override
  State<RoyalScrollBhajanStage> createState() => _RoyalScrollBhajanStageState();
}

class _RoyalScrollBhajanStageState extends State<RoyalScrollBhajanStage>
    with TickerProviderStateMixin {
  static const int _stanzaSize = 4;

  late final AnimationController _sunController;
  late final AnimationController _particleController;
  late final AnimationController _pulseController;
  late final AnimationController _pageTurnController;

  int _displayedPage = 0; // 0 = Animated Cover Page (no song lyrics), 1..N = Stanza pages
  int _outgoingPage = 0;
  bool _turningForward = true;
  bool _isTurning = false;
  bool _userOpenedBook = false;

  int get _totalStanzas => widget.lyricsLines.isEmpty
      ? 0
      : (widget.lyricsLines.length / _stanzaSize).ceil();

  int get _totalBookPages => 1 + _totalStanzas; // Page 0 (Cover) + Stanzas 1..N

  @override
  void initState() {
    super.initState();
    _sunController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 36),
    );
    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _pageTurnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _isTurning = false);
        }
      });

    // If user opens screen mid-song (> 3s), start on the active stanza page
    if (widget.lyricsLines.isNotEmpty && widget.positionSec > 3.0) {
      _displayedPage = _computeDesiredPage();
      _userOpenedBook = true;
    }

    _syncAnimations();
  }

  @override
  void didUpdateWidget(covariant RoyalScrollBhajanStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncAnimations();
    }

    // Track changed -> reset back to Animated Cover Page 0
    if (oldWidget.title != widget.title) {
      _pageTurnController.stop();
      _displayedPage = 0;
      _outgoingPage = 0;
      _isTurning = false;
      _userOpenedBook = false;
    }

    // Automatically trigger 3D book page-turn when song advances to next stanza (or opens from Cover Page 0!)
    if (widget.lyricsLines.isNotEmpty) {
      final desired = _computeDesiredPage();
      if (desired != _displayedPage && !_isTurning) {
        _triggerPageTurn(desired);
      }
    }
  }

  int _findActiveLineIndex() {
    final lines = widget.lyricsLines;
    if (lines.isEmpty) return -1;
    final pos = widget.positionSec;
    for (int i = 0; i < lines.length; i++) {
      if (pos < lines[i].endSec) return i;
    }
    return lines.length - 1;
  }

  int _computeDesiredPage() {
    if (widget.lyricsLines.isEmpty) return 0;
    // Stay on Animated Cover Page 0 during the first 2.5 seconds (or while paused at 0s before playing)
    final double firstLineStart = widget.lyricsLines.first.startSec;
    final double coverHoldUntil = math.max(2.5, firstLineStart - 0.4);
    if (!_userOpenedBook && widget.positionSec < coverHoldUntil) {
      return 0;
    }
    final activeIdx = _findActiveLineIndex();
    if (activeIdx < 0) return 0;
    return 1 + (activeIdx ~/ _stanzaSize);
  }

  void _triggerPageTurn(int targetPage) {
    final int clamped = targetPage.clamp(0, math.max(0, _totalBookPages - 1)).toInt();
    if (clamped == _displayedPage) return;
    setState(() {
      _outgoingPage = _displayedPage;
      _displayedPage = clamped;
      _turningForward = clamped > _outgoingPage;
      _isTurning = true;
    });
    _pageTurnController.forward(from: 0.0);
  }

  void _handleManualSwipe(DragEndDetails details) {
    if (_totalBookPages <= 1 || _isTurning) return;
    final vx = details.primaryVelocity ?? 0;
    if (vx < -220 && _displayedPage < _totalBookPages - 1) {
      final next = _displayedPage + 1;
      _userOpenedBook = true;
      _triggerPageTurn(next);
      if (next >= 1 && widget.onSeekToSecond != null) {
        final lineIdx = (next - 1) * _stanzaSize;
        if (lineIdx < widget.lyricsLines.length) {
          widget.onSeekToSecond!(widget.lyricsLines[lineIdx].startSec);
        }
      }
    } else if (vx > 220 && _displayedPage > 0) {
      final prev = _displayedPage - 1;
      _triggerPageTurn(prev);
      if (prev >= 1 && widget.onSeekToSecond != null) {
        final lineIdx = (prev - 1) * _stanzaSize;
        if (lineIdx < widget.lyricsLines.length) {
          widget.onSeekToSecond!(widget.lyricsLines[lineIdx].startSec);
        }
      }
    }
  }

  void _syncAnimations() {
    if (widget.isPlaying) {
      if (!_sunController.isAnimating) _sunController.repeat();
      if (!_particleController.isAnimating) _particleController.repeat();
      if (!_pulseController.isAnimating) _pulseController.repeat();
    } else {
      // Keep gentle ambient animation alive on Cover Page 0 even before pressing Play
      if (_displayedPage == 0) {
        if (!_sunController.isAnimating) _sunController.repeat();
        if (!_particleController.isAnimating) _particleController.repeat();
        if (!_pulseController.isAnimating) _pulseController.repeat();
      } else {
        _sunController.stop();
        _particleController.stop();
        _pulseController.stop();
      }
    }
  }

  @override
  void dispose() {
    _sunController.dispose();
    _particleController.dispose();
    _pulseController.dispose();
    _pageTurnController.dispose();
    super.dispose();
  }

  Widget _buildDeityArtwork() {
    final path = widget.imagePath.trim();
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackOm(),
      );
    } else if (path.isNotEmpty) {
      return Image.asset(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackOm(),
      );
    }
    return _fallbackOm();
  }

  Widget _fallbackOm() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: [Color(0xFFFFF3C4), Color(0xFFD97706)],
        ),
      ),
      child: Center(
        child: Text(
          'ॐ',
          style: GoogleFonts.notoSerifDevanagari(
            fontSize: 44,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF4A1803),
          ),
        ),
      ),
    );
  }

  /// Page 0: Full Animated Royal Golden Brocade Cover Page (NO song lyrics!)
  Widget _buildCoverPage() {
    return Stack(
      children: [
        // 1. Royal Golden Diamond-Quilted Brocade Base
        Positioned.fill(child: CustomPaint(painter: _RoyalCoverQuiltPainter())),

        // 2. Animated Rotating Sunburst + Floating Diya Sparkles
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _sunController,
              _particleController,
              _pulseController,
            ]),
            builder: (_, _) => CustomPaint(
              painter: _RoyalBhajanAmbientPainter(
                rotationProgress: _sunController.value,
                particleProgress: _particleController.value,
                pulseProgress: _pulseController.value,
                sunCenterFraction: const Offset(0.50, 0.36),
              ),
            ),
          ),
        ),

        // 3. Ornate Inner Golden Border
        Positioned.fill(
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF6B340B).withValues(alpha: 0.42),
                width: 1.5,
              ),
            ),
          ),
        ),

        // 4. Centered Monumental Deity Medallion + Animated Title (NO song lyrics)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8DC).withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF8C4A08).withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '🪔  ॥ श्री भजन सागर ॥  🪔',
                  style: GoogleFonts.notoSerifDevanagari(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF5C2406),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Breathing / Floating Deity Medallion
              AnimatedBuilder(
                animation: _pulseController,
                builder: (_, child) {
                  final floatY = math.sin(_pulseController.value * math.pi * 2) * 5.0;
                  final scale = 1.0 + 0.03 * math.sin(_pulseController.value * math.pi * 2);
                  return Transform.translate(
                    offset: Offset(0, floatY),
                    child: Transform.scale(scale: scale, child: child),
                  );
                },
                child: Container(
                  width: 148,
                  height: 148,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFFFF8DC),
                        Color(0xFFD97706),
                        Color(0xFF5C2406),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFF3C4).withValues(alpha: 0.85),
                        blurRadius: 28,
                        spreadRadius: 5,
                      ),
                      BoxShadow(
                        color: const Color(0xFF4A1803).withValues(alpha: 0.45),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipOval(child: _buildDeityArtwork()),
                ),
              ),

              const SizedBox(height: 24),

              // Monumental T-Series Style Title
              Text(
                widget.title.toUpperCase(),
                textAlign: TextAlign.center,
                style: GoogleFonts.cinzel(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF2B0F03),
                  letterSpacing: 1.4,
                  height: 1.2,
                  shadows: [
                    Shadow(
                      color: const Color(0xFFFFF8DC).withValues(alpha: 0.8),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              Text(
                widget.singer,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF5C2406),
                  letterSpacing: 0.6,
                ),
              ),

              const SizedBox(height: 18),

              AnimatedBuilder(
                animation: _pulseController,
                builder: (_, _) => _GoldenEqualizerBars(
                  pulseProgress: _pulseController.value,
                  isPlaying: widget.isPlaying,
                ),
              ),

              if (_totalStanzas > 0) ...[
                const SizedBox(height: 16),
                Text(
                  'Swipe left or Play to open sacred verses →',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF5C2406).withValues(alpha: 0.78),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Pages 1..N: Golden Parchment Stanza Page with T-Series Karaoke Left-to-Right Ink-Wipe Synced Lyrics
  Widget _buildStanzaPage(int pageNumber) {
    final stanzaIdx = pageNumber - 1;
    final startIdx = stanzaIdx * _stanzaSize;
    final endIdx = math.min(widget.lyricsLines.length, startIdx + _stanzaSize);
    final visibleLines = (startIdx >= 0 && startIdx < endIdx)
        ? widget.lyricsLines.sublist(startIdx, endIdx)
        : const <SyncedLyricLine>[];
    final activeIdx = _findActiveLineIndex();

    return Stack(
      children: [
        // 1. Antique Golden Parchment Base
        Positioned.fill(
          child: Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.2, -0.35),
                radius: 1.25,
                colors: [
                  Color(0xFFFDF0B8),
                  Color(0xFFF4CE72),
                  Color(0xFFE3A43B),
                  Color(0xFFC57C1D),
                ],
                stops: [0.0, 0.38, 0.75, 1.0],
              ),
            ),
          ),
        ),

        // 2. Animated Sunburst + Mandala + Floating Diya Sparkles
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([
              _sunController,
              _particleController,
              _pulseController,
            ]),
            builder: (_, _) => CustomPaint(
              painter: _RoyalBhajanAmbientPainter(
                rotationProgress: _sunController.value,
                particleProgress: _particleController.value,
                pulseProgress: _pulseController.value,
                sunCenterFraction: const Offset(0.54, 0.20),
              ),
            ),
          ),
        ),

        // 3. Left Folded Golden Brocade Spine
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 22,
          child: CustomPaint(painter: _GoldenBrocadeSpinePainter()),
        ),
        Positioned(
          left: 22,
          top: 0,
          bottom: 0,
          width: 14,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF4A2104).withValues(alpha: 0.28),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),

        // 4. Stanza Page Content
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 14, 16, 12),
          child: Column(
            children: [
              // Compact Royal Header Row (Mini Deity + Title + Equalizer)
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFFFFF8DC), Color(0xFF9A3412)],
                      ),
                    ),
                    child: ClipOval(child: _buildDeityArtwork()),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.notoSerifDevanagari(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF2B0F03),
                          ),
                        ),
                        Text(
                          widget.singer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF6B340B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (_, _) => _GoldenEqualizerBars(
                      pulseProgress: _pulseController.value,
                      isPlaying: widget.isPlaying,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Decorative Divider
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 1,
                      color: const Color(0xFF7C3B0B).withValues(alpha: 0.32),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '🪔 पद $pageNumber / $_totalStanzas 🪔',
                      style: GoogleFonts.notoSerifDevanagari(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF7C2D12),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 1,
                      color: const Color(0xFF7C3B0B).withValues(alpha: 0.32),
                    ),
                  ),
                ],
              ),

              // 4-Line T-Series Karaoke Ink-Wipe Lyrics
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(visibleLines.length, (localI) {
                        final globalI = startIdx + localI;
                        final line = visibleLines[localI];
                        double lineProgress = 0.0;
                        if (widget.positionSec >= line.endSec) {
                          lineProgress = 1.0;
                        } else if (widget.positionSec > line.startSec) {
                          final span = math.max(0.5, line.endSec - line.startSec);
                          lineProgress =
                              ((widget.positionSec - line.startSec) / span)
                                  .clamp(0.0, 1.0);
                        }
                        final bool isActiveLine = globalI == activeIdx;

                        return GestureDetector(
                          onTap: widget.onSeekToSecond == null
                              ? null
                              : () => widget.onSeekToSecond!(line.startSec),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            width: double.infinity,
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            padding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: isActiveLine ? 8 : 4,
                            ),
                            decoration: BoxDecoration(
                              color: isActiveLine
                                  ? const Color(0xFFFFF8DC)
                                      .withValues(alpha: 0.46)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: isActiveLine
                                  ? Border.all(
                                      color: const Color(0xFF8C4A08)
                                          .withValues(alpha: 0.32),
                                    )
                                  : null,
                            ),
                            child: Column(
                              children: [
                                KaraokeWipeText(
                                  text: line.primaryText,
                                  progress: lineProgress,
                                  style: GoogleFonts.notoSerifDevanagari(
                                    fontSize: isActiveLine ? 19.5 : 17.5,
                                    fontWeight: isActiveLine
                                        ? FontWeight.w800
                                        : FontWeight.w700,
                                    height: 1.38,
                                  ),
                                ),
                                if (line.secondaryText.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  KaraokeWipeText(
                                    text: line.secondaryText.toUpperCase(),
                                    progress: lineProgress,
                                    style: GoogleFonts.outfit(
                                      fontSize: isActiveLine ? 12.2 : 11.2,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Swipe to turn page  •  Tap any line to seek',
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF6B340B).withValues(alpha: 0.72),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPageWidget(int pageIdx) {
    final content = pageIdx <= 0 ? _buildCoverPage() : _buildStanzaPage(pageIdx);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragEnd: _handleManualSwipe,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF5D2F10),
              Color(0xFF83481D),
              Color(0xFF472009),
              Color(0xFF6B3612),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: AnimatedBuilder(
          animation: _pageTurnController,
          builder: (context, _) {
            if (!_isTurning) {
              return _buildPageWidget(_displayedPage);
            }

            // Realistic OUTWARD 3D Book Page-Flip (+rotateY lifts the right edge OUTWARD toward the viewer!)
            final t = Curves.easeInOutCubic.transform(_pageTurnController.value);
            final int underPage = _turningForward ? _displayedPage : _outgoingPage;
            final int flippingPage = _turningForward ? _outgoingPage : _displayedPage;
            final double p = _turningForward ? t : (1.0 - t);
            // Positive rotateY with perspective 0.0012 lifts right edge OUTWARD toward the viewer and swings left!
            final double flipAngle = math.pi * 0.54 * p;
            final double pageOpacity = (1.0 - ((p - 0.78) / 0.22).clamp(0.0, 1.0));
            final double foldShadow = math.sin(p * math.pi).clamp(0.0, 1.0);

            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                // Underneath newly revealed page
                _buildPageWidget(underPage),

                // Dynamic cast shadow falling onto the newly revealed page
                IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.black.withValues(alpha: 0.34 * foldShadow),
                            Colors.black.withValues(alpha: 0.10 * foldShadow),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),

                // Outward-lifting 3D Turning Page pivoting from the left golden spine
                if (pageOpacity > 0.01)
                  Opacity(
                    opacity: pageOpacity,
                    child: Transform(
                      alignment: Alignment.centerLeft,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY(flipAngle),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _buildPageWidget(flippingPage),
                          // Warm highlight + edge shadow on the outward-lifting paper
                          IgnorePointer(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.14 * foldShadow),
                                      Colors.transparent,
                                      const Color(0xFFFFF8DC)
                                          .withValues(alpha: 0.22 * foldShadow),
                                    ],
                                    stops: const [0.0, 0.55, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
