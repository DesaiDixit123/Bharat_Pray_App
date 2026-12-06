import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../user_avatar.dart';

/// Design tokens matching the approved Saffron / Peach / Cream Spiritual Reference.
class HomeThemeTokens {
  static const Color mainBg = Color(0xFFFFF3E8);
  static const Color secondaryBg = Color(0xFFFFF8F1);
  static const Color primaryOrange = Color(0xFFFF8500);
  static const Color secondaryOrange = Color(0xFFFF9F1C);
  static const Color goldenAccent = Color(0xFFFFB52E);
  static const Color cardBg = Color(0xFFFFFCF7);
  static const Color primaryText = Color(0xFF211A16);
  static const Color secondaryText = Color(0xFF75665D);
  static const Color iconAccent = Color(0xFFF58A19);
  static const Color softPeach = Color(0xFFFFE1CC);
  static const Color cardBorder = Color(0xFFF3DEC9);
}

/// Subtle temple shikhara silhouette + flying birds painted behind the Home header (matches reference).
class _HeaderTempleSilhouettePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFE69D63).withValues(alpha: 0.24),
          const Color(0xFFE69D63).withValues(alpha: 0.04),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    final cx = size.width * 0.65;
    final base = size.height;

    // Central grand shikhara spire
    final mainSpire = Path()
      ..moveTo(cx - 28, base)
      ..lineTo(cx - 22, base - 26)
      ..quadraticBezierTo(cx - 14, base - 46, cx, base - 64)
      ..quadraticBezierTo(cx + 14, base - 46, cx + 22, base - 26)
      ..lineTo(cx + 28, base)
      ..close();
    canvas.drawPath(mainSpire, paint);

    // Side mini shikharas
    final leftSpire = Path()
      ..moveTo(cx - 46, base)
      ..lineTo(cx - 42, base - 16)
      ..quadraticBezierTo(cx - 36, base - 28, cx - 32, base - 36)
      ..quadraticBezierTo(cx - 28, base - 28, cx - 22, base - 16)
      ..lineTo(cx - 20, base)
      ..close();
    canvas.drawPath(leftSpire, paint);

    final rightSpire = Path()
      ..moveTo(cx + 22, base)
      ..lineTo(cx + 26, base - 14)
      ..quadraticBezierTo(cx + 32, base - 24, cx + 36, base - 30)
      ..quadraticBezierTo(cx + 40, base - 24, cx + 44, base - 14)
      ..lineTo(cx + 48, base)
      ..close();
    canvas.drawPath(rightSpire, paint);

    // Temple dhvaja (flag) at top
    final flagPaint = Paint()
      ..color = const Color(0xFFD98743).withValues(alpha: 0.30)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(cx, base - 64), Offset(cx, base - 76), flagPaint);
    final flagPath = Path()
      ..moveTo(cx, base - 76)
      ..lineTo(cx + 10, base - 72)
      ..lineTo(cx, base - 69)
      ..close();
    canvas.drawPath(flagPath, paint);

    // 3 tiny birds in the sky
    final birdPaint = Paint()
      ..color = const Color(0xFFC97E44).withValues(alpha: 0.30)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void drawBird(Offset o, double w) {
      final p = Path()
        ..moveTo(o.dx - w, o.dy)
        ..quadraticBezierTo(o.dx - w * 0.4, o.dy - w * 0.55, o.dx, o.dy)
        ..quadraticBezierTo(o.dx + w * 0.4, o.dy - w * 0.55, o.dx + w, o.dy);
      canvas.drawPath(p, birdPaint);
    }

    drawBird(Offset(cx - 48, base - 52), 5.0);
    drawBird(Offset(cx - 36, base - 46), 3.8);
    drawBird(Offset(cx - 58, base - 42), 3.4);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 1. Reusable HomeHeader matching the reference image (Avatar + Salutation + Temple Silhouette + Mail/Bell).
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.profilePic,
    required this.userName,
    required this.salutation,
    required this.greetingLine,
    required this.mailSvg,
    required this.bellSvg,
    required this.onMailTap,
    required this.onBellTap,
    this.onAvatarTap,
  });

  final String profilePic;
  final String userName;
  final String salutation;
  final String greetingLine;
  final String mailSvg;
  final String bellSvg;
  final VoidCallback onMailTap;
  final VoidCallback onBellTap;
  final VoidCallback? onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 74,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _HeaderTempleSilhouettePainter()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onAvatarTap,
                  child: Container(
                    padding: const EdgeInsets.all(2.2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          HomeThemeTokens.goldenAccent,
                          HomeThemeTokens.primaryOrange,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: HomeThemeTokens.primaryOrange.withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: UserAvatar(
                      profilePic: profilePic,
                      userName: userName,
                      size: 46,
                      borderColor: Colors.white,
                      borderWidth: 1.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              salutation,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 17.5,
                                fontWeight: FontWeight.w800,
                                color: HomeThemeTokens.primaryText,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text('🙏', style: TextStyle(fontSize: 14)),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        greetingLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: HomeThemeTokens.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _HeaderCircleAction(
                  onTap: onMailTap,
                  child: SvgPicture.string(mailSvg, width: 20, height: 20),
                ),
                const SizedBox(width: 8),
                _HeaderCircleAction(
                  onTap: onBellTap,
                  child: SvgPicture.string(bellSvg, width: 20, height: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCircleAction extends StatelessWidget {
  const _HeaderCircleAction({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: HomeThemeTokens.cardBg,
          shape: BoxShape.circle,
          border: Border.all(color: HomeThemeTokens.cardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9C5418).withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

/// 2. Pill-shaped SpiritualSearchBar with left search icon and right mic/clear icon.
class SpiritualSearchBar extends StatelessWidget {
  const SpiritualSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.isSearching,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    this.onMicTap,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final bool isSearching;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback? onMicTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: HomeThemeTokens.cardBg,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: HomeThemeTokens.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9C5418).withValues(alpha: 0.07),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          textInputAction: TextInputAction.search,
          style: GoogleFonts.outfit(
            color: HomeThemeTokens.primaryText,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: GoogleFonts.outfit(
              color: HomeThemeTokens.secondaryText.withValues(alpha: 0.72),
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: HomeThemeTokens.secondaryText,
              size: 21,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSearching)
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          HomeThemeTokens.primaryOrange,
                        ),
                      ),
                    ),
                  ),
                if (controller.text.isNotEmpty || focusNode.hasFocus)
                  GestureDetector(
                    onTap: onClear,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: HomeThemeTokens.secondaryText,
                      ),
                    ),
                  )
                else
                  GestureDetector(
                    onTap: onMicTap,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(
                        Icons.mic_none_rounded,
                        size: 21,
                        color: HomeThemeTokens.secondaryText,
                      ),
                    ),
                  ),
              ],
            ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
      ),
    );
  }
}

