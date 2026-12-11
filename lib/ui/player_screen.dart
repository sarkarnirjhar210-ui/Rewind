import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/media_models.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';

class PlayerScreen extends StatefulWidget {
  final RewindController controller;
  const PlayerScreen({super.key, required this.controller});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  bool _showControls = true;
  bool _showInspector = false;
  int _inspectorTab = 0; // 0: Subtitles, 1: Audio/EQ, 2: Video, 3: Playback
  Timer? _hideTimer;

  // YouTube-style double-tap skip indicator
  int _doubleTapSide = 0; // -1 left, +1 right
  int _doubleTapSeconds = 0;
  Timer? _doubleTapTimer;

  // Long-press 2.0x hold speed-up
  double? _savedSpeedBeforeHold;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (Platform.isIOS || Platform.isAndroid) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    _scheduleHideControls();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _doubleTapTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (Platform.isIOS || Platform.isAndroid) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_showInspector && widget.controller.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _triggerDoubleTapSeek(int side) {
    final c = widget.controller;
    if (!c.settings.doubleTapToSkip) return;
    final step = c.settings.skipDurationSeconds.round();
    c.skipBy(side < 0 ? -step.toDouble() : step.toDouble());
    setState(() {
      if (_doubleTapSide == side) {
        _doubleTapSeconds += step;
      } else {
        _doubleTapSide = side;
        _doubleTapSeconds = step;
      }
    });
    _doubleTapTimer?.cancel();
    _doubleTapTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() {
          _doubleTapSide = 0;
          _doubleTapSeconds = 0;
        });
      }
    });
  }

  BoxFit get _videoBoxFit {
    switch (widget.controller.aspectMode) {
      case 'Fill / Crop':
        return BoxFit.cover;
      case 'Stretch Full':
        return BoxFit.fill;
      default:
        return BoxFit.contain;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final p = c.paletteFor(Brightness.dark);
        final item = c.currentItem;

        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              // Native libmpv GPU Video Surface
              Positioned.fill(
                child: Video(
                  controller: c.videoController,
                  controls: NoVideoControls,
                  fit: _videoBoxFit,
                ),
              ),

              // Gesture Layer: Tap HUD, Double-Tap ±10s, Long-Press 2.0x
              Positioned.fill(
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          setState(() => _showControls = !_showControls);
                          if (_showControls) _scheduleHideControls();
                        },
                        onDoubleTap: () => _triggerDoubleTapSeek(-1),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          setState(() => _showControls = !_showControls);
                          if (_showControls) _scheduleHideControls();
                        },
                        onLongPressStart: (_) {
                          if (c.settings.longTouchToSpeedUp && c.isPlaying) {
                            _savedSpeedBeforeHold = c.playbackSpeed;
                            c.setPlaybackSpeed(2.0);
                          }
                        },
                        onLongPressEnd: (_) {
                          if (_savedSpeedBeforeHold != null) {
                            c.setPlaybackSpeed(_savedSpeedBeforeHold!);
                            _savedSpeedBeforeHold = null;
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          setState(() => _showControls = !_showControls);
                          if (_showControls) _scheduleHideControls();
                        },
                        onDoubleTap: () => _triggerDoubleTapSeek(1),
                      ),
                    ),
                  ],
                ),
              ),

              // Clean YouTube-style Double-Tap Skip Overlay (no circular backdrop)
              if (_doubleTapSide != 0)
                Align(
                  alignment: _doubleTapSide < 0 ? Alignment.centerLeft : Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 64),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(
                            3,
                            (_) => Icon(
                              _doubleTapSide < 0
                                  ? Icons.fast_rewind_rounded
                                  : Icons.fast_forward_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$_doubleTapSeconds seconds',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Top Floating Liquid Glass Bar
              if (_showControls)
                Positioned(
                  top: 18,
                  left: 20,
                  right: 20,
                  child: RewindGlassBox(
                    borderRadius: 12,
                    enabled: c.settings.enableLiquidGlass,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: p.accentPrimary,
                            foregroundColor: p.onAccent,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                          icon: const Icon(Icons.chevron_left_rounded, size: 18),
                          label: const Text('Library', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 12),
                        RewindCassetteLogo(height: 18, accentColor: p.accentPrimary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item?.displayTitle(optimised: c.settings.optimiseItemNamesForDisplay) ?? 'Rewind Player',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (c.sleepTimerSecondsLeft != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Chip(
                              label: Text(
                                formatTimestamp(Duration(seconds: c.sleepTimerSecondsLeft!)),
                                style: const TextStyle(fontSize: 11, color: Colors.white),
                              ),
                              backgroundColor: Colors.white.withOpacity(0.14),
                            ),
                          ),
                        IconButton(
                          onPressed: () => setState(() => _showInspector = !_showInspector),
                          icon: Icon(
                            Icons.tune_rounded,
                            color: _showInspector ? p.accentPrimary : Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Bottom Floating Liquid Glass Transport + Seek Bar
              if (_showControls)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 18,
                  child: RewindGlassBox(
                    borderRadius: 12,
                    enabled: c.settings.enableLiquidGlass,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: c.previousTrack,
                          icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                        ),
                        InkWell(
                          onTap: c.togglePlayPause,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 38,
                            height: 34,
                            decoration: BoxDecoration(
                              color: p.accentPrimary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: p.onAccent,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: c.nextTrack,
                          icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                        ),
                        IconButton(
                          onPressed: () => c.skipBy(-c.settings.skipDurationSeconds),
                          icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
                        ),
                        IconButton(
                          onPressed: () => c.skipBy(c.settings.skipDurationSeconds),
                          icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatTimestamp(c.position),
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                        Expanded(
                          child: Slider(
                            value: c.duration.inMilliseconds > 0
                                ? c.position.inMilliseconds.clamp(0, c.duration.inMilliseconds).toDouble()
                                : 0,
                            max: c.duration.inMilliseconds > 0 ? c.duration.inMilliseconds.toDouble() : 1,
                            activeColor: p.accentPrimary,
                            inactiveColor: Colors.white24,
                            onChanged: (v) => c.seekTo(Duration(milliseconds: v.round())),
                          ),
                        ),
                        Text(
                          formatTimestamp(c.duration),
                          style: const TextStyle(color: Colors.white70, fontSize: 11, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: () => setState(() {
                            _inspectorTab = 1;
                            _showInspector = !_showInspector;
                          }),
                          icon: const Icon(Icons.equalizer_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),

              // Right-Side Inspector Drawer (Subtitles, Audio/EQ, Video, Playback)
              if (_showInspector)
                Positioned(
                  top: 76,
                  right: 20,
                  bottom: 84,
                  width: 340,
                  child: RewindGlassBox(
                    borderRadius: 14,
                    enabled: c.settings.enableLiquidGlass,
                    padding: const EdgeInsets.all(14),
                    child: _buildInspectorPanel(c, p),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInspectorPanel(RewindController c, RewindThemePalette p) {
    final tabs = ['Subtitles', 'Audio', 'Video', 'Playback'];
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _inspectorTab = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: _inspectorTab == i ? p.accentPrimary : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      tabs[i],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _inspectorTab == i ? p.onAccent : Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: SingleChildScrollView(
            child: _inspectorTab == 0
                ? _buildSubtitlesTab(c, p)
                : _inspectorTab == 1
                    ? _buildAudioEQTab(c, p)
                    : _inspectorTab == 2
                        ? _buildVideoTab(c, p)
                        : _buildPlaybackTab(c, p),
          ),
        ),
      ],
    );
  }

  Widget _buildSubtitlesTab(RewindController c, RewindThemePalette p) {
    final tracks = c.player.state.tracks.subtitle;
    final active = c.player.state.track.subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('SUBTITLE TRACKS (ASS / SRT / VTT)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        const SizedBox(height: 8),
        for (final t in tracks)
          ListTile(
            dense: true,
            title: Text(t.title ?? t.language ?? t.id, style: const TextStyle(color: Colors.white, fontSize: 13)),
            trailing: active.id == t.id ? Icon(Icons.check_rounded, color: p.accentPrimary, size: 18) : null,
            onTap: () => c.player.setSubtitleTrack(t),
          ),
      ],
    );
  }

  Widget _buildAudioEQTab(RewindController c, RewindThemePalette p) {
    final tracks = c.player.state.tracks.audio;
    final active = c.player.state.track.audio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('AUDIO TRACKS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        for (final t in tracks)
          ListTile(
            dense: true,
            title: Text(t.title ?? t.language ?? t.id, style: const TextStyle(color: Colors.white, fontSize: 13)),
            trailing: active.id == t.id ? Icon(Icons.check_rounded, color: p.accentPrimary, size: 18) : null,
            onTap: () => c.player.setAudioTrack(t),
          ),
        const Divider(color: Colors.white12),
        Row(
          children: [
            const Expanded(
              child: Text('6-BAND EQUALIZER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
            ),
            Switch(
              value: c.settings.isEQEnabled,
              activeColor: p.accentPrimary,
              onChanged: c.setEQEnabled,
            ),
          ],
        ),
        Opacity(
          opacity: c.settings.isEQEnabled ? 1.0 : 0.4,
          child: IgnorePointer(
            ignoring: !c.settings.isEQEnabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pre-Amp: ${c.settings.defaultPreAmpDB.toStringAsFixed(1)} dB',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
                Slider(
                  value: c.settings.defaultPreAmpDB,
                  min: -12,
                  max: 12,
                  activeColor: p.accentPrimary,
                  onChanged: c.setPreAmp,
                ),
                for (var i = 0; i < 6; i++)
                  Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(RewindController.eqBandLabels[i], style: const TextStyle(color: Colors.white70, fontSize: 10)),
                      ),
                      Expanded(
                        child: Slider(
                          value: c.settings.eqBandValues[i],
                          min: -12,
                          max: 12,
                          activeColor: p.accentPrimary,
                          onChanged: (v) => c.setEQBand(i, v),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text('EQ PRESETS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final preset in RewindController.preloadedEQPresets)
              ChoiceChip(
                label: Text(preset.name),
                selected: c.settings.isEQEnabled && c.settings.selectedEQPresetName == preset.name,
                selectedColor: p.accentPrimary,
                onSelected: (_) => c.applyEQPreset(preset),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildVideoTab(RewindController c, RewindThemePalette p) {
    final modes = ['Default (Fit)', 'Fill / Crop', 'Stretch Full'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('ASPECT RATIO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final m in modes)
              ChoiceChip(
                label: Text(m),
                selected: c.aspectMode == m,
                selectedColor: p.accentPrimary,
                onSelected: (_) {
                  c.aspectMode = m;
                  c.notifyListeners();
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        const Text('LIVE MPV VIDEO FILTERS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        _filterSlider('Brightness', c.videoBrightness, p, (v) => c.updateVideoFilters(brightness: v)),
        _filterSlider('Contrast', c.videoContrast, p, (v) => c.updateVideoFilters(contrast: v)),
        _filterSlider('Saturation', c.videoSaturation, p, (v) => c.updateVideoFilters(saturation: v)),
        _filterSlider('Gamma', c.videoGamma, p, (v) => c.updateVideoFilters(gamma: v)),
      ],
    );
  }

  Widget _filterSlider(String label, double value, RewindThemePalette p, ValueChanged<double> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${value.round()}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
        Slider(value: value, min: -50, max: 50, activeColor: p.accentPrimary, onChanged: onChanged),
      ],
    );
  }

  Widget _buildPlaybackTab(RewindController c, RewindThemePalette p) {
    final speeds = [0.5, 1.0, 1.25, 1.5, 2.0, 3.0];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PLAYBACK SPEED (${c.playbackSpeed.toStringAsFixed(2)}x)',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54),
        ),
        Slider(
          value: c.playbackSpeed,
          min: 0.25,
          max: 3.0,
          activeColor: p.accentPrimary,
          onChanged: c.setPlaybackSpeed,
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final s in speeds)
              ChoiceChip(
                label: Text('${s}x'),
                selected: (c.playbackSpeed - s).abs() < 0.05,
                selectedColor: p.accentPrimary,
                onSelected: (_) => c.setPlaybackSpeed(s),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const Text('SLEEP TIMER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(label: const Text('Off'), selected: c.sleepTimerSecondsLeft == null, onSelected: (_) => c.setSleepTimerMinutes(null)),
            for (final m in [15, 30, 60])
              ChoiceChip(label: Text('${m}m'), selected: false, onSelected: (_) => c.setSleepTimerMinutes(m)),
          ],
        ),
        const SizedBox(height: 14),
        const Text('A-B LOOP', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54)),
        const SizedBox(height: 8),
        Row(
          children: [
            ElevatedButton(onPressed: () { c.abLoopA = c.position; c.notifyListeners(); }, child: const Text('Set A')),
            const SizedBox(width: 8),
            ElevatedButton(onPressed: () { c.abLoopB = c.position; c.notifyListeners(); }, child: const Text('Set B')),
            const SizedBox(width: 8),
            TextButton(onPressed: () { c.abLoopA = null; c.abLoopB = null; c.notifyListeners(); }, child: const Text('Clear')),
          ],
        ),
      ],
    );
  }
}
