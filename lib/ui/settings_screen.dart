import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';

class _SettingEntry {
  final String keywords;
  final Widget widget;
  const _SettingEntry(this.keywords, this.widget);
}

class SettingsScreen extends StatefulWidget {
  final RewindController controller;
  final bool isCompact;

  const SettingsScreen({
    super.key,
    required this.controller,
    required this.isCompact,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _hardwareDecoding = true;
  double _defaultSubScale = 1.0;

  bool _matches(String query, String keywords) {
    if (query.isEmpty) return true;
    final terms = query.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    final hay = keywords.toLowerCase();
    for (final t in terms) {
      if (!hay.contains(t)) return false;
    }
    return true;
  }

  Future<void> _setMpvProp(String key, String value) async {
    final platform = widget.controller.player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty(key, value);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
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
              if (i < matched.length - 1) Divider(height: 14, color: p.divider),
            ],
          ],
        ),
      );
      sections.add(const SizedBox(height: 11));
    }

    // 1. Appearance & Accent Colour
    addSection('Appearance & Accent Colour', Icons.palette_rounded, [
      _SettingEntry(
        'appearance theme dark light automatic mode',
        _adaptiveRow(
          title: 'Appearance',
          subtitle: 'Switch between Automatic, Dark, and Light theme',
          p: p,
          control: _pillSegmented<String>(
            options: const [
              ('Automatic', 'Auto'),
              ('Dark', 'Dark'),
              ('Light', 'Light'),
            ],
            selected: c.settings.appearanceMode,
            p: p,
            onSelected: (v) {
              c.settings.appearanceMode = v;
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
          subtitle: 'Translucent blur on player HUD, mini-player, and toasts',
          value: c.settings.enableLiquidGlass,
          p: p,
          onChanged: (v) {
            c.settings.enableLiquidGlass = v;
            c.saveSettings();
            c.notifyListeners();
          },
        ),
      ),
      _SettingEntry(
        'toast notifications banners mode off minimal full position',
        _adaptiveRow(
          title: 'Toast notifications',
          subtitle: 'Display feedback pills for playback and library actions',
          p: p,
          control: _pillSegmented<String>(
            options: const [
              ('Off', 'Off'),
              ('Minimal', 'Minimal'),
              ('Full', 'Full'),
            ],
            selected: c.settings.toastDisplayMode,
            p: p,
            onSelected: (v) {
              c.settings.toastDisplayMode = v;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
    ]);

    // 2. Playback & Video
    addSection('Playback & Video', Icons.play_circle_outline_rounded, [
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
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                ),
                _valueChip('${c.settings.defaultPlaybackSpeed.toStringAsFixed(2)}x', p),
              ],
            ),
            const SizedBox(height: 6),
            _pillSegmented<double>(
              options: const [
                (0.75, '0.75x'),
                (1.0, '1.0x'),
                (1.25, '1.25x'),
                (1.5, '1.5x'),
                (2.0, '2.0x'),
              ],
              selected: c.settings.defaultPlaybackSpeed,
              p: p,
              onSelected: (v) {
                c.settings.defaultPlaybackSpeed = v;
                c.setPlaybackSpeed(v);
                c.saveSettings();
              },
            ),
          ],
        ),
      ),
      _SettingEntry(
        'resume playback continue watching always ask never position',
        _adaptiveRow(
          title: 'Resume playback',
          subtitle: 'Continue from your last watched timestamp',
          p: p,
          control: _pillSegmented<String>(
            options: const [
              ('Always', 'Always'),
              ('Ask', 'Ask'),
              ('Never', 'Never'),
            ],
            selected: c.settings.resumePlaybackMode,
            p: p,
            onSelected: (v) {
              c.settings.resumePlaybackMode = v;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'auto play next episode item queue continuous',
        _toggleRow(
          title: 'Auto-play next item',
          subtitle: 'Automatically start the next episode or track in queue',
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
        'aspect ratio fit fill crop stretch video scaling',
        _adaptiveRow(
          title: 'Default aspect ratio',
          subtitle: 'How video fits inside the player stage',
          p: p,
          control: _pillSegmented<String>(
            options: const [
              ('Default (Fit)', 'Fit'),
              ('Fill / Crop', 'Fill'),
              ('Stretch Full', 'Stretch'),
            ],
            selected: c.aspectMode,
            p: p,
            onSelected: (v) {
              c.aspectMode = v;
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'hardware decoding gpu hwdec hevc 10bit performance',
        _toggleRow(
          title: 'Hardware video decoding',
          subtitle: 'Use GPU acceleration for 10-bit HEVC and 4K MKV streams',
          value: _hardwareDecoding,
          p: p,
          onChanged: (v) {
            setState(() => _hardwareDecoding = v);
            _setMpvProp('hwdec', v ? 'auto-safe' : 'no');
            c.showToast(v ? 'Hardware Decoding On' : 'Software Decoding On');
          },
        ),
      ),
      _SettingEntry(
        'subtitle scale size font captions',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Default subtitle scale',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                ),
                _valueChip('${(_defaultSubScale * 100).round()}%', p),
              ],
            ),
            SizedBox(
              height: 28,
              child: Slider(
                value: _defaultSubScale,
                min: 0.6,
                max: 1.8,
                onChanged: (v) {
                  setState(() => _defaultSubScale = v);
                  _setMpvProp('sub-scale', v.toStringAsFixed(2));
                },
              ),
            ),
          ],
        ),
      ),
    ]);

    // 3. Audio & 6-Band Equalizer
    addSection('Audio & 6-Band Equalizer', Icons.equalizer_rounded, [
      _SettingEntry(
        'time stretch pitch lock audio speed natural voice',
        _toggleRow(
          title: 'Pitch-locked time-stretch',
          subtitle: 'Keep voices natural when playing faster or slower than 1.0x',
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
        'equalizer eq enable bass voice cinema treble preset preamp bands',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _toggleRow(
              title: 'Enable 6-Band Equalizer',
              subtitle: c.settings.isEQEnabled
                  ? 'Active preset: ${c.settings.selectedEQPresetName.isEmpty ? 'Custom' : c.settings.selectedEQPresetName}'
                  : 'Bypassed for pure bit-accurate audio output',
              value: c.settings.isEQEnabled,
              p: p,
              onChanged: (v) => c.setEQEnabled(v),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in RewindController.preloadedEQPresets)
                  InkWell(
                    onTap: () => c.applyEQPreset(preset),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: (c.settings.isEQEnabled &&
                                c.settings.selectedEQPresetName == preset.name)
                            ? p.accentPrimary
                            : p.secondaryCardBg,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: (c.settings.isEQEnabled &&
                                  c.settings.selectedEQPresetName == preset.name)
                              ? p.accentPrimary
                              : p.border,
                        ),
                      ),
                      child: Text(
                        preset.name,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: (c.settings.isEQEnabled &&
                                  c.settings.selectedEQPresetName == preset.name)
                              ? p.onAccent
                              : p.textPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (c.settings.isEQEnabled) ...[
              const SizedBox(height: 10),
              _eqSliderRow(
                label: 'Pre-Amp',
                value: c.settings.defaultPreAmpDB,
                p: p,
                onChanged: (v) => c.setPreAmp(v),
              ),
              for (var i = 0; i < 6; i++)
                _eqSliderRow(
                  label: RewindController.eqBandLabels[i],
                  value: c.settings.eqBandValues[i],
                  p: p,
                  onChanged: (v) => c.setEQBand(i, v),
                ),
            ],
          ],
        ),
      ),
    ]);

    // 4. Gestures & Player Controls
    addSection('Gestures & Controls', Icons.touch_app_rounded, [
      _SettingEntry(
        'double tap left right skip seek jump',
        _toggleRow(
          title: 'Double-tap left / right to skip',
          subtitle: 'Tap the left or right third of the player to jump',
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
        'skip duration seconds jump 5s 10s 15s 30s',
        _adaptiveRow(
          title: 'Skip duration',
          subtitle: 'Seconds jumped per skip button or double-tap',
          p: p,
          control: _pillSegmented<double>(
            options: const [
              (5.0, '5s'),
              (10.0, '10s'),
              (15.0, '15s'),
              (30.0, '30s'),
            ],
            selected: c.settings.skipDurationSeconds,
            p: p,
            onSelected: (v) {
              c.settings.skipDurationSeconds = v;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
      ),
      _SettingEntry(
        'long press hold center 2.0x speed up',
        _toggleRow(
          title: 'Long-press center for 2.0x speed',
          subtitle: 'Hold the video stage to temporarily speed up to 2.0x',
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
        'swipe left edge brightness dim',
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
        'swipe right edge volume loudness',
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
      _SettingEntry(
        'customize hud player floating bar landscape',
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Customize Player HUD',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                  Text(
                    'Opens in landscape with all 19 floating modules',
                    style: TextStyle(fontSize: 11, color: p.textSecondary),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () {
                c.selectedTab = 'Customize Player';
                c.notifyListeners();
              },
              icon: const Icon(Icons.dashboard_customize_rounded, size: 15),
              label: const Text('Customize'),
            ),
          ],
        ),
      ),
    ]);

    // 5. Media Library, Wi-Fi Sharing & Maintenance
    addSection('Media Library & Wi-Fi Sharing', Icons.video_library_rounded, [
      _SettingEntry(
        'optimise optimize item names filenames release tags clean',
        _toggleRow(
          title: 'Optimise item names for display',
          subtitle: 'Strips release brackets, tags, and underscores from titles',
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
        'disable auto media grouping folders series',
        _toggleRow(
          title: 'Disable automatic series grouping',
          subtitle: 'Show every video file flat instead of grouping episodes',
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
        'wifi sharing http server upload lan transfer',
        _toggleRow(
          title: 'Wi-Fi File Sharing',
          subtitle: c.settings.wifiSharingEnabled
              ? 'Active at ${c.wifiAddress}'
              : 'Upload media from any browser on your local network',
          value: c.settings.wifiSharingEnabled,
          p: p,
          onChanged: (v) => c.toggleWiFiSharing(v),
        ),
      ),
      _SettingEntry(
        'rescan library clear watch history reset all settings',
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => c.scanDocumentsFolder(silent: false),
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Rescan Library'),
            ),
            OutlinedButton.icon(
              onPressed: () => c.clearRecentHistory(),
              icon: const Icon(Icons.history_toggle_off_rounded, size: 15),
              label: const Text('Clear Watch History'),
            ),
            OutlinedButton.icon(
              onPressed: () => c.resetAllSettings(),
              icon: const Icon(Icons.restore_rounded, size: 15),
              label: const Text('Reset All Settings'),
            ),
          ],
        ),
      ),
    ]);

    // 6. About Rewind
    addSection('About Rewind', Icons.info_outline_rounded, [
      _SettingEntry(
        'about rewind version nostalgic legacy libmpv mkv hevc',
        Row(
          children: [
            RewindCassetteLogo(
              height: 44,
              accentColor: p.accentPrimary,
              showBackdrop: true,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rewind',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.textPrimary),
                  ),
                  Text(
                    'Nostalgic yet modernised legacy',
                    style: TextStyle(fontSize: 11.5, color: p.textSecondary),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'libmpv Engine • 10-bit HEVC • Dual Audio • ASS/SRT',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: p.accentReadable,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ]);

    if (sections.isEmpty) {
      return Center(
        child: Text(
          'No settings match "$q"',
          style: TextStyle(color: p.textSecondary, fontSize: 13),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.all(widget.isCompact ? 11 : 18),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(children: sections),
          ),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required RewindThemePalette p,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: p.accentPrimary),
              const SizedBox(width: 7),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: p.accentReadable,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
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
    if (widget.isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 11, color: p.textSecondary)),
          const SizedBox(height: 8),
          control,
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary)),
              Text(subtitle, style: TextStyle(fontSize: 11, color: p.textSecondary)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        control,
      ],
    );
  }

  Widget _toggleRow({
    required String title,
    required String subtitle,
    required bool value,
    required RewindThemePalette p,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary)),
              const SizedBox(height: 1),
              Text(subtitle, style: TextStyle(fontSize: 11, color: p.textSecondary)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Transform.scale(
          scale: 0.84,
          child: Switch(value: value, onChanged: onChanged),
        ),
      ],
    );
  }

  /// Crisp non-wrapping custom segmented pill bar strictly bound to p.accentPrimary.
  Widget _pillSegmented<T>({
    required List<(T, String)> options,
    required T selected,
    required RewindThemePalette p,
    required ValueChanged<T> onSelected,
  }) {
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: p.secondaryCardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: widget.isCompact ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final opt in options)
            if (widget.isCompact)
              Expanded(
                child: _pillSegmentItem(
                  label: opt.$2,
                  active: opt.$1 == selected,
                  p: p,
                  onTap: () => onSelected(opt.$1),
                ),
              )
            else
              _pillSegmentItem(
                label: opt.$2,
                active: opt.$1 == selected,
                p: p,
                onTap: () => onSelected(opt.$1),
              ),
        ],
      ),
    );
  }

  Widget _pillSegmentItem({
    required String label,
    required bool active,
    required RewindThemePalette p,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? p.accentPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active ? p.onAccent : p.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _valueChip(String text, RewindThemePalette p) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: p.chipBg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.accentReadable),
        ),
      );

  Widget _eqSliderRow({
    required String label,
    required double value,
    required RewindThemePalette p,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(label, style: TextStyle(fontSize: 11, color: p.textSecondary)),
        ),
        Expanded(
          child: SizedBox(
            height: 26,
            child: Slider(
              value: value.clamp(-12.0, 12.0),
              min: -12,
              max: 12,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: p.accentReadable),
          ),
        ),
      ],
    );
  }

  Widget _buildAccentColorEditor(RewindController c, RewindThemePalette p) {
    const swatches = [
      (RewindStyle.defaultAccentHue, RewindStyle.defaultAccentSaturation, RewindStyle.defaultAccentValue),
      (350.0, 0.72, 0.88),
      (208.0, 0.72, 0.88),
      (148.0, 0.62, 0.78),
      (270.0, 0.58, 0.86),
      (36.0, 0.78, 0.90),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: _HsvColorWheel(
            hue: c.settings.accentHue,
            saturation: c.settings.accentSaturation,
            value: c.settings.accentValue,
            size: widget.isCompact ? 132 : 148,
            onChanged: (h, s) {
              c.settings.accentHue = h;
              c.settings.accentSaturation = s;
              c.saveSettings();
              c.notifyListeners();
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: p.accentPrimary,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: p.border),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'Hue ${c.settings.accentHue.round()}° • Sat ${(c.settings.accentSaturation * 100).round()}% • Bri ${(c.settings.accentValue * 100).round()}%',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: p.textSecondary),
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
            for (final sw in swatches)
              InkWell(
                onTap: () {
                  c.settings.accentHue = sw.$1;
                  c.settings.accentSaturation = sw.$2;
                  c.settings.accentValue = sw.$3;
                  c.saveSettings();
                  c.notifyListeners();
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: HSVColor.fromAHSV(1.0, sw.$1, sw.$2, sw.$3).toColor(),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(0.28), width: 1.5),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        _hsvSliderRow('Hue', c.settings.accentHue, 0, 360, p, (v) {
          c.settings.accentHue = v;
          c.saveSettings();
          c.notifyListeners();
        }),
        _hsvSliderRow('Sat', c.settings.accentSaturation, 0, 1, p, (v) {
          c.settings.accentSaturation = v;
          c.saveSettings();
          c.notifyListeners();
        }),
        _hsvSliderRow('Bri', c.settings.accentValue, 0.25, 1, p, (v) {
          c.settings.accentValue = v;
          c.saveSettings();
          c.notifyListeners();
        }),
      ],
    );
  }

  Widget _hsvSliderRow(
    String label,
    double value,
    double min,
    double max,
    RewindThemePalette p,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(label, style: TextStyle(fontSize: 11, color: p.textSecondary)),
        ),
        Expanded(
          child: SizedBox(
            height: 26,
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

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

  void _handleOffset(Offset local) {
    final r = size / 2;
    final dx = local.dx - r;
    final dy = local.dy - r;
    final dist = math.sqrt(dx * dx + dy * dy);
    final sat = (dist / r).clamp(0.0, 1.0);
    var angle = math.atan2(dy, dx) * 180.0 / math.pi;
    if (angle < 0) angle += 360.0;
    onChanged(angle, sat);
  }

  @override
  Widget build(BuildContext context) {
    final r = size / 2;
    final rad = hue * math.pi / 180.0;
    final thumbX = r + math.cos(rad) * (saturation * r);
    final thumbY = r + math.sin(rad) * (saturation * r);

    return GestureDetector(
      onPanDown: (d) => _handleOffset(d.localPosition),
      onPanUpdate: (d) => _handleOffset(d.localPosition),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _ColorWheelPainter(
            brightness: value,
            thumbOffset: Offset(thumbX, thumbY),
          ),
        ),
      ),
    );
  }
}

class _ColorWheelPainter extends CustomPainter {
  final double brightness;
  final Offset thumbOffset;

  _ColorWheelPainter({required this.brightness, required this.thumbOffset});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final sweepColors = List<Color>.generate(
      13,
      (i) => HSVColor.fromAHSV(1.0, (i * 30.0) % 360.0, 1.0, brightness).toColor(),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = SweepGradient(colors: sweepColors).createShader(rect),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            HSVColor.fromAHSV(1.0, 0, 0, brightness).toColor(),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
    canvas.drawCircle(
      thumbOffset,
      7.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(covariant _ColorWheelPainter oldDelegate) =>
      oldDelegate.brightness != brightness || oldDelegate.thumbOffset != thumbOffset;
}
