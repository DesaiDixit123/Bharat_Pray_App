import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/jap_models.dart';
import '../../models/jap_theme_config.dart';
import '../../services/jap_voice_service.dart';

class _VoiceEffectOption {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final double rate;

  const _VoiceEffectOption({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.rate,
  });
}

/// Pre-Chant Setup Popup shown when tapping "Chant" on any Jap card (Admin or Custom):
/// 1. Select 1 Image from up to 6 uploaded images (with small previews)
/// 2. Select Voice Effect (with live audio preview)
/// 3. Select Background Instrumental Song (Admin-uploaded multiple tracks + presets, with preview)
class JapPreChantSetupSheet extends StatefulWidget {
  final JapConfig entry;

  const JapPreChantSetupSheet({super.key, required this.entry});

  static Future<JapPreChantSelection?> show(BuildContext context, JapConfig entry) {
    return showModalBottomSheet<JapPreChantSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => JapPreChantSetupSheet(entry: entry),
    );
  }

  @override
  State<JapPreChantSetupSheet> createState() => _JapPreChantSetupSheetState();
}

class _JapPreChantSetupSheetState extends State<JapPreChantSetupSheet> {
  static const List<_VoiceEffectOption> _voiceEffects = [
    _VoiceEffectOption(
      id: 'deep_meditative',
      title: 'Deep Stretched Chant',
      subtitle: 'Slow sustained voice until reveal',
      icon: Icons.self_improvement_rounded,
      rate: 0.65,
    ),
    _VoiceEffectOption(
      id: 'temple_echo',
      title: 'Temple Echo',
      subtitle: 'Sacred garbhagriha reverb resonance',
      icon: Icons.temple_hindu_rounded,
      rate: 0.72,
    ),
    _VoiceEffectOption(
      id: 'soft_calm',
      title: 'Soft & Calm',
      subtitle: 'Gentle peaceful devotional flow',
      icon: Icons.spa_rounded,
      rate: 0.78,
    ),
    _VoiceEffectOption(
      id: 'natural',
      title: 'Natural Voice',
      subtitle: 'Clear crisp temple pronunciation',
      icon: Icons.record_voice_over_rounded,
      rate: 0.88,
    ),
  ];

  late final JapThemeConfig _theme;
  late final List<String> _imageChoices;
  late final List<JapVoiceOption> _customVoiceChoices;
  late final List<JapBackgroundSong> _songChoices;

  int _selectedImageIndex = 0;
  String _selectedRevealEffectId = 'cinematic';
  int _selectedCustomVoiceIndex = 0;
  String _selectedVoiceEffectId = 'deep_meditative';
  int _selectedSongIndex = 0; // 0 = first song (or Off if none)

  final AudioPlayer _previewPlayer = AudioPlayer();
  final AudioPlayer _echoPreviewPlayer = AudioPlayer();
  String? _playingKey; // 'voice:<id>' or 'song:<idx>'