/// 3. Five Quick Access Category Cards matching reference (Bhajan, Granth, Utsav Vibes, Temples, Aarti).
class QuickAccessCategoryCard extends StatefulWidget {
  const QuickAccessCategoryCard({
    super.key,
    required this.label,
    required this.iconWidget,
    required this.onTap,
    this.isHighlighted = false,
  });

  final String label;
  final Widget iconWidget;
  final VoidCallback onTap;
  final bool isHighlighted;

  @override
  State<QuickAccessCategoryCard> createState() => _QuickAccessCategoryCardState();
}

class _QuickAccessCategoryCardState extends State<QuickAccessCategoryCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          height: 96,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            gradient: widget.isHighlighted
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFFFF4E3), Color(0xFFFFE0B8)],
                  )
                : null,
            color: widget.isHighlighted ? null : HomeThemeTokens.cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: widget.isHighlighted
                  ? HomeThemeTokens.goldenAccent.withValues(alpha: 0.7)
                  : HomeThemeTokens.cardBorder,
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF9C5418).withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 36, height: 36, child: Center(child: widget.iconWidget)),
              const SizedBox(height: 8),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: HomeThemeTokens.primaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 4. Your Spiritual Journey Analytics Card (Animated Ring + Dynamic Real Stats from API).
class SpiritualJourneyCard extends StatelessWidget {
  const SpiritualJourneyCard({
    super.key,
    required this.isLoading,
    required this.progressPercent, // null when no activity calculation available
    required this.bhajansCount,
    required this.granthReadCount,
    required this.japOrDarshanLabel,
    required this.japOrDarshanCount,
    required this.utsavOrYatraLabel,
    required this.utsavOrYatraCount,
    this.onTap,
  });

