import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';

class _SettingEntry {
  final String keywords;
  final Widget widget;
  const _SettingEntry(this.keywords, this.widget);
}

class SettingsScreen extends StatelessWidget {
  final RewindController controller;
  final bool isCompact;

  const SettingsScreen({
    super.key,
    required this.controller,
    required this.isCompact,
  });

  bool _matches(String query, String keywords) {
    if (query.isEmpty) return true;
    final terms = query.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    final hay = keywords.toLowerCase();
    for (final t in terms) {
      if (!hay.contains(t)) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = c.paletteFor(MediaQuery.platformBrightnessOf(context));
    final q = c.searchQuery.trim();

    final sections = <Widget>[];

    void addSection(String title, IconData icon, List<_SettingEntry> entries) {
      final matched = entries.where((e) => _matches(q, '$title ${e.keywords}')).toList();
      if (matched.isEmpty) return;
      sections.add(
        _sectionCard(
          title: title,
          icon: icon,
          p: p,
          children: [
            for (var i = 0; i < matched.length; i++) ...[
              matched[i].widget,
              if (i < matched.length - 1) Divider(height: 18, color: p.divider),
            ],
          ],
        ),
      );
      sections.add(const SizedBox(height: 16));
    }

    // 1. Appearance & Accent Colour
    addSection('Appearance & Accent Colour', Icons.palette_rounded, [
      _SettingEntry(
        'appearance theme dark light automatic mode',
        _adaptiveRow(
          title: 'Appearance',
          subtitle: 'Switch between Automatic, Dark, and Light theme',
          p: p,
          control: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Automatic', label: Text('Auto')),
              ButtonSegment(value: 'Dark', label: Text('Dark')),
              ButtonSegment(value: 'Light', label: Text('Light')),
            ],
            selected: {c.settings.appearanceMode},
            onSelectionChanged: (s) {
              c.settings.appearanceMode = s.first;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'accent color colour wheel hsv hue saturation brightness swatch taupe theme',
        _buildAccentColorEditor(c, p),
      ),
      _SettingEntry(
        'liquid glass blur translucent floating hud surface',
        _toggleRow(
          title: 'Liquid Glass floating surfaces',
          subtitle: 'Translucent glass blur on player HUD, mini-player, and toasts',
          value: c.settings.enableLiquidGlass,
          p: p,
          onChanged: (v) {
            c.settings.enableLiquidGlass = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
    ]);

    // 2. Playback & Audio
    addSection('Playback & Audio', Icons.play_circle_outline_rounded, [
      _SettingEntry(
        'default playback speed rate tempo fast slow',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Default playback speed',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.chipBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${c.settings.defaultPlaybackSpeed.toStringAsFixed(2)}x',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.accentReadable,
                    ),
                  ),
                ),
              ],
            ),
            Slider(
              value: c.settings.defaultPlaybackSpeed.clamp(0.25, 3.0),
              min: 0.25,
              max: 3.0,
              divisions: 11,
              activeColor: p.accentPrimary,
              onChanged: (v) {
                c.settings.defaultPlaybackSpeed = (v * 4).round() / 4.0;
                c.saveSettings();
                c.notifyListeners();
              },
            ),
          ],
        ),
      ),
      _SettingEntry(
        'resume playback continue watching timestamp position always ask never',
        _adaptiveRow(
          title: 'Resume playback',
          subtitle: 'Continue videos from your last saved timestamp',
          p: p,
          control: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Always', label: Text('Always')),
              ButtonSegment(value: 'Ask', label: Text('Ask')),
              ButtonSegment(value: 'Never', label: Text('Never')),
            ],
            selected: {c.settings.resumePlaybackMode},
            onSelectionChanged: (s) {
              c.settings.resumePlaybackMode = s.first;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'auto play next item episode queue series playlist',
        _toggleRow(
          title: 'Automatically play next item',
          subtitle: 'Continues to the next episode in series folders & playlists',
          value: c.settings.autoPlayNextItem,
          p: p,
          onChanged: (v) {
            c.settings.autoPlayNextItem = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'time stretching audio pitch scaletempo2 speed',
        _toggleRow(
          title: 'Time-stretching audio (scaletempo2)',
          subtitle: 'Preserves natural pitch when speeding up playback',
          value: c.settings.timeStretchAudio,
          p: p,
          onChanged: (v) {
            c.settings.timeStretchAudio = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'equalizer eq 6 band preamp audio filter preset',
        _toggleRow(
          title: '6-Band Audio Equalizer',
          subtitle: c.settings.isEQEnabled
              ? (c.settings.selectedEQPresetName.isEmpty
                  ? 'Active (Custom curve)'
                  : 'Active preset: ${c.settings.selectedEQPresetName}')
              : 'Off by default (pure passthrough)',
          value: c.settings.isEQEnabled,
          p: p,
          onChanged: c.setEQEnabled,
        ),
      ),
    ]);

    // 3. Gestures & Controls
    addSection('Gestures & Controls', Icons.touch_app_rounded, [
      _SettingEntry(
        'double tap skip forward backward seek jump',
        _toggleRow(
          title: 'Double-tap left / right to skip',
          subtitle: 'Tap the left or right third of the video to jump',
          value: c.settings.doubleTapToSkip,
          p: p,
          onChanged: (v) {
            c.settings.doubleTapToSkip = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'skip duration seconds jump interval 5 10 15 30',
        _adaptiveRow(
          title: 'Skip duration',
          subtitle: 'Seconds jumped per skip button or double-tap',
          p: p,
          control: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 5, label: Text('5s')),
              ButtonSegment(value: 10, label: Text('10s')),
              ButtonSegment(value: 15, label: Text('15s')),
              ButtonSegment(value: 30, label: Text('30s')),
            ],
            selected: {[5, 10, 15, 30].contains(c.settings.skipDurationSeconds.round()) ? c.settings.skipDurationSeconds.round() : 10},
            onSelectionChanged: (s) {
              c.settings.skipDurationSeconds = s.first.toDouble();
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'long press hold center 2x speed boost touch',
        _toggleRow(
          title: 'Long-press center for 2.0x speed',
          subtitle: 'Hold the center of the player to temporarily play at 2.0x',
          value: c.settings.longTouchToSpeedUp,
          p: p,
          onChanged: (v) {
            c.settings.longTouchToSpeedUp = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'swipe left edge brightness dim vertical gesture',
        _toggleRow(
          title: 'Swipe left edge for brightness',
          subtitle: 'Drag vertically on the left half of the player',
          value: c.settings.swipeUpDownForBrightness,
          p: p,
          onChanged: (v) {
            c.settings.swipeUpDownForBrightness = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'swipe right edge volume audio vertical gesture',
        _toggleRow(
          title: 'Swipe right edge for volume',
          subtitle: 'Drag vertically on the right half of the player',
          value: c.settings.swipeUpDownForVolume,
          p: p,
          onChanged: (v) {
            c.settings.swipeUpDownForVolume = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
    ]);

    // 4. Media Library
    addSection('Media Library & Metadata', Icons.video_library_rounded, [
      _SettingEntry(
        'optimise optimize item names display clean filename anime tags',
        _toggleRow(
          title: 'Optimise item names for display',
          subtitle: 'Strips release tags and underscores from filenames',
          value: c.settings.optimiseItemNamesForDisplay,
          p: p,
          onChanged: (v) {
            c.settings.optimiseItemNamesForDisplay = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'disable automatic media grouping series folders anime',
        _toggleRow(
          title: 'Disable automatic media grouping',
          subtitle: 'Show all episodes individually instead of grouping by series',
          value: c.settings.disableAutoMediaGrouping,
          p: p,
          onChanged: (v) {
            c.settings.disableAutoMediaGrouping = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'default sort order unwatched title recently added',
        _adaptiveRow(
          title: 'Default sort order',
          subtitle: c.settings.sortOption,
          p: p,
          control: DropdownButton<String>(
            value: c.settings.sortOption,
            underline: const SizedBox.shrink(),
            items: const [
              'Unwatched First',
              'Title (A-Z)',
              'Recently Added',
            ].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
            onChanged: (v) {
              if (v == null) return;
              c.settings.sortOption = v;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'rescan scan library documents folder refresh recent watch history clear',
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              onPressed: () => c.scanDocumentsFolder(silent: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: p.chipBg,
                foregroundColor: p.accentReadable,
                elevation: 0,
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Force Rescan Rewind Folder'),
            ),
            OutlinedButton.icon(
              onPressed: c.clearRecentHistory,
              style: OutlinedButton.styleFrom(
                foregroundColor: p.textSecondary,
                side: BorderSide(color: p.border),
              ),
              icon: const Icon(Icons.history_toggle_off_rounded, size: 16),
              label: const Text('Clear Watch History'),
            ),
          ],
        ),
      ),
    ]);

    // 5. Network & Wi-Fi Share
    addSection('Network & Wi-Fi Share', Icons.wifi_tethering_rounded, [
      _SettingEntry(
        'wifi wi-fi sharing upload server local network browser',
        _toggleRow(
          title: 'Sharing via Wi-Fi',
          subtitle: c.settings.wifiSharingEnabled
              ? 'Active at ${c.wifiAddress}'
              : 'Transfer videos and music over your local network',
          value: c.settings.wifiSharingEnabled,
          p: p,
          onChanged: (v) => c.toggleWiFiSharing(v),
        ),
      ),
    ]);

    // 6. Interface, Notifications & About
    addSection('Interface, Notifications & About', Icons.tune_rounded, [
      _SettingEntry(
        'toast messages notifications off minimal full popup',
        _adaptiveRow(
          title: 'Toast messages',
          subtitle: c.settings.toastDisplayMode,
          p: p,
          control: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Off', label: Text('Off')),
              ButtonSegment(value: 'Minimal', label: Text('Minimal')),
              ButtonSegment(value: 'Full', label: Text('Full')),
            ],
            selected: {c.settings.toastDisplayMode},
            onSelectionChanged: (s) {
              c.settings.toastDisplayMode = s.first;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'toast position top bottom left right center corner',
        _adaptiveRow(
          title: 'Toast position',
          subtitle: c.settings.toastPosition,
          p: p,
          control: DropdownButton<String>(
            value: c.settings.toastPosition,
            underline: const SizedBox.shrink(),
            items: const [
              'Top Left',
              'Middle-Top',
              'Top Right',
              'Center',
              'Bottom Left',
              'Middle-Bottom',
              'Bottom Right',
            ].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
            onChanged: (v) {
              if (v == null) return;
              c.settings.toastPosition = v;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'about rewind version libmpv nostalgic legacy reset default',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RewindCassetteLogo(height: 22, accentColor: p.accentPrimary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rewind Media Player',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.textPrimary),
                      ),
                      Text(
                        'Nostalgic yet modernised legacy • libmpv GPU Engine',
                        style: TextStyle(fontSize: 11, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _confirmResetAll(context, c),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
              ),
              icon: const Icon(Icons.restore_rounded, size: 16),
              label: const Text('Reset All Settings to Default'),
            ),
          ],
        ),
      ),
    ]);

    return ListView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, c.currentItem != null ? 96 : 28),
      children: [
        if (q.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Icon(Icons.filter_list_rounded, size: 15, color: p.accentReadable),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Filtering settings for "$q"',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        if (sections.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: p.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Text(
              'No settings match "$q". Try searching for accent, speed, subtitles, gestures, or Wi-Fi.',
              style: TextStyle(fontSize: 13, color: p.textSecondary),
            ),
          )
        else
          ...sections,
      ],
    );
  }

  Widget _buildAccentColorEditor(RewindController c, RewindThemePalette p) {
    const presets = <(String, double, double, double)>[
      ('Warm Taupe', 8.0, 0.09, 0.65),
      ('Crimson', 352.0, 0.72, 0.85),
      ('Ocean', 210.0, 0.68, 0.88),
      ('Emerald', 152.0, 0.62, 0.78),
      ('Violet', 268.0, 0.58, 0.86),
      ('Amber', 36.0, 0.78, 0.90),
    ];

    final wheel = Center(
      child: _HsvColorWheel(
        hue: c.settings.accentHue,
        saturation: c.settings.accentSaturation,
        value: c.settings.accentValue,
        size: isCompact ? 176 : 168,
        onChanged: (h, s) {
          c.settings.accentHue = h;
          c.settings.accentSaturation = s;
          c.saveSettings();
          c.notifyListeners();
        },
      ),
    );

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: p.accentPrimary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.border),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Hue ${c.settings.accentHue.round()}° • Sat ${(c.settings.accentSaturation * 100).round()}% • Bri ${(c.settings.accentValue * 100).round()}%',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () {
                c.settings.accentHue = RewindStyle.defaultAccentHue;
                c.settings.accentSaturation = RewindStyle.defaultAccentSaturation;
                c.settings.accentValue = RewindStyle.defaultAccentValue;
                c.saveSettings();
                c.notifyListeners();
              },
              child: const Text('Reset'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (name, h, s, v) in presets)
              Tooltip(
                message: name,
                child: InkWell(
                  onTap: () {
                    c.settings.accentHue = h;
                    c.settings.accentSaturation = s;
                    c.settings.accentValue = v;
                    c.saveSettings();
                    c.notifyListeners();
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: HSVColor.fromAHSV(1.0, h, s, v).toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: (c.settings.accentHue - h).abs() < 4 &&
                                (c.settings.accentSaturation - s).abs() < 0.05
                            ? Colors.white
                            : p.border,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _hsbSlider('Hue', c.settings.accentHue, 0, 360, p, (v) {
          c.settings.accentHue = v;
          c.saveSettings();
          c.notifyListeners();
        }),
        _hsbSlider('Saturation', c.settings.accentSaturation, 0, 1, p, (v) {
          c.settings.accentSaturation = v;
          c.saveSettings();
          c.notifyListeners();
        }),
        _hsbSlider('Brightness', c.settings.accentValue, 0.35, 1, p, (v) {
          c.settings.accentValue = v;
          c.saveSettings();
          c.notifyListeners();
        }),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [wheel, const SizedBox(height: 14), controls],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        wheel,
        const SizedBox(width: 22),
        Expanded(child: controls),
      ],
    );
  }

  Future<void> _confirmResetAll(BuildContext context, RewindController c) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All Settings?'),
        content: const Text(
          'This restores Rewind\'s default warm taupe accent, gestures, equalizer, and interface preferences.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await c.resetAllSettings();
    }
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required RewindThemePalette p,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: p.accentReadable),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accentReadable),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _toggleRow({
    required String title,
    required String subtitle,
    required bool value,
    required RewindThemePalette p,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
                Text(subtitle, style: TextStyle(fontSize: 11, color: p.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(value: value, activeColor: p.accentPrimary, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _adaptiveRow({
    required String title,
    required String subtitle,
    required RewindThemePalette p,
    required Widget control,
  }) {
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary)),
        Text(subtitle, style: TextStyle(fontSize: 11, color: p.textSecondary)),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [header, const SizedBox(height: 8), control],
      );
    }
    return Row(
      children: [Expanded(child: header), const SizedBox(width: 12), control],
    );
  }

  Widget _hsbSlider(
    String label,
    double value,
    double min,
    double max,
    RewindThemePalette p,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 72, child: Text(label, style: TextStyle(fontSize: 11, color: p.textSecondary))),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: p.accentPrimary,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// Interactive circular HSV colour wheel matching Rewind SwiftUI's accent picker.
class _HsvColorWheel extends StatelessWidget {
  final double hue;
  final double saturation;
  final double value;
  final double size;
  final void Function(double hue, double saturation) onChanged;

  const _HsvColorWheel({
    required this.hue,
    required this.saturation,
    required this.value,
    required this.size,
    required this.onChanged,
  });

  void _handlePoint(Offset localPosition) {
    final radius = size / 2;
    final dx = localPosition.dx - radius;
    final dy = localPosition.dy - radius;
    final dist = math.sqrt(dx * dx + dy * dy);
    final sat = (dist / radius).clamp(0.0, 1.0);
    var angle = math.atan2(dy, dx) * 180.0 / math.pi;
    if (angle < 0) angle += 360.0;
    onChanged(angle, sat);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanDown: (d) => _handlePoint(d.localPosition),
      onPanUpdate: (d) => _handlePoint(d.localPosition),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _HsvWheelPainter(
            hue: hue,
            saturation: saturation,
            value: value,
          ),
        ),
      ),
    );
  }
}

class _HsvWheelPainter extends CustomPainter {
  final double hue;
  final double saturation;
  final double value;

  const _HsvWheelPainter({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Full 360° hue sweep gradient
    final hueColors = <Color>[
      for (var deg = 0; deg <= 360; deg += 30)
        HSVColor.fromAHSV(1.0, deg % 360.0, 1.0, value).toColor(),
    ];
    final sweepPaint = Paint()
      ..shader = SweepGradient(colors: hueColors).createShader(rect);
    canvas.drawCircle(center, radius, sweepPaint);

    // Radial desaturation from center (white scaled by value) to transparent edge
    final centerNeutral = HSVColor.fromAHSV(1.0, 0.0, 0.0, value).toColor();
    final radialPaint = Paint()
      ..shader = RadialGradient(
        colors: [centerNeutral, centerNeutral.withOpacity(0.0)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, radialPaint);

    // Subtle outer border ring
    canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withOpacity(0.22),
    );

    // Draggable thumb marker
    final rad = hue * math.pi / 180.0;
    final thumbDist = saturation.clamp(0.0, 1.0) * (radius - 8);
    final thumbOffset = Offset(
      center.dx + math.cos(rad) * thumbDist,
      center.dy + math.sin(rad) * thumbDist,
    );

    canvas.drawCircle(
      thumbOffset,
      9,
      Paint()..color = Colors.black.withOpacity(0.45),
    );
    canvas.drawCircle(
      thumbOffset,
      7.5,
      Paint()..color = HSVColor.fromAHSV(1.0, hue, saturation, value).toColor(),
    );
    canvas.drawCircle(
      thumbOffset,
      7.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _HsvWheelPainter oldDelegate) {
    return oldDelegate.hue != hue ||
        oldDelegate.saturation != saturation ||
        oldDelegate.value != value;
  }
}