  @override
  void initState() {
    super.initState();
    _theme = JapThemeConfig.resolveFromEntry(
      name: widget.entry.displayName.isNotEmpty ? widget.entry.displayName : widget.entry.name,
      shlokText: widget.entry.mantraText.isNotEmpty ? widget.entry.mantraText : widget.entry.shlokText,
    );

    final initialShape = (widget.entry.particleShape ?? '').toLowerCase();
    _selectedRevealEffectId =
        (initialShape == 'dhup' || initialShape == 'dhoop_smoke_reveal')
            ? 'dhup'
            : 'cinematic';

    // 1. Collect up to 6 image choices
    final imgs = <String>[];
    for (final u in widget.entry.darshanImages) {
      if (u.trim().isNotEmpty && !imgs.contains(u.trim())) {
        imgs.add(u.trim());
      }
    }
    if (imgs.isEmpty) {
      if (widget.entry.darshanImageUrl.isNotEmpty) {
        imgs.add(widget.entry.darshanImageUrl);
      } else {
        imgs.add(_theme.coverAsset);
      }
    }
    _imageChoices = imgs.take(6).toList();

    // 1B. Collect Admin/Client uploaded voice options (e.g. WhatsApp & YouTube Ram chants)
    _customVoiceChoices = widget.entry.voiceOptions
        .where((v) => v.audioUrl.trim().isNotEmpty || v.assetPath.trim().isNotEmpty)
        .toList();

    // 2. Collect Admin-uploaded multiple instrumental songs + bundled fallback + Off
    final songs = <JapBackgroundSong>[];
    for (final s in widget.entry.backgroundSongs) {
      if (s.url.trim().isNotEmpty) songs.add(s);
    }
    if (songs.isEmpty) {
      songs.add(JapBackgroundSong(name: '${_theme.deityName} Instrumental Dhun', url: _theme.backgroundMusicAsset));
    }
    songs.add(const JapBackgroundSong(name: 'No Background Music (Off)', url: ''));
    _songChoices = songs;

    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingKey = null);
    });
  }

  @override
  void dispose() {
    _previewPlayer.stop();
    _echoPreviewPlayer.stop();
    _previewPlayer.dispose();
    _echoPreviewPlayer.dispose();
    super.dispose();
  }

  Future<void> _stopPreview() async {
    await _previewPlayer.stop();
    await _echoPreviewPlayer.stop();
    if (mounted) setState(() => _playingKey = null);
  }

  Future<void> _previewCustomVoice(int idx, JapVoiceOption voiceOpt) async {
    final key = 'cvoice:$idx';
    if (_playingKey == key) {
      await _stopPreview();
      return;
    }
    await _stopPreview();
    setState(() => _playingKey = key);
    try {
      await _previewPlayer.setPlaybackRate(1.0);
      await _previewPlayer.setVolume(1.0);
      final url = voiceOpt.audioUrl;
      if (url.startsWith('http://') || url.startsWith('https://')) {
        await _previewPlayer.play(UrlSource(url));
      } else if (voiceOpt.assetPath.isNotEmpty) {
        await _previewPlayer.play(AssetSource(voiceOpt.assetPath.replaceFirst('assets/', '')));
      } else if (url.isNotEmpty) {
        await _previewPlayer.play(DeviceFileSource(url));
      }
    } catch (e) {
      debugPrint('[JapPreChantSetupSheet] Custom voice preview error: $e');
      if (mounted) setState(() => _playingKey = null);
    }
  }

  Future<void> _previewVoiceEffect(_VoiceEffectOption eff) async {
    final key = 'voice:${eff.id}';
    if (_playingKey == key) {
      await _stopPreview();
      return;
    }
    await _stopPreview();
    setState(() => _playingKey = key);

    try {
      final voiceService = JapVoiceService();
      final voiceId = await voiceService.loadSelectedVoiceId();
      final mantra = widget.entry.voiceText.isNotEmpty ? widget.entry.voiceText : _theme.mantraText;
      final clipPath = await voiceService.prepareChantClip(mantra, voiceId);

      final Source src = (clipPath != null && clipPath.isNotEmpty)
          ? DeviceFileSource(clipPath)
          : AssetSource(_theme.audioAsset.replaceFirst('assets/', ''));

      await _previewPlayer.setPlaybackRate(eff.rate);
      await _previewPlayer.setVolume(eff.id == 'soft_calm' ? 0.75 : 1.0);
      await _previewPlayer.play(src);

      // Subtle layered temple echo tail for echo / stretched effects
      if (eff.id == 'temple_echo' || eff.id == 'deep_meditative') {
        Future.delayed(const Duration(milliseconds: 220), () async {
          if (!mounted || _playingKey != key) return;
          try {
            await _echoPreviewPlayer.setPlaybackRate(eff.rate);
            await _echoPreviewPlayer.setVolume(0.32);
            await _echoPreviewPlayer.play(src);
          } catch (_) {}
        });
      }
    } catch (e) {
      debugPrint('[JapPreChantSetupSheet] Voice preview error: $e');
      if (mounted) setState(() => _playingKey = null);
    }
  }

  Future<void> _previewSong(int idx, JapBackgroundSong song) async {
    if (song.url.isEmpty) return;
    final key = 'song:$idx';
    if (_playingKey == key) {
      await _stopPreview();
      return;
    }
    await _stopPreview();
    setState(() => _playingKey = key);

    try {
      await _previewPlayer.setPlaybackRate(1.0);
      await _previewPlayer.setVolume(0.75);
      if (song.url.startsWith('http://') || song.url.startsWith('https://')) {
        await _previewPlayer.play(UrlSource(song.url));
      } else if (song.url.startsWith('assets/')) {
        await _previewPlayer.play(AssetSource(song.url.replaceFirst('assets/', '')));
      } else {
        await _previewPlayer.play(DeviceFileSource(song.url));
      }
    } catch (e) {
      debugPrint('[JapPreChantSetupSheet] Song preview error: $e');
      if (mounted) setState(() => _playingKey = null);
    }
  }

  Widget _buildThumbnailImage(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Image.asset(_theme.coverAsset, fit: BoxFit.cover),
      );
    }
    if (url.startsWith('assets/')) {
      return Image.asset(url, fit: BoxFit.cover);
    }
    return Image.file(
      File(url),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Image.asset(_theme.coverAsset, fit: BoxFit.cover),
    );
  }

  Widget _buildRevealEffectCard({
    required String id,
    required String emoji,
    required String title,
    required String subtitle,
  }) {
    final bool selected = _selectedRevealEffectId == id;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedRevealEffectId = id);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF8EC) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? const Color(0xFFFF7700) : const Color(0xFFEBE2D5),
            width: selected ? 1.8 : 1.0,
          ),
          boxShadow: selected
              ? [BoxShadow(color: const Color(0xFFFF7700).withValues(alpha: 0.14), blurRadius: 8)]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(emoji, style: const TextStyle(fontSize: 20)),
                if (selected)
                  const Icon(Icons.check_circle_rounded, color: Color(0xFFFF7700), size: 18),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? const Color(0xFFD97706) : const Color(0xFF2E2A36),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 10.5,
                color: const Color(0xFF7B6B5A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.86;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: Color(0xFFFFFCF7),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            width: 44,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE5D7C4),
              borderRadius: BorderRadius.circular(4),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 14, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFF7700), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.entry.displayName.isNotEmpty ? widget.entry.displayName : widget.entry.name} • Chant Setup',
                        style: GoogleFonts.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF2E2A36),
                        ),
                      ),
                      Text(
                        'Choose Image, Reveal Effect, Voice & Instrumental',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          color: const Color(0xFF7B6B5A),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF6B5843)),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: Color(0xFFF0E6D8)),

          // Scrollable 3 Sections
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── SECTION 1: SELECT IMAGE (1 from up to 6) ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '1. Select Darshan Image',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF3E1F07),
                        ),
                      ),
                      Text(
                        '${_imageChoices.length} Available (Pick 1)',
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 108,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _imageChoices.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final selected = idx == _selectedImageIndex;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedImageIndex = idx);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 78,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected ? const Color(0xFFFF7700) : const Color(0xFFE5D7C4),
                                width: selected ? 2.6 : 1.2,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFFFF7700).withValues(alpha: 0.30),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      )
                                    ]
                                  : null,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11.5),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _buildThumbnailImage(_imageChoices[idx]),
                                  if (selected)
                                    Positioned(
                                      top: 5,
                                      right: 5,
                                      child: Container(
                                        width: 20,
                                        height: 20,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFFF7700),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 13),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ── SECTION 2: SELECT REVEAL EFFECT ──
                  Text(
                    '2. Select Reveal Effect',
                    style: GoogleFonts.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF3E1F07),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildRevealEffectCard(
                          id: 'cinematic',
                          emoji: '🕉️',
                          title: 'Divine Reveal',
                          subtitle: 'Golden glow & flying mantra',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildRevealEffectCard(
                          id: 'dhup',
                          emoji: '🪔',
                          title: 'Dhoop Smoke',
                          subtitle: 'Sacred temple incense smoke',
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // ── SECTION 3: SELECT VOICE (Uploaded Voices if present, else Voice Effects) ──
                  Text(
                    _customVoiceChoices.isNotEmpty ? '3. Select Chant Voice' : '3. Select Voice Effect',
                    style: GoogleFonts.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF3E1F07),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_customVoiceChoices.isNotEmpty)
                    ...List.generate(_customVoiceChoices.length, (idx) {
                      final vOpt = _customVoiceChoices[idx];
                      final selected = idx == _selectedCustomVoiceIndex;
                      final isPlaying = _playingKey == 'cvoice:$idx';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: selected ? const Color(0xFFFFF8EC) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? const Color(0xFFFF7700) : const Color(0xFFEBE2D5),
                            width: selected ? 1.6 : 1.0,
                          ),
                        ),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedCustomVoiceIndex = idx);
                          },
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: selected ? const Color(0xFFFF7700) : const Color(0xFFFFF3E0),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.record_voice_over_rounded,
                              size: 18,
                              color: selected ? Colors.white : const Color(0xFFD97706),
                            ),
                          ),
                          title: Text(
                            vOpt.name,
                            style: GoogleFonts.outfit(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF2E2A36),
                            ),
                          ),
                          subtitle: Text(
                            vOpt.title.isNotEmpty ? vOpt.title : vOpt.description,
                            style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF7B6B5A)),
                          ),
                          trailing: IconButton(
                            onPressed: () => _previewCustomVoice(idx, vOpt),
                            icon: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: isPlaying ? const Color(0xFFFF7700) : const Color(0xFFFFF3E0),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                size: 18,
                                color: isPlaying ? Colors.white : const Color(0xFFD97706),
                              ),
                            ),
                          ),
                        ),
                      );
                    })
                  else
                    ..._voiceEffects.map((eff) {
                    final selected = eff.id == _selectedVoiceEffectId;
                    final isPlaying = _playingKey == 'voice:${eff.id}';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: selected ? const Color(0xFFFFF8EC) : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? const Color(0xFFFF7700) : const Color(0xFFEBE2D5),
                          width: selected ? 1.6 : 1.0,
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedVoiceEffectId = eff.id);
                        },
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: selected ? const Color(0xFFFF7700) : const Color(0xFFFFF3E0),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(eff.icon, size: 18, color: selected ? Colors.white : const Color(0xFFD97706)),
                        ),
                        title: Text(
                          eff.title,
                          style: GoogleFonts.outfit(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF2E2A36),
                          ),
                        ),
                        subtitle: Text(
                          eff.subtitle,
                          style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF7B6B5A)),
                        ),
                        trailing: IconButton(
                          onPressed: () => _previewVoiceEffect(eff),
                          icon: Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: isPlaying ? const Color(0xFFFF7700) : const Color(0xFFFFF3E0),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                              size: 18,
                              color: isPlaying ? Colors.white : const Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),

                  const SizedBox(height: 14),

                  // ── SECTION 4: SELECT BACKGROUND INSTRUMENTAL SONG (with Preview ▶) ──
                  Text(
                    '4. Background Instrumental Song',
                    style: GoogleFonts.outfit(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF3E1F07),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...List.generate(_songChoices.length, (idx) {
                    final song = _songChoices[idx];
                    final selected = idx == _selectedSongIndex;
                    final isPlaying = _playingKey == 'song:$idx';
                    final isOff = song.url.isEmpty;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: selected ? const Color(0xFFFFF8EC) : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? const Color(0xFFFF7700) : const Color(0xFFEBE2D5),
                          width: selected ? 1.6 : 1.0,
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedSongIndex = idx);
                        },
                        leading: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: selected ? const Color(0xFFFF7700) : const Color(0xFFFFF3E0),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isOff ? Icons.volume_off_rounded : Icons.music_note_rounded,
                            size: 17,
                            color: selected ? Colors.white : const Color(0xFFD97706),
                          ),
                        ),
                        title: Text(
                          song.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF2E2A36),
                          ),
                        ),
                        trailing: isOff
                            ? (selected
                                ? const Icon(Icons.check_circle_rounded, color: Color(0xFFFF7700), size: 20)
                                : null)
                            : IconButton(
                                onPressed: () => _previewSong(idx, song),
                                icon: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: isPlaying ? const Color(0xFFFF7700) : const Color(0xFFFFF3E0),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                    size: 18,
                                    color: isPlaying ? Colors.white : const Color(0xFFD97706),
                                  ),
                                ),
                              ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          // Start Chant Button
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    await _stopPreview();
                    if (!context.mounted) return;
                    final chosenSong = _songChoices[_selectedSongIndex];
                    final chosenVoiceUrl = _customVoiceChoices.isNotEmpty
                        ? _customVoiceChoices[_selectedCustomVoiceIndex].audioUrl
                        : null;
                    Navigator.pop(
                      context,
                      JapPreChantSelection(
                        selectedImageUrl: _imageChoices[_selectedImageIndex],
                        revealEffectId: _selectedRevealEffectId,
                        voiceEffectId: _selectedVoiceEffectId,
                        selectedVoiceAudioUrl: chosenVoiceUrl,
                        backgroundSongUrl: chosenSong.url.isNotEmpty ? chosenSong.url : null,
                        backgroundSongName: chosenSong.name,
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF7700),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 3,
                  ),
                  icon: const Icon(Icons.play_circle_fill_rounded, size: 22),
                  label: Text(
                    'Start Chant 🙏',
                    style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