  final bool isLoading;
  final int? progressPercent;
  final int bhajansCount;
  final int granthReadCount;
  final String japOrDarshanLabel;
  final int japOrDarshanCount;
  final String utsavOrYatraLabel;
  final int utsavOrYatraCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final double targetRatio =
        progressPercent == null ? 0.0 : (progressPercent!.clamp(0, 100) / 100.0);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: HomeThemeTokens.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: HomeThemeTokens.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9C5418).withValues(alpha: 0.07),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.bar_chart_rounded,
                  size: 15,
                  color: HomeThemeTokens.iconAccent,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Your Spiritual Journey',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: HomeThemeTokens.primaryText,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: HomeThemeTokens.secondaryText,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (isLoading)
              const SizedBox(
                height: 104,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        HomeThemeTokens.primaryOrange,
                      ),
                    ),
                  ),
                ),
              )
            else
              Row(
                children: [
                  // Animated Circular Progress Ring
                  SizedBox(
                    width: 104,
                    height: 104,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0.0, end: targetRatio),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (context, val, _) {
                        return CustomPaint(
                          painter: _GradientRingPainter(progress: val),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  progressPercent == null ? '--' : '${(val * 100).round()}%',
                                  style: GoogleFonts.outfit(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: HomeThemeTokens.primaryText,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'This Week',
                                  style: GoogleFonts.outfit(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: HomeThemeTokens.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      children: [
                        _statRow(Icons.headphones_rounded, 'Bhajans', bhajansCount),
                        const SizedBox(height: 9),
                        _statRow(Icons.menu_book_rounded, 'Granth Read', granthReadCount),
                        const SizedBox(height: 9),
                        _statRow(Icons.spa_rounded, japOrDarshanLabel, japOrDarshanCount),
                        const SizedBox(height: 9),
                        _statRow(Icons.temple_hindu_rounded, utsavOrYatraLabel, utsavOrYatraCount),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _statRow(IconData icon, String label, int count) {
    return Row(
      children: [
        Icon(icon, size: 17, color: HomeThemeTokens.iconAccent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: HomeThemeTokens.secondaryText,
            ),
          ),
        ),
        Text(
          '$count',
          style: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: HomeThemeTokens.primaryText,
          ),
        ),
      ],
    );
  }
}

class _GradientRingPainter extends CustomPainter {
  _GradientRingPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 12) / 2;
    const strokeW = 10.0;

    final trackPaint = Paint()
      ..color = const Color(0xFFF3E2D2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0.001) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweepPaint = Paint()
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [
          HomeThemeTokens.primaryOrange,
          HomeThemeTokens.goldenAccent,
          HomeThemeTokens.primaryOrange,
        ],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      sweepPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GradientRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// 5. Activity Insights Card (Smooth Bezier Orange Line Chart + Gradient Fill from Real 7-Day API).
class ActivityInsightsCard extends StatelessWidget {
  const ActivityInsightsCard({
    super.key,
    required this.isLoading,
    required this.weeklyValues, // 7 real numbers (Mon..Sun) from API
    required this.dayLabels,
    this.growthPercent,
    this.onTap,
  });

  final bool isLoading;
  final List<double> weeklyValues;
  final List<String> dayLabels;
  final int? growthPercent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasAnyData = weeklyValues.any((v) => v > 0);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: HomeThemeTokens.cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: HomeThemeTokens.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9C5418).withValues(alpha: 0.07),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.trending_up_rounded,
                  size: 15,
                  color: HomeThemeTokens.iconAccent,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Activity Insights',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: HomeThemeTokens.primaryText,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: HomeThemeTokens.secondaryText,
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (isLoading)
              const SizedBox(
                height: 130,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        HomeThemeTokens.primaryOrange,
                      ),
                    ),
                  ),
                ),
              )
            else if (!hasAnyData)
              SizedBox(
                height: 130,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_graph_rounded,
                        size: 24,
                        color: HomeThemeTokens.iconAccent.withValues(alpha: 0.55),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Start Jap or Darshan\nto see weekly trend',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: HomeThemeTokens.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              SizedBox(
                height: 130,
                child: Column(
                  children: [
                    if (growthPercent != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                HomeThemeTokens.primaryOrange,
                                HomeThemeTokens.secondaryOrange,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${growthPercent! >= 0 ? '↑ +' : '↓ '}$growthPercent%',
                            style: GoogleFonts.outfit(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 850),
                        curve: Curves.easeOutCubic,
                        builder: (_, anim, _) => CustomPaint(
                          size: Size.infinite,
                          painter: _ActivityLineChartPainter(
                            values: weeklyValues,
                            reveal: anim,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: dayLabels
                          .map(
                            (d) => Text(
                              d,
                              style: GoogleFonts.outfit(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: HomeThemeTokens.secondaryText,
                              ),
                            ),
                          )
                          .toList(),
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

class _ActivityLineChartPainter extends CustomPainter {
  _ActivityLineChartPainter({required this.values, required this.reveal});
  final List<double> values;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxVal = values.reduce(math.max);
    final safeMax = maxVal <= 0 ? 1.0 : maxVal;

    final pts = <Offset>[];
    final stepX = size.width / (values.length - 1);
    for (int i = 0; i < values.length; i++) {
      final norm = (values[i] / safeMax).clamp(0.0, 1.0);
      final x = i * stepX;
      final y = size.height - 6 - (norm * (size.height - 14) * reveal);
      pts.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          HomeThemeTokens.primaryOrange.withValues(alpha: 0.34),
          HomeThemeTokens.softPeach.withValues(alpha: 0.04),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(areaPath, areaPaint);

    final strokePaint = Paint()
      ..color = HomeThemeTokens.primaryOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);

    // Highlight peak & last data point
    int peakIdx = 0;
    for (int i = 1; i < values.length; i++) {
      if (values[i] >= values[peakIdx]) peakIdx = i;
    }
    final dotFill = Paint()..color = HomeThemeTokens.primaryOrange;
    final dotRing = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final idx in {peakIdx, pts.length - 1}) {
      canvas.drawCircle(pts[idx], 3.4, dotFill);
      canvas.drawCircle(pts[idx], 3.4, dotRing);
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityLineChartPainter oldDelegate) => true;
}

/// 6. Continue Your Journey Compact Portrait Card (Image + Bottom Vignette + Title + Circular Play Icon).
class ContinueJourneyCard extends StatelessWidget {
  const ContinueJourneyCard({
    super.key,
    required this.title,
    required this.imageWidget,
    required this.onTap,
    this.progress = 0.0,
  });

  final String title;
  final Widget imageWidget;
  final VoidCallback onTap;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 112,
        height: 136,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: HomeThemeTokens.cardBorder,
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7A3B08).withValues(alpha: 0.14),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            fit: StackFit.expand,
            children: [
              imageWidget,
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.80),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.35),
                        border: Border.all(color: Colors.white, width: 1.2),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              if (progress > 0.02)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 2.5,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      HomeThemeTokens.goldenAccent,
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

/// 7. Upcoming Spiritual Events Horizontal Banner Card matching the reference image.
class UpcomingEventBannerCard extends StatelessWidget {
  const UpcomingEventBannerCard({
    super.key,
    required this.monthLabel,
    required this.dayLabel,
    required this.title,
    required this.subtitle,
    required this.artworkWidget,
    required this.onTap,
  });

  final String monthLabel;
  final String dayLabel;
  final String title;
  final String subtitle;
  final Widget artworkWidget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color(0xFFFFFBF6),
              Color(0xFFFFEFE0),
              Color(0xFFFFE2C4),
            ],
          ),
          border: Border.all(color: HomeThemeTokens.cardBorder, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9C5418).withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: HomeThemeTokens.iconAccent,
                ),
                const SizedBox(width: 6),
                Text(
                  'Upcoming Spiritual Events',
                  style: GoogleFonts.outfit(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: HomeThemeTokens.primaryText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                // Date Tile
                Container(
                  width: 44,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: HomeThemeTokens.cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        monthLabel,
                        style: GoogleFonts.outfit(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: HomeThemeTokens.secondaryText,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dayLabel,
                        style: GoogleFonts.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: HomeThemeTokens.primaryOrange,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Event Title & Subtitle
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: HomeThemeTokens.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: HomeThemeTokens.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Artwork thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(width: 56, height: 48, child: artworkWidget),
                ),
                const SizedBox(width: 8),
                // Circular Arrow Button
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.85),
                    border: Border.all(
                      color: HomeThemeTokens.goldenAccent.withValues(alpha: 0.6),
                    ),
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: HomeThemeTokens.primaryOrange,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 8. Premium Floating Bottom Navigation Bar matching the reference image:
/// - Floating rounded cream-white container with soft shadow
/// - Orange gradient pill around active tab (Home / Darshan / Yatra / Profile)
/// - Elevated circular golden-rimmed orange gradient center Jap button
class PremiumBottomNavigation extends StatelessWidget {
  const PremiumBottomNavigation({
    super.key,
    required this.currentTab,
    required this.labels,
    required this.onSelectTab,
  });

  final int currentTab;
  final List<String> labels; // [Home, Darshan, Jap, Yatra, Profile]
  final ValueChanged<int> onSelectTab;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final barWidth = (screenW - 24).clamp(300.0, 420.0);

    return SizedBox(
      width: barWidth,
      height: 82,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // Main floating rounded bar
          Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: HomeThemeTokens.cardBg,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: HomeThemeTokens.cardBorder,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7A3B08).withValues(alpha: 0.14),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: _navPill(
                    index: 0,
                    icon: Icons.home_rounded,
                    label: labels[0],
                  ),
                ),
                Expanded(
                  child: _navPill(
                    index: 1,
                    icon: Icons.temple_hindu_rounded,
                    label: labels[1],
                  ),
                ),
                const SizedBox(width: 72), // Space for elevated center Jap button
                Expanded(
                  child: _navPill(
                    index: 3,
                    icon: Icons.location_on_outlined,
                    label: labels[3],
                  ),
                ),
                Expanded(
                  child: _navPill(
                    index: 4,
                    icon: Icons.person_outline_rounded,
                    label: labels[4],
                  ),
                ),
              ],
            ),
          ),

          // Elevated Center Circular Jap Button
          Positioned(
            top: 0,
            child: GestureDetector(
              onTap: () => onSelectTab(2),
              child: Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(3.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFFE4C4),
                  boxShadow: [
                    BoxShadow(
                      color: HomeThemeTokens.primaryOrange.withValues(alpha: 0.40),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        HomeThemeTokens.goldenAccent,
                        HomeThemeTokens.primaryOrange,
                        Color(0xFFE65C00),
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SvgPicture.asset(
                        'assets/images/nav_jap.svg',
                        width: 24,
                        height: 24,
                        colorFilter: const ColorFilter.mode(
                          Colors.white,
                          BlendMode.srcIn,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        labels[2],
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navPill({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final bool isActive = currentTab == index;
    return GestureDetector(
      onTap: () => onSelectTab(index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: isActive
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    HomeThemeTokens.secondaryOrange,
                    HomeThemeTokens.primaryOrange,
                  ],
                )
              : null,
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: HomeThemeTokens.primaryOrange.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 21,
              color: isActive ? Colors.white : const Color(0xFF4E3B2C),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 10.5,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                color: isActive ? Colors.white : const Color(0xFF4E3B2C),
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
