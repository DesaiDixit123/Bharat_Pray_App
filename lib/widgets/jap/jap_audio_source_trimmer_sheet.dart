import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';

class JapAudioSourceResult {
  final bool browseLocal;
  final String? name;
  final String? serverKey;
  final String? audioUrl;

  const JapAudioSourceResult({
    this.browseLocal = false,
    this.name,
    this.serverKey,
    this.audioUrl,
  });
}

/// Reusable Bottom Sheet matching Admin Panel's exact Upload Choice + YouTube-to-MP3 Word Trimmer UI:
/// 1. Choose "Browse Phone" OR "YouTube URL"
/// 2. Convert YouTube / Shorts URL to MP3
/// 3. Audio player scrub bar + Set Start / Set End / Preview Cut buttons +
///    Visual orange range bar + Start/End numeric boxes & individual sliders +
///    Voice/Song Name + Try Another URL & Cut & Add MP3 buttons.
class JapAudioSourceTrimmerSheet extends StatefulWidget {
  final bool isBackgroundSong;

  const JapAudioSourceTrimmerSheet({
    super.key,
    required this.isBackgroundSong,
  });

  static Future<JapAudioSourceResult?> show(
    BuildContext context, {
    required bool isBackgroundSong,
  }) {
    return showModalBottomSheet<JapAudioSourceResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => JapAudioSourceTrimmerSheet(
        isBackgroundSong: isBackgroundSong,
      ),
    );
  }

  @override
  State<JapAudioSourceTrimmerSheet> createState() =>
      _JapAudioSourceTrimmerSheetState();
}

