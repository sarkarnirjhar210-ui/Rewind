import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../models/media_models.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';
import 'customize_hud_screen.dart';

class PlayerScreen extends StatefulWidget {
  final RewindController controller;
  const PlayerScreen({super.key, required this.controller});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final FocusNode _focusNode = FocusNode();
  final HudLayoutStore _hudStore = HudLayoutStore.instance;

  bool _showControls = true;
  bool _showInspector = false;
  bool _isScreenLocked = false;
  int _inspectorTab = 0; // 0: Subtitles, 1: Audio/EQ, 2: Video, 3: Playback
  Timer? _hideTimer;

  // Double-tap skip overlay
  int _doubleTapSide = 0;
  int _doubleTapSeconds = 0;
  Timer? _doubleTapTimer;

  // Long-press 2.0x hold speed-up
  double? _savedSpeedBeforeHold;

  // Swipe gestures: brightness (software dim overlay), volume, horizontal scrub
  double _screenBrightness = 1.0; // 0.2 to 1.0
  String? _gestureHudText;
  IconData? _gestureHudIcon;
  Timer? _gestureHudTimer;
  Duration? _scrubStartPosition;
  double _scrubDeltaSeconds = 0.0;

  // Subtitle & audio fine-tuning
  double _subDelaySeconds = 0.0;
  double _subScale = 1.0;
  double _audioDelaySeconds = 0.0;

