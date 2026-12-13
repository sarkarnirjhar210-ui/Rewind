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
  bool _isScrubbing = false;
  int _inspectorTab = 0; // 0: Subs, 1: Audio/EQ, 2: Video, 3: Play, 4: Queue
  Timer? _hideTimer;

  // Repeat mode: 0 = Off, 1 = Repeat One, 2 = Repeat All
  int _repeatMode = 0;

  // Resume Ask floating prompt
  Duration? _resumeAskPosition;
  Timer? _resumeAskTimer;

  // Double-tap skip overlay
  int _doubleTapSide = 0;
  int _doubleTapSeconds = 0;
  Timer? _doubleTapTimer;

  // Long-press 2.0x hold speed-up
  double? _savedSpeedBeforeHold;

  // Swipe & pinch gestures
  double _screenBrightness = 1.0; // 0.2 to 1.0
  String? _gestureHudText;
  IconData? _gestureHudIcon;
  Timer? _gestureHudTimer;
  Duration? _scrubStartPosition;
  double _scrubDeltaSeconds = 0.0;
  bool _pinchActionTriggered = false;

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
    _checkResumeAskPrompt();
    _scheduleHideControls();
  }

  void _checkResumeAskPrompt() {
    final c = widget.controller;
    final item = c.currentItem;
    if (item != null &&
        c.settings.resumePlaybackMode == 'Ask' &&
        item.lastPlayedPositionSeconds > 5 &&
        !item.isWatched) {
      _resumeAskPosition = Duration(seconds: item.lastPlayedPositionSeconds.round());
      _resumeAskTimer?.cancel();
      _resumeAskTimer = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _resumeAskPosition = null);
      });
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _doubleTapTimer?.cancel();
    _gestureHudTimer?.cancel();
    _resumeAskTimer?.cancel();
    _focusNode.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (Platform.isIOS || Platform.isAndroid) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted && !_showInspector && !_isScrubbing && widget.controller.isPlaying) {
        setState(() => _showControls = false);
      }
    });
  }

  void _bumpControls() {
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    _scheduleHideControls();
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

  Future<void> _cycleRepeatMode() async {
    final next = (_repeatMode + 1) % 3;
    setState(() => _repeatMode = next);
    final mode = next == 1
        ? PlaylistMode.single
        : (next == 2 ? PlaylistMode.loop : PlaylistMode.none);
    try {
      await widget.controller.player.setPlaylistMode(mode);
    } catch (_) {}
    final label = next == 1
        ? 'Repeat One'
        : (next == 2 ? 'Repeat All' : 'Repeat Off');
    _showGestureHud(
      next == 1 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
      label,
    );
    _scheduleHideControls();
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

  void _openInspectorTab(int tab) {
    setState(() {
      if (_showInspector && _inspectorTab == tab) {
        _showInspector = false;
        _scheduleHideControls();
      } else {
        _inspectorTab = tab;
        _showInspector = true;
        _showControls = true;
        _hideTimer?.cancel();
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
        _scheduleHideControls();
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
      _scheduleHideControls();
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
    } else if (key == LogicalKeyboardKey.keyR) {
      _cycleRepeatMode();
    } else if (key == LogicalKeyboardKey.keyI) {
      setState(() => _showInspector = !_showInspector);
    } else if (key == LogicalKeyboardKey.keyE) {
      _openInspectorTab(1);
    } else if (key == LogicalKeyboardKey.keyS) {
      _openInspectorTab(0);
    } else if (key == LogicalKeyboardKey.keyQ) {
      _openInspectorTab(4);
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
          final compact = _hudStore.compactHud;
          final isAudioOnly = item?.kind == MediaKind.music;

          return Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              children: [
                // 1. Native libmpv GPU Video Surface (or Audio-Only OG Cassette Stage)
                if (isAudioOnly)
                  _audioStageBackdrop(item!, p)
                else
                  Positioned.fill(
                    child: Video(
                      controller: c.videoController,
                      controls: NoVideoControls,
                      fit: _videoBoxFit,
                    ),
                  ),

                // 2. Software Brightness Dimmer
                if (_screenBrightness < 0.99)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        color: Colors.black.withOpacity((1.0 - _screenBrightness).clamp(0.0, 0.8)),
                      ),
                    ),
                  ),

                // 3. Full-Stage Touch Gesture Layer
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      if (_isScreenLocked) {
                        setState(() => _showControls = !_showControls);
                        if (_showControls) _scheduleHideControls();
                        return;
                      }
                      if (_showInspector) {
                        setState(() => _showInspector = false);
                        _scheduleHideControls();
                        return;
                      }
                      setState(() => _showControls = !_showControls);
                      if (_showControls) _scheduleHideControls();
                    },
                    onDoubleTapDown: (details) {
                      if (_isScreenLocked) return;
                      final w = MediaQuery.of(context).size.width;
                      final x = details.localPosition.dx;
                      if (x < w * 0.35) {
                        _triggerDoubleTapSeek(-1);
                      } else if (x > w * 0.65) {
                        _triggerDoubleTapSeek(1);
                      } else {
                        c.togglePlayPause();
                        _showGestureHud(
                          c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          c.isPlaying ? 'Paused' : 'Playing',
                        );
                      }
                    },
                    onLongPressStart: (_) {
                      if (_isScreenLocked || !c.settings.longTouchToSpeedUp) return;
                      _savedSpeedBeforeHold = c.playbackSpeed;
                      c.setPlaybackSpeed(2.0);
                      _showGestureHud(Icons.fast_forward_rounded, '2.0x');
                    },
                    onLongPressEnd: (_) {
                      if (_savedSpeedBeforeHold != null) {
                        c.setPlaybackSpeed(_savedSpeedBeforeHold!);
                        _savedSpeedBeforeHold = null;
                      }
                    },
                    onScaleStart: (details) {
                      _pinchActionTriggered = false;
                      if (_isScreenLocked || details.pointerCount != 1) return;
                      _scrubStartPosition = c.position;
                      _scrubDeltaSeconds = 0.0;
                    },
                    onScaleUpdate: (details) {
                      if (_isScreenLocked) return;
                      // Two-finger pinch gesture: pinch-in closes player, pinch-out toggles aspect fill
                      if (details.pointerCount >= 2 && !_pinchActionTriggered) {
                        if (details.scale < 0.76) {
                          _pinchActionTriggered = true;
                          Navigator.of(context).pop();
                          return;
                        } else if (details.scale > 1.28) {
                          _pinchActionTriggered = true;
                          c.aspectMode = c.aspectMode == 'Fill / Crop'
                              ? 'Default (Fit)'
                              : 'Fill / Crop';
                          c.notifyListeners();
                          _showGestureHud(Icons.aspect_ratio_rounded, c.aspectMode);
                          return;
                        }
                        return;
                      }

                      if (details.pointerCount != 1) return;
                      final delta = details.focalPointDelta;
                      final w = MediaQuery.of(context).size.width;
                      final x = details.localFocalPoint.dx;

                      if (delta.dy.abs() > delta.dx.abs() * 1.35) {
                        // Vertical drag: Left = Brightness, Right = Volume
                        if (x < w * 0.5 && c.settings.swipeUpDownForBrightness) {
                          final next = (_screenBrightness - delta.dy / 280.0).clamp(0.2, 1.0);
                          setState(() => _screenBrightness = next);
                          _showGestureHud(
                            Icons.brightness_6_rounded,
                            'Brightness ${(next * 100).round()}%',
                          );
                        } else if (x >= w * 0.5 && c.settings.swipeUpDownForVolume) {
                          final nextVol = (c.volume - delta.dy * 0.45).clamp(0.0, 100.0);
                          c.setVolume(nextVol);
                          _showGestureHud(
                            nextVol <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                            'Volume ${nextVol.round()}%',
                          );
                        }
                      } else if (delta.dx.abs() > delta.dy.abs() * 1.4 &&
                          _scrubStartPosition != null) {
                        // Horizontal drag: precision scrub
                        _scrubDeltaSeconds += delta.dx * 0.25;
                        final targetSec = (_scrubStartPosition!.inSeconds + _scrubDeltaSeconds)
                            .clamp(0.0, c.duration.inSeconds.toDouble());
                        final target = Duration(seconds: targetSec.round());
                        final sign = _scrubDeltaSeconds >= 0 ? '+' : '';
                        _showGestureHud(
                          _scrubDeltaSeconds >= 0
                              ? Icons.fast_forward_rounded
                              : Icons.fast_rewind_rounded,
                          '$sign${_scrubDeltaSeconds.round()}s  •  ${formatTimestamp(target)}',
                        );
                      }
                    },
                    onScaleEnd: (_) {
                      if (_scrubStartPosition != null && _scrubDeltaSeconds.abs() >= 1.5) {
                        final targetSec = (_scrubStartPosition!.inSeconds + _scrubDeltaSeconds)
                            .clamp(0.0, c.duration.inSeconds.toDouble());
                        c.seekTo(Duration(seconds: targetSec.round()));
                      }
                      _scrubStartPosition = null;
                      _scrubDeltaSeconds = 0.0;
                      _pinchActionTriggered = false;
                    },
                  ),
                ),

                // 4. Double-Tap Ripple Overlay
                if (_doubleTapSide != 0)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: _doubleTapSide < 0 ? 28 : null,
                    right: _doubleTapSide > 0 ? 28 : null,
                    child: Center(
                      child: RewindGlassBox(
                        enabled: c.settings.enableLiquidGlass,
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _doubleTapSide < 0
                                  ? Icons.fast_rewind_rounded
                                  : Icons.fast_forward_rounded,
                              color: p.accentPrimary,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_doubleTapSide < 0 ? '-' : '+'}${_doubleTapSeconds}s',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 5. Center Gesture / Shortcut HUD Pill
                if (_gestureHudText != null)
                  Center(
                    child: IgnorePointer(
                      child: RewindGlassBox(
                        enabled: c.settings.enableLiquidGlass,
                        borderRadius: 12,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_gestureHudIcon != null) ...[
                              Icon(_gestureHudIcon, color: p.accentPrimary, size: 17),
                              const SizedBox(width: 7),
                            ],
                            Text(
                              _gestureHudText!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 6. Resume Ask Prompt Banner
                if (_resumeAskPosition != null && !_isScreenLocked)
                  Positioned(
                    top: compact ? 54 : 64,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: RewindGlassBox(
                        enabled: c.settings.enableLiquidGlass,
                        borderRadius: 10,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_rounded, size: 15, color: p.accentPrimary),
                            const SizedBox(width: 7),
                            Text(
                              'Resume from ${formatTimestamp(_resumeAskPosition!)}?',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 10),
                            _miniActionChip('Resume', p.accentPrimary, p.onAccent, () {
                              final target = _resumeAskPosition!;
                              setState(() => _resumeAskPosition = null);
                              c.seekTo(target);
                            }),
                            const SizedBox(width: 6),
                            _miniActionChip('Start Over', Colors.white12, Colors.white, () {
                              setState(() => _resumeAskPosition = null);
                              c.seekTo(Duration.zero);
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 7. Screen-Locked Unlock Pill
                if (_isScreenLocked && _showControls)
                  Positioned(
                    top: 12,
                    right: 14,
                    child: SafeArea(
                      child: InkWell(
                        onTap: () {
                          setState(() => _isScreenLocked = false);
                          _bumpControls();
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: RewindGlassBox(
                          enabled: c.settings.enableLiquidGlass,
                          borderRadius: 10,
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_open_rounded, size: 15, color: p.accentPrimary),
                              const SizedBox(width: 5),
                              const Text(
                                'Unlock',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // 8. Floating Sleek Top HUD Bar
                if (!_isScreenLocked)
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    top: _showControls ? 0 : -72,
                    left: 0,
                    right: _showInspector ? 296 : 0,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _showControls ? 1.0 : 0.0,
                      child: IgnorePointer(
                        ignoring: !_showControls,
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              compact ? 10 : 14,
                              compact ? 6 : 10,
                              compact ? 10 : 14,
                              0,
                            ),
                            child: _buildTopHudBar(c, p, item, compact),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 9. Floating Sleek Bottom HUD Bar
                if (!_isScreenLocked)
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    bottom: _showControls ? 0 : -84,
                    left: 0,
                    right: _showInspector ? 296 : 0,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _showControls ? 1.0 : 0.0,
                      child: IgnorePointer(
                        ignoring: !_showControls,
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              compact ? 10 : 14,
                              0,
                              compact ? 10 : 14,
                              compact ? 6 : 10,
                            ),
                            child: _buildBottomHudBar(c, p, compact),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 10. Right 5-Tab Glass Inspector Drawer
                if (_showInspector)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    width: 292,
                    child: SafeArea(
                      left: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                        child: RewindGlassBox(
                          enabled: c.settings.enableLiquidGlass,
                          borderRadius: 12,
                          fallbackColor: const Color(0xEE14141B),
                          child: _buildInspectorDrawer(c, p),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _audioStageBackdrop(MediaItem item, RewindThemePalette p) {
    return Positioned.fill(
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A1720), Color(0xFF0A0A0E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RewindCassetteLogo(
                height: 76,
                accentColor: p.accentPrimary,
                showBackdrop: true,
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  item.displayTitle(optimised: widget.controller.settings.optimiseItemNamesForDisplay),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.technicalMetadataLine,
                style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniActionChip(String label, Color bg, Color fg, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _hudBtn({
    required IconData icon,
    required VoidCallback onTap,
    required bool compact,
    Color? bg,
    Color? fg,
    String? badge,
    String? tooltip,
  }) {
    final size = compact ? 28.0 : 34.0;
    final iconSz = compact ? 15.0 : 18.0;
    final btn = InkWell(
      onTap: () {
        onTap();
        _scheduleHideControls();
      },
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: size,
        constraints: BoxConstraints(minWidth: size),
        padding: EdgeInsets.symmetric(horizontal: badge != null ? 7 : 0),
        decoration: BoxDecoration(
          color: bg ?? Colors.white.withOpacity(0.10),
          borderRadius: BorderRadius.circular(7),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: iconSz, color: fg ?? Colors.white),
            if (badge != null) ...[
              const SizedBox(width: 4),
              Text(
                badge,
                style: TextStyle(
                  color: fg ?? Colors.white,
                  fontSize: compact ? 10 : 11,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip, child: btn) : btn;
  }

  Widget _buildTopHudBar(
    RewindController c,
    RewindThemePalette p,
    MediaItem? item,
    bool compact,
  ) {
    final visibleIds = _hudStore.topOrder.where(_hudStore.isVisible).toList();
    final titleText = item == null
        ? 'Rewind'
        : item.displayTitle(optimised: c.settings.optimiseItemNamesForDisplay);

    return RewindGlassBox(
      enabled: c.settings.enableLiquidGlass,
      borderRadius: compact ? 10 : 12,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 4 : 6,
      ),
      child: Row(
        children: [
          for (var i = 0; i < visibleIds.length; i++) ...[
            if (i > 0) SizedBox(width: compact ? 5 : 7),
            _buildTopModule(visibleIds[i], c, p, item, titleText, compact),
          ],
        ],
      ),
    );
  }

  Widget _buildTopModule(
    String id,
    RewindController c,
    RewindThemePalette p,
    MediaItem? item,
    String titleText,
    bool compact,
  ) {
    switch (id) {
      case 'back':
        return _hudBtn(
          icon: Icons.chevron_left_rounded,
          bg: p.accentPrimary,
          fg: p.onAccent,
          compact: compact,
          tooltip: 'Back to Library',
          onTap: () => Navigator.of(context).pop(),
        );
      case 'logo':
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: RewindCassetteLogo(
            height: compact ? 16 : 20,
            accentColor: p.accentPrimary,
          ),
        );
      case 'title':
        return Expanded(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 11.5 : 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item != null && item.folderLabel.isNotEmpty)
                      Text(
                        item.folderLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.58),
                          fontSize: compact ? 9.5 : 10.5,
                        ),
                      ),
                  ],
                ),
              ),
              if (c.playbackSpeed != 1.0)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.accentPrimary.withOpacity(0.24),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: p.accentPrimary.withOpacity(0.6)),
                  ),
                  child: Text(
                    '${c.playbackSpeed.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')}x',
                    style: TextStyle(
                      color: p.accentHighlight,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (c.abLoopA != null && c.abLoopB != null)
                Container(
                  margin: const EdgeInsets.only(left: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.accentPrimary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'A-B',
                    style: TextStyle(
                      color: p.onAccent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        );
      case 'lock':
        return _hudBtn(
          icon: Icons.lock_outline_rounded,
          compact: compact,
          tooltip: 'Lock Screen',
          onTap: () => setState(() => _isScreenLocked = true),
        );
      case 'sleep':
        final active = c.sleepTimerSecondsLeft != null;
        final mins = active ? ((c.sleepTimerSecondsLeft! + 59) ~/ 60) : 0;
        return PopupMenuButton<int?>(
          tooltip: 'Sleep Timer',
          onSelected: (v) {
            c.setSleepTimerMinutes(v);
            _scheduleHideControls();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: null, child: Text('Sleep Timer Off')),
            PopupMenuItem(value: 15, child: Text('15 minutes')),
            PopupMenuItem(value: 30, child: Text('30 minutes')),
            PopupMenuItem(value: 45, child: Text('45 minutes')),
            PopupMenuItem(value: 60, child: Text('60 minutes')),
          ],
          child: Container(
            height: compact ? 28 : 34,
            constraints: BoxConstraints(minWidth: compact ? 28 : 34),
            padding: EdgeInsets.symmetric(horizontal: active ? 7 : 0),
            decoration: BoxDecoration(
              color: active ? p.accentPrimary : Colors.white.withOpacity(0.10),
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bedtime_rounded,
                  size: compact ? 15 : 18,
                  color: active ? p.onAccent : Colors.white,
                ),
                if (active) ...[
                  const SizedBox(width: 4),
                  Text(
                    '${mins}m',
                    style: TextStyle(
                      color: p.onAccent,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      case 'wifi':
        final on = c.settings.wifiSharingEnabled;
        return _hudBtn(
          icon: Icons.wifi_tethering_rounded,
          compact: compact,
          bg: on ? p.accentPrimary : Colors.white.withOpacity(0.10),
          fg: on ? p.onAccent : Colors.white,
          badge: on ? 'ON' : null,
          tooltip: 'Wi-Fi Share',
          onTap: () => c.toggleWiFiSharing(!on),
        );
      case 'inspector':
        return _hudBtn(
          icon: Icons.tune_rounded,
          compact: compact,
          bg: _showInspector ? p.accentPrimary : Colors.white.withOpacity(0.10),
          fg: _showInspector ? p.onAccent : Colors.white,
          tooltip: 'Inspector Drawer',
          onTap: () => _openInspectorTab(_inspectorTab),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildBottomHudBar(
    RewindController c,
    RewindThemePalette p,
    bool compact,
  ) {
    final visibleIds = _hudStore.bottomOrder.where(_hudStore.isVisible).toList();
    final isWide = MediaQuery.of(context).size.width >= 760;

    return RewindGlassBox(
      enabled: c.settings.enableLiquidGlass,
      borderRadius: compact ? 10 : 12,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 10,
        vertical: compact ? 4 : 6,
      ),
      child: Row(
        children: [
          for (var i = 0; i < visibleIds.length; i++) ...[
            if (i > 0) SizedBox(width: compact ? 4 : 6),
            _buildBottomModule(visibleIds[i], c, p, compact, isWide),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomModule(
    String id,
    RewindController c,
    RewindThemePalette p,
    bool compact,
    bool isWide,
  ) {
    switch (id) {
      case 'prev':
        return _hudBtn(
          icon: Icons.skip_previous_rounded,
          compact: compact,
          tooltip: 'Previous',
          onTap: c.previousTrack,
        );
      case 'play':
        return _hudBtn(
          icon: c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          compact: compact,
          bg: p.accentPrimary,
          fg: p.onAccent,
          tooltip: c.isPlaying ? 'Pause' : 'Play',
          onTap: c.togglePlayPause,
        );
      case 'next':
        return _hudBtn(
          icon: Icons.skip_next_rounded,
          compact: compact,
          tooltip: 'Next',
          onTap: c.nextTrack,
        );
      case 'skip_back':
        return _hudBtn(
          icon: Icons.replay_10_rounded,
          compact: compact,
          tooltip: 'Skip Back',
          onTap: () => c.skipBy(-c.settings.skipDurationSeconds),
        );
      case 'skip_fwd':
        return _hudBtn(
          icon: Icons.forward_10_rounded,
          compact: compact,
          tooltip: 'Skip Forward',
          onTap: () => c.skipBy(c.settings.skipDurationSeconds),
        );
      case 'repeat':
        return _hudBtn(
          icon: _repeatMode == 1 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
          compact: compact,
          bg: _repeatMode > 0 ? p.accentPrimary : Colors.white.withOpacity(0.10),
          fg: _repeatMode > 0 ? p.onAccent : Colors.white,
          tooltip: 'Repeat Mode',
          onTap: _cycleRepeatMode,
        );
      case 'seek':
        return Expanded(
          child: _CassetteSeekBar(
            position: c.position,
            duration: c.duration,
            accentColor: p.accentPrimary,
            abLoopA: c.abLoopA,
            abLoopB: c.abLoopB,
            compact: compact,
            onScrubStart: () {
              _isScrubbing = true;
              _hideTimer?.cancel();
            },
            onSeek: (target) => c.seekTo(target),
            onScrubEnd: () {
              _isScrubbing = false;
              _scheduleHideControls();
            },
          ),
        );
      case 'volume':
        return _buildInlineVolume(c, p, compact, isWide);
      case 'subtitles':
        return _hudBtn(
          icon: Icons.closed_caption_rounded,
          compact: compact,
          bg: (_showInspector && _inspectorTab == 0)
              ? p.accentPrimary
              : Colors.white.withOpacity(0.10),
          fg: (_showInspector && _inspectorTab == 0) ? p.onAccent : Colors.white,
          tooltip: 'Subtitles',
          onTap: () => _openInspectorTab(0),
        );
      case 'audio':
        return _hudBtn(
          icon: Icons.equalizer_rounded,
          compact: compact,
          bg: ((_showInspector && _inspectorTab == 1) || c.settings.isEQEnabled)
              ? p.accentPrimary
              : Colors.white.withOpacity(0.10),
          fg: ((_showInspector && _inspectorTab == 1) || c.settings.isEQEnabled)
              ? p.onAccent
              : Colors.white,
          tooltip: 'Audio & EQ',
          onTap: () => _openInspectorTab(1),
        );
      case 'queue':
        return _hudBtn(
          icon: Icons.queue_music_rounded,
          compact: compact,
          bg: (_showInspector && _inspectorTab == 4)
              ? p.accentPrimary
              : Colors.white.withOpacity(0.10),
          fg: (_showInspector && _inspectorTab == 4) ? p.onAccent : Colors.white,
          tooltip: 'Up Next Queue',
          onTap: () => _openInspectorTab(4),
        );
      case 'settings':
        return _hudBtn(
          icon: Icons.speed_rounded,
          compact: compact,
          bg: (_showInspector && (_inspectorTab == 2 || _inspectorTab == 3))
              ? p.accentPrimary
              : Colors.white.withOpacity(0.10),
          fg: (_showInspector && (_inspectorTab == 2 || _inspectorTab == 3))
              ? p.onAccent
              : Colors.white,
          tooltip: 'Video & Speed',
          onTap: () => _openInspectorTab(3),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildInlineVolume(
    RewindController c,
    RewindThemePalette p,
    bool compact,
    bool isWide,
  ) {
    final muted = c.isMuted || c.volume <= 0.5;
    final icon = muted
        ? Icons.volume_off_rounded
        : (c.volume < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _hudBtn(
          icon: icon,
          compact: compact,
          tooltip: muted ? 'Unmute' : 'Mute',
          onTap: () => c.setVolume(muted ? 100.0 : 0.0),
        ),
        if (isWide)
          SizedBox(
            width: compact ? 64 : 78,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
              ),
              child: Slider(
                value: c.volume.clamp(0.0, 100.0),
                min: 0,
                max: 100,
                onChanged: (v) {
                  c.setVolume(v);
                  _scheduleHideControls();
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInspectorDrawer(RewindController c, RewindThemePalette p) {
    const tabs = [
      (Icons.closed_caption_rounded, 'Subs'),
      (Icons.equalizer_rounded, 'Audio'),
      (Icons.tune_rounded, 'Video'),
      (Icons.speed_rounded, 'Play'),
      (Icons.queue_music_rounded, 'Queue'),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
          child: Row(
            children: [
              Text(
                'Inspector',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () {
                  setState(() => _showInspector = false);
                  _scheduleHideControls();
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: p.textSecondary),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _inspectorTab = i),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: _inspectorTab == i ? p.accentPrimary : Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            tabs[i].$1,
                            size: 13,
                            color: _inspectorTab == i ? p.onAccent : Colors.white70,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            tabs[i].$2,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: _inspectorTab == i ? p.onAccent : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Divider(height: 1, color: Colors.white.withOpacity(0.1)),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: _inspectorTab == 0
                ? _subtitlesTab(c, p)
                : _inspectorTab == 1
                    ? _audioEqTab(c, p)
                    : _inspectorTab == 2
                        ? _videoTab(c, p)
                        : _inspectorTab == 3
                            ? _playbackTab(c, p)
                            : _queueTab(c, p),
          ),
        ),
      ],
    );
  }

  Widget _inspectorHeading(String text, RewindThemePalette p) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            color: p.accentHighlight,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      );

  Widget _subtitlesTab(RewindController c, RewindThemePalette p) {
    final tracks = c.player.state.tracks.subtitle;
    final active = c.player.state.track.subtitle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _inspectorHeading('Subtitle Tracks', p),
        _trackTile(
          label: 'Off (Disabled)',
          selected: active.id == 'no',
          p: p,
          onTap: () => c.player.setSubtitleTrack(SubtitleTrack.no()),
        ),
        for (final t in tracks)
          if (t.id != 'auto' && t.id != 'no')
            _trackTile(
              label: [t.title, t.language].where((e) => e != null && e.isNotEmpty).join(' • ').isEmpty
                  ? 'Track ${t.id}'
                  : [t.title, t.language].where((e) => e != null && e.isNotEmpty).join(' • '),
              selected: active.id == t.id,
              p: p,
              onTap: () => c.player.setSubtitleTrack(t),
            ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _pickExternalSubtitle,
            icon: const Icon(Icons.subtitles_outlined, size: 15),
            label: const Text('Load External (.srt / .ass)'),
          ),
        ),
        const SizedBox(height: 12),
        _inspectorHeading('Sync & Scale', p),
        _compactSliderRow(
          label: 'Delay',
          valueText: '${_subDelaySeconds >= 0 ? '+' : ''}${_subDelaySeconds.toStringAsFixed(1)}s',
          value: _subDelaySeconds,
          min: -5.0,
          max: 5.0,
          p: p,
          onChanged: (v) {
            setState(() => _subDelaySeconds = v);
            _setMpvProperty('sub-delay', v.toStringAsFixed(2));
          },
        ),
        _compactSliderRow(
          label: 'Size',
          valueText: '${(_subScale * 100).round()}%',
          value: _subScale,
          min: 0.6,
          max: 1.8,
          p: p,
          onChanged: (v) {
            setState(() => _subScale = v);
            _setMpvProperty('sub-scale', v.toStringAsFixed(2));
          },
        ),
      ],
    );
  }

  Widget _audioEqTab(RewindController c, RewindThemePalette p) {
    final tracks = c.player.state.tracks.audio;
    final active = c.player.state.track.audio;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _inspectorHeading('Audio Tracks', p),
        for (final t in tracks)
          if (t.id != 'auto' && t.id != 'no')
            _trackTile(
              label: [t.title, t.language].where((e) => e != null && e.isNotEmpty).join(' • ').isEmpty
                  ? 'Audio ${t.id}'
                  : [t.title, t.language].where((e) => e != null && e.isNotEmpty).join(' • '),
              selected: active.id == t.id,
              p: p,
              onTap: () => c.player.setAudioTrack(t),
            ),
        const SizedBox(height: 8),
        _compactSliderRow(
          label: 'Audio Delay',
          valueText: '${_audioDelaySeconds >= 0 ? '+' : ''}${_audioDelaySeconds.toStringAsFixed(1)}s',
          value: _audioDelaySeconds,
          min: -2.0,
          max: 2.0,
          p: p,
          onChanged: (v) {
            setState(() => _audioDelaySeconds = v);
            _setMpvProperty('audio-delay', v.toStringAsFixed(2));
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _inspectorHeading('6-Band Equalizer', p)),
            Transform.scale(
              scale: 0.78,
              child: Switch(
                value: c.settings.isEQEnabled,
                onChanged: (v) => c.setEQEnabled(v),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final preset in RewindController.preloadedEQPresets)
              InkWell(
                onTap: () => c.applyEQPreset(preset),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: (c.settings.isEQEnabled && c.settings.selectedEQPresetName == preset.name)
                        ? p.accentPrimary
                        : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    preset.name,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: (c.settings.isEQEnabled && c.settings.selectedEQPresetName == preset.name)
                          ? p.onAccent
                          : Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _compactSliderRow(
          label: 'Pre-Amp',
          valueText: '${c.settings.defaultPreAmpDB.toStringAsFixed(1)} dB',
          value: c.settings.defaultPreAmpDB.clamp(-12.0, 12.0),
          min: -12,
          max: 12,
          p: p,
          onChanged: (v) => c.setPreAmp(v),
        ),
        for (var i = 0; i < 6; i++)
          _compactSliderRow(
            label: RewindController.eqBandLabels[i],
            valueText: '${c.settings.eqBandValues[i].toStringAsFixed(1)} dB',
            value: c.settings.eqBandValues[i].clamp(-12.0, 12.0),
            min: -12,
            max: 12,
            p: p,
            onChanged: (v) => c.setEQBand(i, v),
          ),
      ],
    );
  }

  Widget _videoTab(RewindController c, RewindThemePalette p) {
    const aspects = ['Default (Fit)', 'Fill / Crop', 'Stretch Full'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _inspectorHeading('Aspect Ratio', p),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final mode in aspects)
              InkWell(
                onTap: () {
                  c.aspectMode = mode;
                  c.notifyListeners();
                },
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.aspectMode == mode ? p.accentPrimary : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    mode,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: c.aspectMode == mode ? p.onAccent : Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _inspectorHeading('Color Filters', p)),
            TextButton(
              onPressed: () => c.updateVideoFilters(
                brightness: 0,
                contrast: 0,
                saturation: 0,
                gamma: 0,
              ),
              child: const Text('Reset'),
            ),
          ],
        ),
        _compactSliderRow(
          label: 'Brightness',
          valueText: c.videoBrightness.round().toString(),
          value: c.videoBrightness.clamp(-50.0, 50.0),
          min: -50,
          max: 50,
          p: p,
          onChanged: (v) => c.updateVideoFilters(brightness: v),
        ),
        _compactSliderRow(
          label: 'Contrast',
          valueText: c.videoContrast.round().toString(),
          value: c.videoContrast.clamp(-50.0, 50.0),
          min: -50,
          max: 50,
          p: p,
          onChanged: (v) => c.updateVideoFilters(contrast: v),
        ),
        _compactSliderRow(
          label: 'Saturation',
          valueText: c.videoSaturation.round().toString(),
          value: c.videoSaturation.clamp(-50.0, 50.0),
          min: -50,
          max: 50,
          p: p,
          onChanged: (v) => c.updateVideoFilters(saturation: v),
        ),
        _compactSliderRow(
          label: 'Gamma',
          valueText: c.videoGamma.round().toString(),
          value: c.videoGamma.clamp(-50.0, 50.0),
          min: -50,
          max: 50,
          p: p,
          onChanged: (v) => c.updateVideoFilters(gamma: v),
        ),
      ],
    );
  }

  Widget _playbackTab(RewindController c, RewindThemePalette p) {
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _inspectorHeading('Playback Speed', p),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final s in speeds)
              InkWell(
                onTap: () => c.setPlaybackSpeed(s),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: (c.playbackSpeed - s).abs() < 0.02
                        ? p.accentPrimary
                        : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${s}x',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: (c.playbackSpeed - s).abs() < 0.02 ? p.onAccent : Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _inspectorHeading('Repeat Mode', p),
        Row(
          children: [
            for (final entry in [(0, 'Off'), (1, 'One'), (2, 'All')])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: () async {
                      setState(() => _repeatMode = entry.$1);
                      final mode = entry.$1 == 1
                          ? PlaylistMode.single
                          : (entry.$1 == 2 ? PlaylistMode.loop : PlaylistMode.none);
                      try {
                        await c.player.setPlaylistMode(mode);
                      } catch (_) {}
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _repeatMode == entry.$1
                            ? p.accentPrimary
                            : Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        entry.$2,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _repeatMode == entry.$1 ? p.onAccent : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _inspectorHeading('A-B Loop', p),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  c.abLoopA = c.position;
                  c.notifyListeners();
                },
                child: Text(c.abLoopA == null ? 'Set A' : 'A ${formatTimestamp(c.abLoopA!)}'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  c.abLoopB = c.position;
                  c.notifyListeners();
                },
                child: Text(c.abLoopB == null ? 'Set B' : 'B ${formatTimestamp(c.abLoopB!)}'),
              ),
            ),
            if (c.abLoopA != null || c.abLoopB != null) ...[
              const SizedBox(width: 4),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  c.abLoopA = null;
                  c.abLoopB = null;
                  c.notifyListeners();
                },
                icon: const Icon(Icons.close_rounded, size: 16),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _queueTab(RewindController c, RewindThemePalette p) {
    final queue = c.activeQueue;
    if (queue.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            'Queue is empty',
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _inspectorHeading('Up Next (${queue.length})', p),
        for (var i = 0; i < queue.length; i++) ...[
          _trackTile(
            label: '${i + 1}. ${queue[i].displayTitle(optimised: c.settings.optimiseItemNamesForDisplay)}',
            selected: c.currentItem?.filePath == queue[i].filePath,
            p: p,
            onTap: () => c.playItem(queue[i], queue: queue),
          ),
        ],
      ],
    );
  }

  Widget _trackTile({
    required String label,
    required bool selected,
    required RewindThemePalette p,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? p.accentPrimary : Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? p.onAccent : Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactSliderRow({
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required RewindThemePalette p,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
              const Spacer(),
              Text(
                valueText,
                style: TextStyle(
                  color: p.accentHighlight,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SizedBox(
            height: 24,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// Signature Rewind Cassette Segmented Scrubber with interactive drag/tap seeking,
/// A-B loop indicators, and crisp tabular timestamps.
class _CassetteSeekBar extends StatefulWidget {
  final Duration position;
  final Duration duration;
  final Color accentColor;
  final Duration? abLoopA;
  final Duration? abLoopB;
  final bool compact;
  final VoidCallback onScrubStart;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onScrubEnd;

  const _CassetteSeekBar({
    required this.position,
    required this.duration,
    required this.accentColor,
    required this.abLoopA,
    required this.abLoopB,
    required this.compact,
    required this.onScrubStart,
    required this.onSeek,
    required this.onScrubEnd,
  });

  @override
  State<_CassetteSeekBar> createState() => _CassetteSeekBarState();
}

class _CassetteSeekBarState extends State<_CassetteSeekBar> {
  double? _dragFraction;

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;
    final liveFraction = totalMs > 0
        ? (widget.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final shownFraction = _dragFraction ?? liveFraction;
    final shownPos = _dragFraction != null && totalMs > 0
        ? Duration(milliseconds: (totalMs * _dragFraction!).round())
        : widget.position;
    final remaining = widget.duration > shownPos
        ? widget.duration - shownPos
        : Duration.zero;
    final tsStyle = TextStyle(
      color: Colors.white.withOpacity(0.84),
      fontSize: widget.compact ? 10 : 11,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Row(
      children: [
        Text(formatTimestamp(shownPos), style: tsStyle),
        const SizedBox(width: 7),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final trackW = constraints.maxWidth.clamp(1.0, 2000.0);
              void seekAt(double dx) {
                final f = (dx / trackW).clamp(0.0, 1.0);
                setState(() => _dragFraction = f);
                if (totalMs > 0) {
                  widget.onSeek(Duration(milliseconds: (totalMs * f).round()));
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (d) {
                  widget.onScrubStart();
                  seekAt(d.localPosition.dx);
                },
                onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx),
                onHorizontalDragEnd: (_) {
                  setState(() => _dragFraction = null);
                  widget.onScrubEnd();
                },
                onTapDown: (d) {
                  widget.onScrubStart();
                  seekAt(d.localPosition.dx);
                  setState(() => _dragFraction = null);
                  widget.onScrubEnd();
                },
                child: SizedBox(
                  height: widget.compact ? 24 : 28,
                  child: CustomPaint(
                    painter: _CassetteScrubberPainter(
                      fraction: shownFraction,
                      accent: widget.accentColor,
                      loopA: (widget.abLoopA != null && totalMs > 0)
                          ? (widget.abLoopA!.inMilliseconds / totalMs).clamp(0.0, 1.0)
                          : null,
                      loopB: (widget.abLoopB != null && totalMs > 0)
                          ? (widget.abLoopB!.inMilliseconds / totalMs).clamp(0.0, 1.0)
                          : null,
                      isDragging: _dragFraction != null,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 7),
        Text('-${formatTimestamp(remaining)}', style: tsStyle),
      ],
    );
  }
}

class _CassetteScrubberPainter extends CustomPainter {
  final double fraction;
  final Color accent;
  final double? loopA;
  final double? loopB;
  final bool isDragging;

  _CassetteScrubberPainter({
    required this.fraction,
    required this.accent,
    required this.loopA,
    required this.loopB,
    required this.isDragging,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    const segments = 28;
    const gap = 2.0;
    final segW = ((size.width - gap * (segments - 1)) / segments).clamp(2.0, 40.0);
    final barH = isDragging ? 7.0 : 5.0;

    final filledPaint = Paint()..color = accent;
    final emptyPaint = Paint()..color = Colors.white.withOpacity(0.22);

    for (var i = 0; i < segments; i++) {
      final x = i * (segW + gap);
      final segFrac = (i + 0.5) / segments;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, midY - barH / 2, segW, barH),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, segFrac <= fraction ? filledPaint : emptyPaint);
    }

    // Optional A-B loop markers
    final markerPaint = Paint()..color = Colors.amberAccent;
    if (loopA != null) {
      final ax = loopA! * size.width;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(ax - 1, midY - 7, 2.2, 14), const Radius.circular(1)),
        markerPaint,
      );
    }
    if (loopB != null) {
      final bx = loopB! * size.width;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bx - 1, midY - 7, 2.2, 14), const Radius.circular(1)),
        markerPaint,
      );
    }

    // Playhead cap
    final thumbX = (fraction * size.width).clamp(4.0, size.width - 4.0);
    canvas.drawCircle(
      Offset(thumbX, midY),
      isDragging ? 6.5 : 5.0,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(thumbX, midY),
      isDragging ? 4.0 : 3.0,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _CassetteScrubberPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.accent != accent ||
      oldDelegate.loopA != loopA ||
      oldDelegate.loopB != loopB ||
      oldDelegate.isDragging != isDragging;
}
