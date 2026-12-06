import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import '../../services/share_service.dart';
import '../../widgets/bhajan/royal_scroll_bhajan_stage.dart';

import '../../core/localization/localized_api_helper.dart';
import '../../models/bhajan_track_item.dart';
import '../../services/api_service.dart';
import '../../services/bhajan_audio_service.dart';
import '../../services/bhajan_library_service.dart';

class BhajanNowPlayingScreen extends StatefulWidget {
  const BhajanNowPlayingScreen({
    super.key,
    required this.currentTrack,
    required this.queue,
  });

  final BhajanTrackItem currentTrack;
  final List<BhajanTrackItem> queue;

  @override
  State<BhajanNowPlayingScreen> createState() => _BhajanNowPlayingScreenState();
}

class _BhajanNowPlayingScreenState extends State<BhajanNowPlayingScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _rotationController;

  PlayerState _playerState = PlayerState.stopped;
  bool _autoplay = true;
  bool _isLiked = false;
  bool _isDownloaded = false;
  bool _isFavourite = false;
  String _token = '';
  String _lyricsFromDetails = '';
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  _NowPlayingView _activeView = _NowPlayingView.player;
  bool _showUpNext = false;
  final ScrollController _lyricsScrollController = ScrollController();
  final GlobalKey _activeLyricLineKey = GlobalKey();
  int _lastAutoScrolledLyricIndex = -1;

  Duration? _parseDuration(String? value) {
    if (value == null || !value.contains(':')) {
      return null;
    }

    final parts = value.split(':');
    if (parts.length != 2) {
      return null;
    }

    final minutes = int.tryParse(parts[0]);
    final seconds = int.tryParse(parts[1]);

    if (minutes == null || seconds == null) {
      return null;
    }

    return Duration(minutes: minutes, seconds: seconds);
  }

  String _formatTime(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  int get _currentTrackIndex {
    return widget.queue.indexWhere(
      (track) => track.title.toLowerCase() == widget.currentTrack.title.toLowerCase(),
    );
  }

  BhajanTrackItem? get _previousTrack {
    final index = _currentTrackIndex;
    if (index <= 0 || index >= widget.queue.length) {
      return null;
    }
    return widget.queue[index - 1];
  }

  BhajanTrackItem? get _nextTrack {
    final index = _currentTrackIndex;
    if (index < 0 || index >= widget.queue.length - 1) {
      return null;
    }
    return widget.queue[index + 1];
  }

  void _openTrack(BhajanTrackItem track) {
    BhajanAudioService.instance.playTrack(track, queue: widget.queue, token: _token);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => BhajanNowPlayingScreen(currentTrack: track, queue: widget.queue),
      ),
    );
  }

  List<BhajanTrackItem> get _upNext {
    return widget.queue
        .where((track) => track.title.toLowerCase() != widget.currentTrack.title.toLowerCase())
        .take(4)
        .toList();
  }

  String get _lyricsText {
    final detailsLyrics = _lyricsFromDetails.trim();
    if (detailsLyrics.isNotEmpty) {
      return detailsLyrics;
    }

    final apiLyrics = widget.currentTrack.lyrics?.trim();
    if (apiLyrics != null && apiLyrics.isNotEmpty) {
      return apiLyrics;
    }

    final prayerLyrics = widget.currentTrack.linkedPrayer?.lyrics.trim();
    if (prayerLyrics != null && prayerLyrics.isNotEmpty) {
      return prayerLyrics;
    }

    return 'Lyrics are not available for this bhajan yet.';
  }

  @override
  void initState() {
    super.initState();
    final lib = BhajanLibraryService.instance;
    _isLiked = lib.isLiked(widget.currentTrack.id) || widget.currentTrack.isLiked;
    _isDownloaded = lib.isDownloaded(widget.currentTrack.id) || widget.currentTrack.isDownloaded;
    _isFavourite = lib.playlists.any((p) => p.tracks.any((t) => t.id == widget.currentTrack.id));

    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    );

    final audio = BhajanAudioService.instance;
    _playerState = audio.playerStateNotifier.value;
    _position = audio.positionNotifier.value;
    _duration = audio.durationNotifier.value;

    if (_playerState == PlayerState.playing) {
      _rotationController.repeat();
    }

    audio.playerStateNotifier.addListener(_onPlayerStateChanged);
    audio.positionNotifier.addListener(_onPositionChanged);
    audio.durationNotifier.addListener(_onDurationChanged);

    _loadTokenAndPlay();
  }

  void _onPlayerStateChanged() {
    if (!mounted) return;
    final state = BhajanAudioService.instance.playerStateNotifier.value;
    setState(() => _playerState = state);
    if (state == PlayerState.playing) {
      _rotationController.repeat();
    } else {
      _rotationController.stop();
    }
  }

  void _onPositionChanged() {
    if (!mounted) return;
    setState(() => _position = BhajanAudioService.instance.positionNotifier.value);
  }

  void _onDurationChanged() {
    if (!mounted) return;
    setState(() => _duration = BhajanAudioService.instance.durationNotifier.value);
  }

  @override
  void dispose() {
    final audio = BhajanAudioService.instance;
    audio.playerStateNotifier.removeListener(_onPlayerStateChanged);
    audio.positionNotifier.removeListener(_onPositionChanged);
    audio.durationNotifier.removeListener(_onDurationChanged);
    _rotationController.dispose();
    _lyricsScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadTokenAndPlay() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token') ?? prefs.getString('token') ?? '';

    final audio = BhajanAudioService.instance;
    final isSameTrack = audio.currentTrack != null &&
        ((audio.currentTrack!.id.isNotEmpty && audio.currentTrack!.id == widget.currentTrack.id) ||
            audio.currentTrack!.title.trim().toLowerCase() == widget.currentTrack.title.trim().toLowerCase());
    if (!isSameTrack) {
      try {
        await audio.playTrack(widget.currentTrack, queue: widget.queue, token: _token);
      } catch (e) {
        _showMessage('Failed to load audio: $e');
      }
    }

    if (_token.isNotEmpty && widget.currentTrack.id.isNotEmpty) {
      _loadBhajanDetails();
      try {
        await ApiService.saveBhajanHistory(_token, widget.currentTrack.id, _position.inSeconds);
      } catch (_) {}
    }
  }

  Future<void> _togglePlayback() async {
    await BhajanAudioService.instance.togglePlayPause();
  }

  Future<void> _loadBhajanDetails() async {
    try {
      final details = await ApiService.getBhajanDetails(_token, widget.currentTrack.id);
      final raw = details['bhajan'];
      final map = raw is Map<String, dynamic> ? raw : details;
      final lyrics = (map['lyrics'] ?? '').toString().trim();
      if (!mounted || lyrics.isEmpty) return;
      setState(() {
        _lyricsFromDetails = lyrics;
      });
    } catch (_) {
      // Keep silent on passive details fetch failures.
    }
  }

  Future<void> _toggleLike() async {
    HapticFeedback.selectionClick();
    final nowLiked = await BhajanLibraryService.instance.toggleLike(
      widget.currentTrack,
      token: _token,
    );
    if (!mounted) return;
    setState(() => _isLiked = nowLiked);
    BhajanLibraryService.showLightSnackBar(
      context,
      nowLiked
          ? '❤️ "${widget.currentTrack.title}" ${LocalizedApiHelper.parse("Added to Liked Bhajans")}'
          : '"${widget.currentTrack.title}" ${LocalizedApiHelper.parse("Removed from Liked Bhajans")}',
      icon: nowLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
    );
  }

  Future<void> _openAddToPlaylist() async {
    HapticFeedback.selectionClick();
    await BhajanLibraryService.showAddToPlaylistSheet(context, widget.currentTrack);
    if (!mounted) return;
    setState(() {
      _isFavourite = BhajanLibraryService.instance.playlists
          .any((p) => p.tracks.any((t) => t.id == widget.currentTrack.id));
    });
  }

  Future<void> _downloadTrack() async {
    final lib = BhajanLibraryService.instance;
    // Do not allow clicking Download a second time if already downloaded or currently downloading
    if (lib.isDownloaded(widget.currentTrack.id) || lib.isDownloading(widget.currentTrack.id)) {
      return;
    }

    HapticFeedback.lightImpact();
    final completed = await lib.downloadTrack(
      widget.currentTrack,
      token: _token,
    );

    if (completed && mounted) {
      setState(() => _isDownloaded = true);
      BhajanLibraryService.showLightSnackBar(
        context,
        '✅ "${widget.currentTrack.title}" ${LocalizedApiHelper.parse("Saved to Offline Downloads")}',
        icon: Icons.download_done_rounded,
      );
    }
  }

  Future<void> _shareTrack() async {
    if (widget.currentTrack.id.isEmpty) {
      _showMessage('Cannot share this track.');
      return;
    }

    // The API call can happen in the background without blocking the UI.
    if (_token.isNotEmpty) {
      ApiService.shareBhajan(_token, widget.currentTrack.id).catchError((_) {
        return <String, dynamic>{};
      });
    }

    final box = context.findRenderObject() as RenderBox?;
    final subject = 'Listen to this beautiful bhajan: ${widget.currentTrack.title}';
    final message =
        '🙏 I am listening to "${widget.currentTrack.title}" by ${widget.currentTrack.singer} on Bharat Pray. Join me in this divine experience!';

    try {
      await AppShareService.shareContent(
        type: 'bhajan',
        id: widget.currentTrack.id,
        title: widget.currentTrack.title,
        subtitle: widget.currentTrack.singer,
        badgeText: 'BHAJAN',
        imageUrls: [widget.currentTrack.imagePath],
        message: message,
        subject: subject,
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      _showMessage('Could not open share sheet.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.outfit()),
        backgroundColor: const Color(0xFFFF7A00),
      ),
    );
  }

  double get _progress {
    return (_duration.inMilliseconds > 0)
        ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;
  }

  double get _effectiveDurationSec {
    if (_duration.inMilliseconds > 0) {
      return _duration.inMilliseconds / 1000.0;
    }
    final parsed = _parseDuration(widget.currentTrack.duration);
    if (parsed != null && parsed.inSeconds > 0) {
      return parsed.inSeconds.toDouble();
    }
    return 240.0;
  }

  List<SyncedLyricLine> get _syncedLyrics =>
      parseSyncedBhajanLyrics(_lyricsText, _effectiveDurationSec);

  Future<void> _seekToSecond(double sec) async {
    final target = Duration(milliseconds: (sec * 1000).round().clamp(0, _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 3600000));
    await BhajanAudioService.instance.seek(target);
    if (mounted) {
      setState(() => _position = target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isPlaying = _playerState == PlayerState.playing;
    final double posSec = _position.inMilliseconds / 1000.0;
    final double durSec = _effectiveDurationSec;
    final syncedLines = _syncedLyrics;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Color(0xFF210D04),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF261005),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF3E1C0A),
                Color(0xFF2B1206),
                Color(0xFF1B0A03),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // ── Royal Top Header + View Pill Switcher ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: _buildHeader(),
                ),

                // ── Main Animated Golden Scroll Stage / Full Synced Lyrics / Up Next ──
                Expanded(
                  child: _activeView == _NowPlayingView.player
                      ? RoyalScrollBhajanStage(
                          title: widget.currentTrack.title,
                          singer: widget.currentTrack.singer,
                          imagePath: widget.currentTrack.imagePath,
                          lyricsLines: syncedLines,
                          positionSec: posSec,
                          durationSec: durSec,
                          isPlaying: isPlaying,
                          onSeekToSecond: _seekToSecond,
                        )
                      : _activeView == _NowPlayingView.lyrics
                          ? _buildFullScrollLyricsView(syncedLines, posSec)
                          : _buildUpNextRoyalView(),
                ),

                // ── Bottom Royal Mahogany & Gold Player Controls Dock ──
                _buildRoyalControlDock(isPlaying),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFFD54F).withValues(alpha: 0.14),
              border: Border.all(
                color: const Color(0xFFFFD54F).withValues(alpha: 0.40),
              ),
            ),
            child: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: Color(0xFFFFE082),
              size: 26,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 40,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF190902).withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFFD4AF37).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                _buildRoyalTabPill('✨ Bhajan', _NowPlayingView.player),
                _buildRoyalTabPill('📜 Lyrics', _NowPlayingView.lyrics),
                _buildRoyalTabPill('🎵 Queue', _NowPlayingView.upNext),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoyalTabPill(String label, _NowPlayingView view) {
    final selected = _activeView == view;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _activeView = view;
          if (view == _NowPlayingView.lyrics) {
            _lastAutoScrolledLyricIndex = -1;
          }
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: selected
                ? const LinearGradient(
                    colors: [Color(0xFFEA580C), Color(0xFFF59E0B)],
                  )
                : null,
          ),
          child: Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected
                  ? Colors.white
                  : const Color(0xFFFFE082).withValues(alpha: 0.72),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoyalControlDock(bool isPlaying) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xFF1B0A03).withValues(alpha: 0.85),
        border: Border.all(
          color: const Color(0xFFD4AF37).withValues(alpha: 0.32),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.40),
            blurRadius: 16,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Action Row: Like / Download / Playlist / Share
          AnimatedBuilder(
            animation: BhajanLibraryService.instance,
            builder: (context, _) {
              final lib = BhajanLibraryService.instance;
              final liked = lib.isLiked(widget.currentTrack.id) || _isLiked;
              final downloading = lib.isDownloading(widget.currentTrack.id);
              final downloadPct = lib.getDownloadPercentage(widget.currentTrack.id);
              final downloaded = lib.isDownloaded(widget.currentTrack.id);
              final inAnyPlaylist = lib.playlists
                  .any((p) => p.tracks.any((t) => t.id == widget.currentTrack.id));

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _royalActionIcon(
                    liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    liked ? 'Liked' : 'Like',
                    color: liked ? const Color(0xFFFF5252) : const Color(0xFFFFE082),
                    onTap: _toggleLike,
                  ),
                  if (downloading)
                    _downloadProgressActionItem(downloadPct)
                  else
                    _royalActionIcon(
                      downloaded ? Icons.download_done_rounded : Icons.download_rounded,
                      downloaded ? 'Saved' : 'Download',
                      color: downloaded ? const Color(0xFF69F0AE) : const Color(0xFFFFE082),
                      onTap: downloaded ? null : _downloadTrack,
                    ),
                  _royalActionIcon(
                    inAnyPlaylist ? Icons.playlist_add_check_rounded : Icons.playlist_add_rounded,
                    'Playlist',
                    color: inAnyPlaylist ? const Color(0xFFFFAB40) : const Color(0xFFFFE082),
                    onTap: _openAddToPlaylist,
                  ),
                  _royalActionIcon(
                    Icons.share_rounded,
                    'Share',
                    color: const Color(0xFFFFE082),
                    onTap: _shareTrack,
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 6),

          // Golden Seek Slider
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: const Color(0xFFF59E0B),
              inactiveTrackColor: const Color(0xFFFFE082).withValues(alpha: 0.22),
              thumbColor: const Color(0xFFFFE082),
              overlayColor: const Color(0xFFF59E0B).withValues(alpha: 0.22),
              trackHeight: 3.4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
            ),
            child: Slider(
              value: _progress,
              min: 0,
              max: 1,
              onChanged: (value) async {
                final targetMs = (value * _effectiveDurationSec * 1000).round();
                final newPos = Duration(milliseconds: targetMs);
                await BhajanAudioService.instance.seek(newPos);
                if (mounted) setState(() => _position = newPos);
              },
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatTime(_position),
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFFFE082).withValues(alpha: 0.8),
                  ),
                ),
                Text(
                  _formatTime(Duration(seconds: _effectiveDurationSec.round())),
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFFFE082).withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),

          // Transport Controls: Prev | Play/Pause | Next
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: Icon(
                  Icons.skip_previous_rounded,
                  size: 36,
                  color: _previousTrack == null
                      ? const Color(0xFFFFE082).withValues(alpha: 0.25)
                      : const Color(0xFFFFE082),
                ),
                onPressed: _previousTrack == null ? null : () => _openTrack(_previousTrack!),
              ),
              const SizedBox(width: 26),
              GestureDetector(
                onTap: _togglePlayback,
                child: Container(
                  height: 62,
                  width: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFB74D), Color(0xFFEA580C)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Icon(
                    isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 36,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 26),
              IconButton(
                icon: Icon(
                  Icons.skip_next_rounded,
                  size: 36,
                  color: _nextTrack == null
                      ? const Color(0xFFFFE082).withValues(alpha: 0.25)
                      : const Color(0xFFFFE082),
                ),
                onPressed: _nextTrack == null ? null : () => _openTrack(_nextTrack!),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _royalActionIcon(
    IconData icon,
    String label, {
    required Color color,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFullScrollLyricsView(List<SyncedLyricLine> lines, double posSec) {
    int activeIdx = -1;
    for (int i = 0; i < lines.length; i++) {
      if (posSec >= lines[i].startSec && posSec < lines[i].endSec) {
        activeIdx = i;
        break;
      }
    }
    if (activeIdx == -1 && lines.isNotEmpty && posSec >= lines.last.startSec) {
      activeIdx = lines.length - 1;
    }

    if (activeIdx >= 0 && activeIdx != _lastAutoScrolledLyricIndex) {
      _lastAutoScrolledLyricIndex = activeIdx;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _activeLyricLineKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            alignment: 0.38,
          );
        }
      });
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF5D2F10), Color(0xFF83481D), Color(0xFF472009)],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.3),
              radius: 1.3,
              colors: [
                Color(0xFFFDF0B8),
                Color(0xFFF4CE72),
                Color(0xFFE09F36),
              ],
            ),
          ),
          child: lines.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _lyricsText,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.notoSerifDevanagari(
                        fontSize: 16,
                        height: 1.8,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF3E1804),
                      ),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  controller: _lyricsScrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 80),
                  child: Column(
                    children: List.generate(lines.length, (idx) {
                      final line = lines[idx];
                      double lineProgress = 0.0;
                      if (posSec >= line.endSec) {
                        lineProgress = 1.0;
                      } else if (posSec > line.startSec) {
                        final span = math.max(0.5, line.endSec - line.startSec);
                        lineProgress = ((posSec - line.startSec) / span).clamp(0.0, 1.0);
                      }
                      final isActive = idx == activeIdx;

                      return GestureDetector(
                        onTap: () => _seekToSecond(line.startSec),
                        child: AnimatedContainer(
                          key: isActive ? _activeLyricLineKey : null,
                          duration: const Duration(milliseconds: 220),
                          width: double.infinity,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: isActive ? 8 : 4,
                          ),
                          decoration: BoxDecoration(
                            color: isActive
                                ? const Color(0xFFFFF8DC).withValues(alpha: 0.55)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            border: isActive
                                ? Border.all(
                                    color: const Color(0xFF8C4A08).withValues(alpha: 0.35),
                                  )
                                : null,
                          ),
                          child: Column(
                            children: [
                              KaraokeWipeText(
                                text: line.primaryText,
                                progress: lineProgress,
                                style: GoogleFonts.notoSerifDevanagari(
                                  fontSize: isActive ? 18.5 : 16,
                                  fontWeight: isActive ? FontWeight.w800 : FontWeight.w700,
                                  height: 1.45,
                                ),
                              ),
                              if (line.secondaryText.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                KaraokeWipeText(
                                  text: line.secondaryText.toUpperCase(),
                                  progress: lineProgress,
                                  style: GoogleFonts.outfit(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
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
    );
  }

  Widget _buildUpNextRoyalView() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: const Color(0xFF1F0C04).withValues(alpha: 0.80),
        border: Border.all(
          color: const Color(0xFFD4AF37).withValues(alpha: 0.30),
        ),
      ),
      child: ListView(
        physics: const BouncingScrollPhysics(),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Up Next',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFFFE082),
                ),
              ),
              Row(
                children: [
                  Text(
                    'Autoplay',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFFFE082).withValues(alpha: 0.75),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: _autoplay,
                    activeThumbColor: Colors.white,
                    activeTrackColor: const Color(0xFFF59E0B),
                    onChanged: (v) => setState(() => _autoplay = v),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_upNext.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Text(
                'No upcoming bhajans in queue.',
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 14,
                  color: const Color(0xFFFFE082).withValues(alpha: 0.65),
                ),
              ),
            )
          else
            ..._upNext.map(
              (track) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: _buildTrackImage(track.imagePath),
                  ),
                ),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                subtitle: Text(
                  track.singer,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: const Color(0xFFFFE082).withValues(alpha: 0.7),
                  ),
                ),
                trailing: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Color(0xFFF59E0B),
                  size: 30,
                ),
                onTap: () => _openTrack(track),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildViewToggle() {
    return Container(
      height: 58,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEAD8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF1D9C1)),
      ),
      child: Row(
        children: [
          _buildToggleButton(label: 'Player', view: _NowPlayingView.player),
          _buildToggleButton(label: 'Lyrics', view: _NowPlayingView.lyrics),
        ],
      ),
    );
  }

  Widget _buildToggleButton({
    required String label,
    required _NowPlayingView view,
  }) {
    final isSelected = _activeView == view;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _activeView = view),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFFF7B0F) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : const Color(0xFF8E5A2A),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayerView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final coverSize = (width * 0.72).clamp(230.0, 310.0); // Reduced size by 10%
        final horizontalPadding = width < 360 ? 16.0 : 24.0;
        final bottomSafePadding = MediaQuery.of(context).padding.bottom;

        return NotificationListener<ScrollUpdateNotification>(
          onNotification: (notification) {
            if (!_showUpNext && notification.metrics.pixels > 90) {
              setState(() {
                _showUpNext = true;
              });
            }
            return false;
          },
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(horizontalPadding, 0, horizontalPadding, 30 + bottomSafePadding),
            children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: coverSize,
                height: coverSize,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFFF1D9C1),
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF7700).withValues(alpha: 0.10),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: _buildTrackImage(
                    widget.currentTrack.imagePath,
                    fallbackIconSize: 52,
                    fallbackColor: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              widget.currentTrack.title,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF2E2A36),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.currentTrack.singer,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF2E2A36).withValues(alpha: 0.58),
              ),
            ),
            const SizedBox(height: 16),
            AnimatedBuilder(
              animation: BhajanLibraryService.instance,
              builder: (context, _) {
                final lib = BhajanLibraryService.instance;
                final liked = lib.isLiked(widget.currentTrack.id) || _isLiked;
                final downloading = lib.isDownloading(widget.currentTrack.id);
                final downloadPct = lib.getDownloadPercentage(widget.currentTrack.id);
                final downloaded = lib.isDownloaded(widget.currentTrack.id);
                final inAnyPlaylist = lib.playlists
                    .any((p) => p.tracks.any((t) => t.id == widget.currentTrack.id));

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _actionItem(
                      liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      liked
                          ? LocalizedApiHelper.parse('Liked')
                          : LocalizedApiHelper.parse('Like'),
                      iconColor: liked ? const Color(0xFFFF3B30) : const Color(0xFF8E7963),
                      textColor: liked ? const Color(0xFFFF3B30) : const Color(0xFF8E7963),
                      onTap: _toggleLike,
                    ),
                    if (downloading)
                      _downloadProgressActionItem(downloadPct)
                    else
                      _actionItem(
                        downloaded ? Icons.download_done_rounded : Icons.download_rounded,
                        downloaded
                            ? LocalizedApiHelper.parse('Downloaded')
                            : LocalizedApiHelper.parse('Download'),
                        iconColor: downloaded ? const Color(0xFF4CAF50) : const Color(0xFF8E7963),
                        textColor: downloaded ? const Color(0xFF4CAF50) : const Color(0xFF8E7963),
                        onTap: downloaded ? null : _downloadTrack,
                      ),
                    _actionItem(
                      inAnyPlaylist ? Icons.playlist_add_check_rounded : Icons.playlist_add_rounded,
                      LocalizedApiHelper.parse('Add to Playlist'),
                      iconColor: inAnyPlaylist ? const Color(0xFFFF7B0F) : const Color(0xFF8E7963),
                      textColor: inAnyPlaylist ? const Color(0xFFFF7B0F) : const Color(0xFF8E7963),
                      onTap: _openAddToPlaylist,
                    ),
                    _actionItem(
                      Icons.share_rounded,
                      LocalizedApiHelper.parse('Share'),
                      onTap: _shareTrack,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: const Color(0xFFFF7B0F),
                inactiveTrackColor: const Color(0xFFE6D4C1),
                thumbColor: const Color(0xFFFF7B0F),
                trackHeight: 3.2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: _progress,
                min: 0,
                max: 1,
                onChanged: (value) async {
                  final newPosition = Duration(seconds: (value * _duration.inSeconds).round());
                  await BhajanAudioService.instance.seek(newPosition);
                  setState(() => _position = newPosition);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatTime(_position),
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF2E2A36).withValues(alpha: 0.62),
                    ),
                  ),
                  Text(
                    _formatTime(_duration),
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF2E2A36).withValues(alpha: 0.62),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.skip_previous_rounded,
                    size: 44,
                    color: _previousTrack == null
                        ? const Color(0xFF2E2A36).withValues(alpha: 0.28)
                        : const Color(0xFF2E2A36),
                  ),
                  onPressed: _previousTrack == null ? null : () => _openTrack(_previousTrack!),
                ),
                const SizedBox(width: 32),
                InkWell(
                  borderRadius: BorderRadius.circular(44),
                  onTap: _togglePlayback,
                  child: Container(
                    height: 84,
                    width: 84,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFFF7B0F),
                    ),
                    child: Icon(
                      _playerState == PlayerState.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 44,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 32),
                IconButton(
                  icon: Icon(
                    Icons.skip_next_rounded,
                    size: 44,
                    color: _nextTrack == null
                        ? const Color(0xFF2E2A36).withValues(alpha: 0.28)
                        : const Color(0xFF2E2A36),
                  ),
                  onPressed: _nextTrack == null ? null : () => _openTrack(_nextTrack!),
                ),
              ],
            ),
            const SizedBox(height: 28),
            if (_showUpNext) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Up Next',
                    style: GoogleFonts.outfit(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF2E2A36),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Swipe up to view',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF2E2A36).withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ..._upNext.map(_buildUpNextItem),
              if (_upNext.isEmpty)
                Text(
                  'No upcoming tracks.',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    color: const Color(0xFF2E2A36).withValues(alpha: 0.6),
                  ),
                ),
              const SizedBox(height: 36),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Autoplay',
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF2E2A36).withValues(alpha: 0.65),
                    ),
                  ),
                  Switch(
                    value: _autoplay,
                    activeThumbColor: Colors.white,
                    activeTrackColor: const Color(0xFFFF7B0F),
                    inactiveThumbColor: Colors.white,
                    inactiveTrackColor: const Color(0xFFD8C4AF),
                    onChanged: (value) => setState(() => _autoplay = value),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'Scroll to show Up Next',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF2E2A36).withValues(alpha: 0.42),
                  ),
                ),
              ),
              const SizedBox(height: 40),
            ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildLyricsView() {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      children: [
        const SizedBox(height: 8),
        Text(
          'Govind Bolo Hari Gopal Bolo' == widget.currentTrack.title
              ? '༄༅།།'
              : 'ॐ',
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 18,
            color: const Color(0xFFD8B892),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          widget.currentTrack.title,
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF2E2A36),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.currentTrack.singer,
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF2E2A36).withValues(alpha: 0.58),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: Divider(color: Color(0xFFDDC9B3), thickness: 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'ॐ',
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  color: const Color(0xFFB48B61),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Expanded(child: Divider(color: Color(0xFFDDC9B3), thickness: 1)),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          _lyricsText,
          textAlign: TextAlign.center,
          style: GoogleFonts.outfit(
            fontSize: 15,
            height: 1.8,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF2E2A36),
          ),
        ),
        const SizedBox(height: 30),
        Container(
          height: 90,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: [
                const Color(0xFFFFE8D6).withValues(alpha: 0),
                const Color(0xFFF4DDBF).withValues(alpha: 0.6),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          alignment: Alignment.bottomCenter,
          child: Icon(
            Icons.temple_hindu_rounded,
            color: const Color(0xFFD4B28C).withValues(alpha: 0.6),
            size: 48,
          ),
        ),
      ],
    );
  }

  Widget _buildLyricsMiniPlayer() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0E0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3E4D6)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 46,
              height: 46,
              child: _buildTrackImage(widget.currentTrack.imagePath),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.currentTrack.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF2E2A36),
                  ),
                ),
                Text(
                  widget.currentTrack.singer,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: const Color(0xFF2E2A36).withValues(alpha: 0.56),
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _togglePlayback,
            child: Container(
              height: 34,
              width: 34,
              decoration: const BoxDecoration(
                color: Color(0xFFFF7B0F),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _playerState == PlayerState.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.playlist_add_rounded, color: Color(0xFFBD8A57), size: 22),
        ],
      ),
    );
  }

  Widget _downloadProgressActionItem(int percentage) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Column(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: (percentage / 100.0).clamp(0.02, 1.0),
                  strokeWidth: 2.4,
                  backgroundColor: const Color(0xFFEBD7C2),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFF7B0F)),
                ),
                const Icon(
                  Icons.arrow_downward_rounded,
                  size: 12,
                  color: Color(0xFFFF7B0F),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 74,
            child: Text(
              '$percentage%',
              textAlign: TextAlign.center,
              maxLines: 1,
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFFF7B0F),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionItem(
    IconData icon,
    String label, {
    required VoidCallback? onTap,
    Color? iconColor,
    Color? textColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          children: [
            Icon(icon, size: 23, color: iconColor ?? const Color(0xFF8E7963)),
            const SizedBox(height: 4),
            SizedBox(
              width: 74,
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textColor ?? const Color(0xFF8E7963),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpNextItem(BhajanTrackItem track) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3E4D6)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 44,
            height: 44,
            child: _buildTrackImage(
              track.imagePath,
              fallbackIconSize: 22,
              fallbackColor: const Color(0xFFFFF1E5),
            ),
          ),
        ),
        title: Text(
          track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF2E2A36),
          ),
        ),
        subtitle: Text(
          track.singer,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 12.5,
            color: const Color(0xFF2E2A36).withValues(alpha: 0.56),
          ),
        ),
        trailing: const Icon(Icons.queue_music_rounded, color: Color(0xFFAF957C), size: 22),
        onTap: () => _openTrack(track),
      ),
    );
  }

  Widget _buildTrackImage(
    String imagePath, {
    double fallbackIconSize = 64,
    Color fallbackColor = const Color(0xFFFFF7EF),
  }) {
    String cleanPath = imagePath.trim();
    if (cleanPath.contains('data:image')) {
      final dataIdx = cleanPath.indexOf('data:image');
      cleanPath = cleanPath.substring(dataIdx);
    }

    if (cleanPath.startsWith('data:image')) {
      try {
        final commaIdx = cleanPath.indexOf(',');
        final base64Str = commaIdx != -1 ? cleanPath.substring(commaIdx + 1) : cleanPath;
        final cleanBase64 = base64Str.replaceAll(RegExp(r'\s+'), '');
        final bytes = base64Decode(cleanBase64);
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, error, stackTrace) => _fallbackTrackImage(fallbackIconSize, fallbackColor),
        );
      } catch (_) {
        return _fallbackTrackImage(fallbackIconSize, fallbackColor);
      }
    }

    if (cleanPath.startsWith('http://') || cleanPath.startsWith('https://')) {
      return Image.network(
        cleanPath,
        fit: BoxFit.cover,
        errorBuilder: (_, error, stackTrace) => _fallbackTrackImage(fallbackIconSize, fallbackColor),
      );
    }

    if (cleanPath.startsWith('assets/')) {
      return Image.asset(
        cleanPath,
        fit: BoxFit.cover,
        errorBuilder: (_, error, stackTrace) => _fallbackTrackImage(fallbackIconSize, fallbackColor),
      );
    }

    try {
      final file = File(cleanPath);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (_, error, stackTrace) => _fallbackTrackImage(fallbackIconSize, fallbackColor),
        );
      }
    } catch (_) {}

    return _fallbackTrackImage(fallbackIconSize, fallbackColor);
  }

  Widget _fallbackTrackImage(double iconSize, Color bgColor) {
    return Container(
      color: bgColor,
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.music_note_rounded,
            color: const Color(0xFFFF7B0F),
            size: iconSize,
          ),
          const SizedBox(height: 6),
          Text(
            'Bhajan',
            style: GoogleFonts.outfit(
              fontSize: iconSize > 40 ? 15 : 12,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFFF7B0F),
            ),
          ),
        ],
      ),
    );
  }

}

enum _NowPlayingView {
  player,
  lyrics,
  upNext,
}

class _BhajanBackButton extends StatelessWidget {
  final VoidCallback onTap;

  static const String _backArrowSvg = '<svg width="15" height="15" viewBox="0 0 15 15" fill="none" xmlns="http://www.w3.org/2000/svg">'
      '<path d="M2.87301 8.24994L8.56917 13.9461L7.49996 14.9999L0 7.49996L7.49996 0L8.56917 1.05382L2.87301 6.74998H14.9999V8.24994H2.87301Z" fill="#C8A882"/>'
      '</svg>';

  const _BhajanBackButton({
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFC8A882), width: 1.0),
        ),
        child: Center(
          child: SvgPicture.string(
            _backArrowSvg,
            width: 15,
            height: 15,
          ),
        ),
      ),
    );
  }
}