class _JapAudioSourceTrimmerSheetState
    extends State<JapAudioSourceTrimmerSheet> {
  bool _showYoutubeView = false;
  final _urlController = TextEditingController();
  final _nameController = TextEditingController();
  final _startController = TextEditingController(text: '0.0');
  final _endController = TextEditingController(text: '2.5');

  bool _isFetching = false;
  bool _isTrimming = false;
  String? _errorMsg;

  // Fetched YouTube audio info
  String? _tempKey;
  String? _audioUrl;
  String _videoTitle = '';
  double _durationSec = 10.0;
  double _startSec = 0.0;
  double _endSec = 2.5;
  bool _removeVocals = false;

  // Audio player
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  bool _isPreviewingCut = false;
  double _currentPosSec = 0.0;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<void>? _completeSub;

  @override
  void initState() {
    super.initState();
    _posSub = _player.onPositionChanged.listen((d) {
      final sec = d.inMilliseconds / 1000.0;
      if (!mounted) return;
      setState(() => _currentPosSec = sec.clamp(0.0, _durationSec));
      if (_isPreviewingCut && sec >= _endSec) {
        _player.pause();
        setState(() {
          _isPlaying = false;
          _isPreviewingCut = false;
        });
      }
    });
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _isPreviewingCut = false;
      });
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _completeSub?.cancel();
    _player.stop();
    _player.dispose();
    _urlController.dispose();
    _nameController.dispose();
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token') ?? prefs.getString('token') ?? '';
  }

  String _fmtSec(double s) {
    if (s < 0) s = 0;
    return '${s.toStringAsFixed(1)}s';
  }

  String _fmtClock(double s) {
    if (s < 0) s = 0;
    final total = s.floor();
    final m = total ~/ 60;
    final sec = (total % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  void _updateStart(double val, {bool syncText = true}) {
    final v = double.parse(val.clamp(0.0, (_durationSec - 0.2).clamp(0.0, _durationSec)).toStringAsFixed(1));
    double nextEnd = _endSec;
    if (nextEnd <= v + 0.2) {
      nextEnd = double.parse((v + 0.5).clamp(0.2, _durationSec).toStringAsFixed(1));
    }
    setState(() {
      _startSec = v;
      _endSec = nextEnd;
      if (syncText) {
        _startController.text = v.toStringAsFixed(1);
        _endController.text = nextEnd.toStringAsFixed(1);
      }
    });
  }

  void _updateEnd(double val, {bool syncText = true}) {
    final minEnd = (_startSec + 0.2).clamp(0.2, _durationSec);
    final v = double.parse(val.clamp(minEnd, _durationSec).toStringAsFixed(1));
    setState(() {
      _endSec = v;
      if (syncText) {
        _endController.text = v.toStringAsFixed(1);
      }
    });
  }

  Future<void> _fetchYoutube() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() => _errorMsg = 'Please paste a YouTube or Shorts URL.');
      return;
    }
    await _player.stop();
    setState(() {
      _isFetching = true;
      _errorMsg = null;
      _isPlaying = false;
      _isPreviewingCut = false;
    });
    try {
      final token = await _getToken();
      final data = await ApiService.japYoutubeAudioFetch(token, youtubeUrl: url);
      final key = (data['tempKey'] ?? '').toString();
      final rawUrl = (data['audioUrl'] ?? '').toString();
      final dur = (data['durationSeconds'] is num)
          ? (data['durationSeconds'] as num).toDouble()
          : 10.0;
      final title = (data['title'] ?? '').toString().trim();

      if (key.isEmpty) {
        throw Exception('Could not convert YouTube link to MP3.');
      }
      final safeDur = dur < 0.5 ? 10.0 : dur;
      final defaultEnd = widget.isBackgroundSong
          ? (safeDur < 60 ? safeDur : 60.0)
          : (safeDur < 2.5 ? safeDur : 2.5);
      final roundedEnd = double.parse(defaultEnd.toStringAsFixed(1));
      final resolvedTitle = title.isNotEmpty
          ? title
          : (widget.isBackgroundSong ? 'YouTube Background' : 'YouTube Chant Voice');

      if (!mounted) return;
      setState(() {
        _tempKey = key;
        _audioUrl = ApiService.resolveImageUrl(key).isNotEmpty
            ? ApiService.resolveImageUrl(key)
            : rawUrl;
        _videoTitle = resolvedTitle;
        _durationSec = safeDur;
        _currentPosSec = 0.0;
        _startSec = 0.0;
        _endSec = roundedEnd;
        _startController.text = '0.0';
        _endController.text = roundedEnd.toStringAsFixed(1);
        _nameController.text = resolvedTitle;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isFetching = false);
    }
  }

  Future<void> _togglePlay({required bool cutOnly}) async {
    if (_audioUrl == null || _audioUrl!.isEmpty) return;
    if (_isPlaying && _isPreviewingCut == cutOnly) {
      await _player.pause();
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _isPreviewingCut = false;
        });
      }
      return;
    }
    try {
      await _player.stop();
      setState(() {
        _isPlaying = true;
        _isPreviewingCut = cutOnly;
      });
      await _player.play(UrlSource(_audioUrl!));
      if (cutOnly) {
        await _player.seek(Duration(milliseconds: (_startSec * 1000).round()));
      } else if (_currentPosSec > 0 && _currentPosSec < _durationSec - 0.5) {
        await _player.seek(Duration(milliseconds: (_currentPosSec * 1000).round()));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _isPreviewingCut = false;
        });
      }
    }
  }

  Future<void> _trimAndAdd() async {
    if (_tempKey == null || _tempKey!.isEmpty) return;
    if (_endSec <= _startSec + 0.19) {
      setState(() => _errorMsg = 'Please select at least 0.2 seconds to cut.');
      return;
    }
    await _player.stop();
    setState(() {
      _isTrimming = true;
      _errorMsg = null;
      _isPlaying = false;
      _isPreviewingCut = false;
    });
    try {
      final token = await _getToken();
      final res = await ApiService.japYoutubeAudioTrim(
        token,
        sourceKey: _tempKey!,
        startSec: _startSec,
        endSec: _endSec,
        removeVocals: widget.isBackgroundSong && _removeVocals,
        name: _nameController.text.trim(),
      );
      final key = (res['key'] ?? '').toString();
      final url = ApiService.resolveImageUrl(key).isNotEmpty
          ? ApiService.resolveImageUrl(key)
          : (res['audioUrl'] ?? '').toString();
      if (key.isEmpty) throw Exception('Trim failed');
      if (!mounted) return;
      Navigator.pop(
        context,
        JapAudioSourceResult(
          browseLocal: false,
          name: _nameController.text.trim().isNotEmpty
              ? _nameController.text.trim()
              : (widget.isBackgroundSong ? 'YouTube Instrumental' : 'YouTube Chant Voice'),
          serverKey: key,
          audioUrl: url,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isTrimming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.90;
    final clipLen = (_endSec - _startSec).clamp(0.0, _durationSec);
    final startFrac = _durationSec > 0 ? (_startSec / _durationSec).clamp(0.0, 1.0) : 0.0;
    final widthFrac = _durationSec > 0 ? (clipLen / _durationSec).clamp(0.0, 1.0 - startFrac) : 0.0;

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFFFFFCF7),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5D7C4),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    widget.isBackgroundSong ? Icons.music_note_rounded : Icons.mic_rounded,
                    color: const Color(0xFFFF7700),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isBackgroundSong ? 'Add Background Song' : 'Add Chant Voice',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1F2937),
                        ),
                      ),
                      Text(
                        _showYoutubeView
                            ? 'Paste YouTube URL → Convert to MP3 & Cut exact words'
                            : 'Choose Browse from Phone or YouTube URL',
                        style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF6B7280)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: (_isFetching || _isTrimming) ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF6B5843)),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (!_showYoutubeView) ...[
              Row(
                children: [
                  Expanded(
                    child: _buildChoiceTile(
                      icon: Icons.upload_file_rounded,
                      color: const Color(0xFFFF7700),
                      title: 'Browse Phone',
                      subtitle: 'Select MP3 / WAV / M4A file',
                      onTap: () => Navigator.pop(
                        context,
                        const JapAudioSourceResult(browseLocal: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildChoiceTile(
                      icon: Icons.ondemand_video_rounded,
                      color: const Color(0xFFDC2626),
                      title: 'YouTube URL',
                      subtitle: 'Convert to MP3 & Cut words',
                      onTap: () => setState(() => _showYoutubeView = true),
                    ),
                  ),
                ],
              ),
            ] else ...[
              // Label matching Admin
              Text(
                'YOUTUBE VIDEO OR SHORTS URL',
                style: GoogleFonts.outfit(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: const Color(0xFF6B7280),
                ),
              ),
              const SizedBox(height: 6),

              // YouTube URL Input + Red Convert MP3 Button
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _urlController,
                      readOnly: _isFetching || _isTrimming,
                      style: GoogleFonts.outfit(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1F2937),
                      ),
                      decoration: InputDecoration(
                        hintText: 'https://youtube.com/shorts/...',
                        hintStyle: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF9CA3AF)),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFD6C7B2), width: 1.2),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFFF7700), width: 1.6),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: (_isFetching || _isTrimming) ? null : _fetchYoutube,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFFDC2626),
                      disabledForegroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: _isFetching
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.videocam_outlined, size: 16),
                    label: Text(
                      _isFetching ? '...' : 'Convert MP3',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                ],
              ),

              if (_isFetching) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(color: Color(0xFFFF7700), strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Downloading YouTube audio & converting to MP3...',
                          style: GoogleFonts.outfit(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFF92400E)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: GoogleFonts.outfit(fontSize: 11.5, color: Colors.red.shade700, fontWeight: FontWeight.w600),
                ),
              ],

              // ── ADMIN-STYLE INTERACTIVE AUDIO TRIMMER CARD ──
              if (_tempKey != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBF2),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFFDE68A), width: 1.4),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Title + Total Duration + Cut Pill
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _videoTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.outfit(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF111827),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Total Duration: ${_fmtSec(_durationSec)} • Play & mark exact words to cut',
                                  style: GoogleFonts.outfit(fontSize: 10.5, color: const Color(0xFF6B7280)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF7700),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Cut: ${_fmtSec(clipLen)}',
                              style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // 2. Rounded Audio Player Bar (Play/Pause + 0:00 / 0:59 + Scrub Slider)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => _togglePlay(cutOnly: false),
                              child: Icon(
                                _isPlaying && !_isPreviewingCut ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: const Color(0xFF111827),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_fmtClock(_currentPosSec)} / ${_fmtClock(_durationSec)}',
                              style: GoogleFonts.outfit(fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFF1F2937)),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                                ),
                                child: Slider(
                                  value: _currentPosSec.clamp(0.0, _durationSec),
                                  min: 0.0,
                                  max: _durationSec,
                                  activeColor: const Color(0xFF374151),
                                  inactiveColor: const Color(0xFFD1D5DB),
                                  onChanged: (v) async {
                                    setState(() => _currentPosSec = v);
                                    await _player.seek(Duration(milliseconds: (v * 1000).round()));
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // 3. Set Start / Set End / Preview Cut Buttons (Exact Admin Row)
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _updateStart(_currentPosSec),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFF59E0B)),
                                ),
                                child: Text(
                                  'Set Start = ${_fmtSec(_currentPosSec)}',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.outfit(fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF1F2937)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _updateEnd(_currentPosSec),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFF59E0B)),
                                ),
                                child: Text(
                                  'Set End = ${_fmtSec(_currentPosSec)}',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.outfit(fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF1F2937)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => _togglePlay(cutOnly: true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                              decoration: BoxDecoration(
                                color: _isPlaying && _isPreviewingCut ? const Color(0xFFDC2626) : const Color(0xFFFF7700),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _isPlaying && _isPreviewingCut ? Icons.stop_rounded : Icons.play_arrow_outlined,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    _isPlaying && _isPreviewingCut ? 'Stop' : 'Preview Cut',
                                    style: GoogleFonts.outfit(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // 4. Visual Highlight Segment Bar (Grey track + Orange selected window)
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final totalW = constraints.maxWidth;
                          return Container(
                            height: 8,
                            width: totalW,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE5E7EB),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Stack(
                              children: [
                                Positioned(
                                  left: totalW * startFrac,
                                  width: (totalW * widthFrac).clamp(10.0, totalW),
                                  top: 0,
                                  bottom: 0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF7700),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),

                      // 5. Two-Column START TIME (SEC) & END TIME (SEC) with Numeric Box + Individual Sliders
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'START TIME (SEC)',
                                      style: GoogleFonts.outfit(fontSize: 9.5, fontWeight: FontWeight.w700, color: const Color(0xFF4B5563)),
                                    ),
                                    SizedBox(
                                      width: 54,
                                      height: 28,
                                      child: TextField(
                                        controller: _startController,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF111827)),
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: Colors.white,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(6),
                                            borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                                          ),
                                        ),
                                        onChanged: (txt) {
                                          final parsed = double.tryParse(txt);
                                          if (parsed != null) _updateStart(parsed, syncText: false);
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                  ),
                                  child: Slider(
                                    value: _startSec.clamp(0.0, _durationSec),
                                    min: 0.0,
                                    max: _durationSec,
                                    activeColor: const Color(0xFFFF7700),
                                    inactiveColor: const Color(0xFF374151),
                                    onChanged: (v) => _updateStart(v),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'END TIME (SEC)',
                                      style: GoogleFonts.outfit(fontSize: 9.5, fontWeight: FontWeight.w700, color: const Color(0xFF4B5563)),
                                    ),
                                    SizedBox(
                                      width: 54,
                                      height: 28,
                                      child: TextField(
                                        controller: _endController,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF111827)),
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: Colors.white,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(6),
                                            borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                                          ),
                                        ),
                                        onChanged: (txt) {
                                          final parsed = double.tryParse(txt);
                                          if (parsed != null) _updateEnd(parsed, syncText: false);
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                  ),
                                  child: Slider(
                                    value: _endSec.clamp(0.0, _durationSec),
                                    min: 0.0,
                                    max: _durationSec,
                                    activeColor: const Color(0xFFFF7700),
                                    inactiveColor: const Color(0xFF374151),
                                    onChanged: (v) => _updateEnd(v),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // 6. Voice / Song Name (High Contrast Dark Text)
                      Text(
                        widget.isBackgroundSong ? 'BACKGROUND SONG NAME' : 'VOICE NAME',
                        style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF4B5563)),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _nameController,
                        style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: const Color(0xFF111827)),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFD6C7B2), width: 1.2),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFFF7700), width: 1.5),
                          ),
                        ),
                      ),

                      if (widget.isBackgroundSong) ...[
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          value: _removeVocals,
                          onChanged: (v) => setState(() => _removeVocals = v ?? false),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          activeColor: const Color(0xFFFF7700),
                          title: Text(
                            'Remove vocals (soft instrumental only)',
                            style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF374151)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // 7. Footer: Try Another URL + Cut & Add MP3
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _isTrimming
                                  ? null
                                  : () async {
                                      await _player.stop();
                                      setState(() {
                                        _tempKey = null;
                                        _audioUrl = null;
                                        _isPlaying = false;
                                        _isPreviewingCut = false;
                                      });
                                    },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF374151),
                                backgroundColor: Colors.white,
                                side: const BorderSide(color: Color(0xFFD1D5DB)),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text('Try Another URL', style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _isTrimming ? null : _trimAndAdd,
                              icon: _isTrimming
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                    )
                                  : const Icon(Icons.content_cut_rounded, size: 16),
                              label: Text(
                                _isTrimming ? 'Cutting...' : 'Cut & Add MP3 ✓',
                                style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF16A34A),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: const Color(0xFF16A34A),
                                disabledForegroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChoiceTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEBE2D5)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 10),
            Text(title, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF2E2A36))),
            const SizedBox(height: 3),
            Text(subtitle, style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF7B6B5A))),
          ],
        ),
      ),
    );
  }
}
