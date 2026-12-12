import 'package:flutter/material.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';

class HotkeysScreen extends StatelessWidget {
  final RewindController controller;
  const HotkeysScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final p = controller.paletteFor(MediaQuery.platformBrightnessOf(context));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _groupCard(
          title: 'Playback & Navigation',
          p: p,
          items: const [
            ('Space / K', 'Play or Pause'),
            ('← / J', 'Skip Backward'),
            ('→ / L', 'Skip Forward'),
            ('[ / ]', 'Decrease / Increase Speed (±0.25x)'),
            ('Backspace', 'Reset Playback Speed to 1.0x'),
            ('N / P', 'Next / Previous Track in Queue'),
          ],
        ),
        const SizedBox(height: 16),
        _groupCard(
          title: 'Audio, Inspector & Display',
          p: p,
          items: const [
            ('↑ / ↓', 'Volume Up / Down (±5%)'),
            ('M', 'Mute / Unmute Audio'),
            ('I', 'Toggle Right Inspector Drawer'),
            ('E', 'Open Equalizer Tab'),
            ('S', 'Open Subtitles Tab'),
            ('Esc', 'Close Inspector or Return to Library'),
          ],
        ),
        const SizedBox(height: 16),
        _groupCard(
          title: 'Touch & Mobile Gestures',
          p: p,
          items: const [
            ('Double-Tap Left / Right', 'Skip Backward / Forward (±10s)'),
            ('Hold Center', 'Temporary 2.0x Speed Boost'),
            ('Swipe Left Edge ↑/↓', 'Adjust Screen Brightness'),
            ('Swipe Right Edge ↑/↓', 'Adjust Playback Volume'),
            ('Horizontal Drag', 'Precision Timeline Scrubbing'),
          ],
        ),
      ],
    );
  }

  Widget _groupCard({
    required String title,
    required RewindThemePalette p,
    required List<(String, String)> items,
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
          Text(
            title,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accentReadable),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      items[i].$2,
                      style: TextStyle(fontSize: 13, color: p.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: p.chipBg,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      items[i].$1,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: p.accentReadable,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (i < items.length - 1) Divider(height: 1, color: p.divider),
          ],
        ],
      ),
    );
  }
}