  @override
  void initState() {
    super.initState();
    _hudStore.ensureLoaded();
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
    _gestureHudTimer?.cancel();
    _focusNode.dispose();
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

  void _showGestureHud(IconData icon, String text) {
    setState(() {
      _gestureHudIcon = icon;
      _gestureHudText = text;
    });
    _gestureHudTimer?.cancel();
    _gestureHudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _gestureHudIcon = null;
          _gestureHudText = null;
        });
      }
    });
  }

  void _triggerDoubleTapSeek(int side) {
    if (_isScreenLocked) return;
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

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final c = widget.controller;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      if (_showInspector) {
        setState(() => _showInspector = false);
      } else {
        Navigator.of(context).pop();
      }
      return;
    }
    if (_isScreenLocked) return;

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      c.togglePlayPause();
      _showGestureHud(
        c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
        c.isPlaying ? 'Paused' : 'Playing',
      );
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyJ) {
      c.skipBy(-c.settings.skipDurationSeconds);
      _showGestureHud(Icons.replay_10_rounded, '-${c.settings.skipDurationSeconds.round()}s');
    } else if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyL) {
      c.skipBy(c.settings.skipDurationSeconds);
      _showGestureHud(Icons.forward_10_rounded, '+${c.settings.skipDurationSeconds.round()}s');
    } else if (key == LogicalKeyboardKey.arrowUp) {
      c.setVolume(c.volume + 5);
      _showGestureHud(Icons.volume_up_rounded, 'Volume ${c.volume.round()}%');
    } else if (key == LogicalKeyboardKey.arrowDown) {
      c.setVolume(c.volume - 5);
      _showGestureHud(Icons.volume_down_rounded, 'Volume ${c.volume.round()}%');
    } else if (key == LogicalKeyboardKey.keyM) {
      c.setVolume(c.isMuted ? 100.0 : 0.0);
      _showGestureHud(
        c.isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
        c.isMuted ? 'Muted' : 'Unmuted',
      );
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      c.setPlaybackSpeed(c.playbackSpeed - 0.25);
      _showGestureHud(Icons.speed_rounded, '${c.playbackSpeed.toStringAsFixed(2)}x');
    } else if (key == LogicalKeyboardKey.bracketRight) {
      c.setPlaybackSpeed(c.playbackSpeed + 0.25);
      _showGestureHud(Icons.speed_rounded, '${c.playbackSpeed.toStringAsFixed(2)}x');
    } else if (key == LogicalKeyboardKey.backspace) {
      c.setPlaybackSpeed(1.0);
      _showGestureHud(Icons.speed_rounded, '1.00x');
    } else if (key == LogicalKeyboardKey.keyN) {
      c.nextTrack();
    } else if (key == LogicalKeyboardKey.keyP) {
      c.previousTrack();
    } else if (key == LogicalKeyboardKey.keyI) {
      setState(() => _showInspector = !_showInspector);
    } else if (key == LogicalKeyboardKey.keyE) {
      setState(() {
        _inspectorTab = 1;
        _showInspector = true;
      });
    } else if (key == LogicalKeyboardKey.keyS) {
      setState(() {
        _inspectorTab = 0;
        _showInspector = true;
      });
    }
  }

  Future<void> _setMpvProperty(String key, String value) async {
    final platform = widget.controller.player.platform;
    if (platform is NativePlayer) {
      await platform.setProperty(key, value);
    }
  }

  Future<void> _pickExternalSubtitle() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['srt', 'ass', 'ssa', 'vtt', 'sub'],
    );
    if (res == null || res.files.isEmpty || res.files.first.path == null) return;
    final subPath = res.files.first.path!;
    await widget.controller.player.setSubtitleTrack(SubtitleTrack.uri(subPath));
    widget.controller.showToast('Loaded external subtitle', important: true);
    setState(() {});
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
    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: AnimatedBuilder(
        animation: Listenable.merge([c, _hudStore]),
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

                // Software brightness dim layer (controlled by left-edge swipe)
                if (_screenBrightness < 0.99)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        color: Colors.black.withOpacity((1.0 - _screenBrightness).clamp(0.0, 0.78)),
                      ),
                    ),
                  ),

                // Full Gesture Surface: Tap, Double-Tap, Long-Press 2.0x, Brightness/Volume/Scrub
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (ctx, box) {
                      return GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          setState(() => _showControls = !_showControls);
                          if (_showControls) _scheduleHideControls();
                        },
                        onDoubleTapDown: (details) {
                          if (_isScreenLocked) return;
                          final x = details.localPosition.dx;
                          if (x < box.maxWidth * 0.35) {
                            _triggerDoubleTapSeek(-1);
                          } else if (x > box.maxWidth * 0.65) {
                            _triggerDoubleTapSeek(1);
                          } else {
                            c.togglePlayPause();
                          }
                        },
                        onLongPressStart: (_) {
                          if (_isScreenLocked) return;
                          if (c.settings.longTouchToSpeedUp && c.isPlaying) {
                            _savedSpeedBeforeHold = c.playbackSpeed;
                            c.setPlaybackSpeed(2.0);
                            _showGestureHud(Icons.fast_forward_rounded, '2.0x Speed');
                          }
                        },
                        onLongPressEnd: (_) {
                          if (_savedSpeedBeforeHold != null) {
                            c.setPlaybackSpeed(_savedSpeedBeforeHold!);
                            _savedSpeedBeforeHold = null;
                          }
                        },
                        onVerticalDragUpdate: (details) {
                          if (_isScreenLocked) return;
                          final isLeft = details.localPosition.dx < box.maxWidth * 0.5;
                          final delta = -details.delta.dy / (box.maxHeight * 0.65);
                          if (isLeft && c.settings.swipeUpDownForBrightness) {
                            setState(() {
                              _screenBrightness = (_screenBrightness + delta).clamp(0.22, 1.0);
                            });
                            _showGestureHud(
                              Icons.brightness_6_rounded,
                              'Brightness ${(_screenBrightness * 100).round()}%',
                            );
                          } else if (!isLeft && c.settings.swipeUpDownForVolume) {
                            final nextVol = (c.volume + delta * 100).clamp(0.0, 100.0);
                            c.setVolume(nextVol);
                            _showGestureHud(
                              nextVol <= 0.1 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                              'Volume ${nextVol.round()}%',
                            );
                          }
                        },
                        onHorizontalDragStart: (_) {
                          if (_isScreenLocked) return;
                          _scrubStartPosition = c.position;
                          _scrubDeltaSeconds = 0.0;
                        },
                        onHorizontalDragUpdate: (details) {
                          if (_isScreenLocked || _scrubStartPosition == null) return;
                          _scrubDeltaSeconds += details.delta.dx * 0.25;
                          final target = _scrubStartPosition! +
                              Duration(seconds: _scrubDeltaSeconds.round());
                          final sign = _scrubDeltaSeconds >= 0 ? '+' : '';
                          _showGestureHud(
                            Icons.swap_horiz_rounded,
                            '$sign${_scrubDeltaSeconds.round()}s → ${formatTimestamp(target)}',
                          );
                        },
                        onHorizontalDragEnd: (_) {
                          if (_isScreenLocked || _scrubStartPosition == null) return;
                          final target = _scrubStartPosition! +
                              Duration(seconds: _scrubDeltaSeconds.round());
                          c.seekTo(target);
                          _scrubStartPosition = null;
                        },
                      );
                    },
                  ),
                ),

                // Floating Gesture Pill (Brightness / Volume / Scrub / Speed)
                if (_gestureHudText != null)
                  Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 78),
                      child: RewindGlassBox(
                        borderRadius: 20,
                        enabled: c.settings.enableLiquidGlass,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_gestureHudIcon != null) ...[
                              Icon(_gestureHudIcon, color: p.accentPrimary, size: 17),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              _gestureHudText!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // YouTube-style Double-Tap Skip Overlay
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

                // Locked Screen Unlock Button
                if (_isScreenLocked && _showControls)
                  Positioned(
                    top: 20,
                    left: 20,
                    child: RewindGlassBox(
                      borderRadius: 12,
                      enabled: c.settings.enableLiquidGlass,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: InkWell(
                        onTap: () => setState(() => _isScreenLocked = false),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_open_rounded, color: p.accentPrimary, size: 18),
                            const SizedBox(width: 6),
                            const Text(
                              'Unlock Screen',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Customizable Top Floating Bar
                if (_showControls && !_isScreenLocked)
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
                          for (final id in _hudStore.topOrder.where(_hudStore.isVisible))
                            _buildTopModule(id, c, p, item),
                        ],
                      ),
                    ),
                  ),

                // Customizable Bottom Floating Bar
                if (_showControls && !_isScreenLocked)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 18,
                    child: RewindGlassBox(
                      borderRadius: 12,
                      enabled: c.settings.enableLiquidGlass,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          for (final id in _hudStore.bottomOrder.where(_hudStore.isVisible))
                            _buildBottomModule(id, c, p),
                        ],
                      ),
                    ),
                  ),

                // Right-Side Inspector Drawer
                if (_showInspector && !_isScreenLocked)
                  Positioned(
                    top: 76,
                    right: 20,
                    bottom: 84,
                    width: 348,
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
      ),
    );
  }

  Widget _buildTopModule(
    String id,
    RewindController c,
    RewindThemePalette p,
    MediaItem? item,
  ) {
    switch (id) {
      case 'back':
        return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: ElevatedButton.icon(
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
        );
      case 'logo':
        return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: RewindCassetteLogo(height: 18, accentColor: p.accentPrimary),
        );
      case 'title':
        return Expanded(
          child: Text(
            item?.displayTitle(optimised: c.settings.optimiseItemNamesForDisplay) ?? 'Rewind Player',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        );
      case 'lock':
        return IconButton(
          tooltip: 'Lock Controls',
          onPressed: () => setState(() {
            _isScreenLocked = true;
            _showInspector = false;
          }),
          icon: const Icon(Icons.lock_outline_rounded, color: Colors.white70, size: 19),
        );
      case 'sleep':
        if (c.sleepTimerSecondsLeft == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Chip(
            label: Text(
              formatTimestamp(Duration(seconds: c.sleepTimerSecondsLeft!)),
              style: const TextStyle(fontSize: 11, color: Colors.white),
            ),
            backgroundColor: Colors.white.withOpacity(0.14),
          ),
        );
      case 'inspector':
        return IconButton(
          onPressed: () => setState(() => _showInspector = !_showInspector),
          icon: Icon(
            Icons.tune_rounded,
            color: _showInspector ? p.accentPrimary : Colors.white,
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildBottomModule(String id, RewindController c, RewindThemePalette p) {
    switch (id) {
      case 'prev':
        return IconButton(
          onPressed: c.previousTrack,
          icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
        );
      case 'play':
        return InkWell(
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
        );
      case 'next':
        return IconButton(
          onPressed: c.nextTrack,
          icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
        );
      case 'skip_back':
        return IconButton(
          onPressed: () => c.skipBy(-c.settings.skipDurationSeconds),
          icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
        );
      case 'skip_fwd':
        return IconButton(
          onPressed: () => c.skipBy(c.settings.skipDurationSeconds),
          icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
        );
      case 'seek':
        return Expanded(
          child: Row(
            children: [
              const SizedBox(width: 6),
              Text(
                formatTimestamp(c.position),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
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
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
        );
      case 'eq':
        return IconButton(
          onPressed: () => setState(() {
            _inspectorTab = 1;
            _showInspector = !_showInspector;
          }),
          icon: const Icon(Icons.equalizer_rounded, color: Colors.white),
        );
      default:
        return const SizedBox.shrink();
    }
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
        Row(
          children: [
            const Expanded(
              child: Text(
                'SUBTITLE TRACKS',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54),
              ),
            ),
            TextButton.icon(
              onPressed: _pickExternalSubtitle,
              icon: Icon(Icons.add_rounded, size: 15, color: p.accentPrimary),
              label: Text('Load .SRT/.ASS', style: TextStyle(fontSize: 11, color: p.accentPrimary)),
            ),
          ],
        ),
        for (final t in tracks)
          ListTile(
            dense: true,
            title: Text(
              t.title ?? t.language ?? t.id,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            trailing: active.id == t.id
                ? Icon(Icons.check_rounded, color: p.accentPrimary, size: 18)
                : null,
            onTap: () => c.player.setSubtitleTrack(t),
          ),
        const Divider(color: Colors.white12),
        Text(
          'Subtitle Delay: ${_subDelaySeconds.toStringAsFixed(1)}s',
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
        Slider(
          value: _subDelaySeconds,
          min: -5.0,
          max: 5.0,
          activeColor: p.accentPrimary,
          onChanged: (v) {
            setState(() => _subDelaySeconds = v);
            _setMpvProperty('sub-delay', v.toStringAsFixed(2));
          },
        ),
        Text(
          'Subtitle Scale: ${_subScale.toStringAsFixed(2)}x',
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
        Slider(
          value: _subScale,
          min: 0.5,
          max: 2.0,
          activeColor: p.accentPrimary,
          onChanged: (v) {
            setState(() => _subScale = v);
            _setMpvProperty('sub-scale', v.toStringAsFixed(2));
          },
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
            title: Text(
              t.title ?? t.language ?? t.id,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            trailing: active.id == t.id
                ? Icon(Icons.check_rounded, color: p.accentPrimary, size: 18)
                : null,
            onTap: () => c.player.setAudioTrack(t),
          ),
        Text(
          'Audio Delay: ${_audioDelaySeconds.toStringAsFixed(2)}s',
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
        Slider(
          value: _audioDelaySeconds,
          min: -2.0,
          max: 2.0,
          activeColor: p.accentPrimary,
          onChanged: (v) {
            setState(() => _audioDelaySeconds = v);
            _setMpvProperty('audio-delay', v.toStringAsFixed(2));
          },
        ),
        const Divider(color: Colors.white12),
        Row(
          children: [
            const Expanded(
              child: Text(
                '6-BAND EQUALIZER',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54),
              ),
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
                        child: Text(
                          RewindController.eqBandLabels[i],
                          style: const TextStyle(color: Colors.white70, fontSize: 10),
                        ),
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
        Row(
          children: [
            const Expanded(
              child: Text(
                'LIVE MPV VIDEO FILTERS',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54),
              ),
            ),
            TextButton(
              onPressed: () => c.updateVideoFilters(brightness: 0, contrast: 0, saturation: 0, gamma: 0),
              child: Text('Reset', style: TextStyle(fontSize: 11, color: p.accentPrimary)),
            ),
          ],
        ),
        _filterSlider('Brightness', c.videoBrightness, p, (v) => c.updateVideoFilters(brightness: v)),
        _filterSlider('Contrast', c.videoContrast, p, (v) => c.updateVideoFilters(contrast: v)),
        _filterSlider('Saturation', c.videoSaturation, p, (v) => c.updateVideoFilters(saturation: v)),
        _filterSlider('Gamma', c.videoGamma, p, (v) => c.updateVideoFilters(gamma: v)),
      ],
    );
  }

  Widget _filterSlider(
    String label,
    double value,
    RewindThemePalette p,
    ValueChanged<double> onChanged,
  ) {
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
            ChoiceChip(
              label: const Text('Off'),
              selected: c.sleepTimerSecondsLeft == null,
              onSelected: (_) => c.setSleepTimerMinutes(null),
            ),
            for (final m in [15, 30, 60])
              ChoiceChip(
                label: Text('${m}m'),
                selected: false,
                onSelected: (_) => c.setSleepTimerMinutes(m),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'A-B LOOP${c.abLoopA != null ? ' (A: ${formatTimestamp(c.abLoopA!)}${c.abLoopB != null ? ' → B: ${formatTimestamp(c.abLoopB!)}' : ''})' : ''}',
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white54),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            ElevatedButton(
              onPressed: () {
                c.abLoopA = c.position;
                c.notifyListeners();
              },
              child: const Text('Set A'),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                c.abLoopB = c.position;
                c.notifyListeners();
              },
              child: const Text('Set B'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                c.abLoopA = null;
                c.abLoopB = null;
                c.notifyListeners();
              },
              child: const Text('Clear'),
            ),
          ],
        ),
      ],
    );
  }
}
