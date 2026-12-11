import 'package:flutter/material.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';

class SettingsScreen extends StatelessWidget {
  final RewindController controller;
  final bool isCompact;

  const SettingsScreen({
    super.key,
    required this.controller,
    required this.isCompact,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = c.paletteFor(MediaQuery.platformBrightnessOf(context));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionCard(
          title: 'Appearance & Accent Colour',
          p: p,
          children: [
            _adaptiveRow(
              title: 'Appearance',
              subtitle: c.settings.appearanceMode,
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
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.accentPrimary,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.border),
                  ),
                ),
                const SizedBox(width: 12),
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
                  child: const Text('Reset Accent'),
                ),
              ],
            ),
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
        ),
        const SizedBox(height: 16),
        _sectionCard(
          title: 'Playback & Audio',
          p: p,
          children: [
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
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          title: 'Media Library',
          p: p,
          children: [
            _toggleRow(
              title: 'Optimise item names for display',
              subtitle: 'Strips release tags and underscores from anime filenames',
              value: c.settings.optimiseItemNamesForDisplay,
              p: p,
              onChanged: (v) {
                c.settings.optimiseItemNamesForDisplay = v;
                c.saveSettings();
                c.notifyListeners();
              },
            ),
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
            const SizedBox(height: 8),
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
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          title: 'Interface & Miscellaneous',
          p: p,
          children: [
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
            const SizedBox(height: 10),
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
            const SizedBox(height: 10),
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
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: c.resetAllSettings,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
              ),
              icon: const Icon(Icons.restore_rounded, size: 16),
              label: const Text('Reset All Settings to Default'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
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
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.accentReadable)),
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
      padding: const EdgeInsets.symmetric(vertical: 4),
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
