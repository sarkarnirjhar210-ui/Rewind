import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';

class HudModuleInfo {
  final String id;
  final String label;
  final IconData icon;
  const HudModuleInfo(this.id, this.label, this.icon);
}

/// Persisted Customize HUD layout shared live between CustomizeHudScreen and PlayerScreen.
/// Matches SwiftUI Rewind's full 19-module floating HUD (7 Top + 12 Bottom) + compact scale.
class HudLayoutStore extends ChangeNotifier {
  static final HudLayoutStore instance = HudLayoutStore._();
  HudLayoutStore._();

  static const _storageKey = 'rewind_hud_layout_v2';

  static const List<HudModuleInfo> allTopModules = [
    HudModuleInfo('back', 'Library Back', Icons.chevron_left_rounded),
    HudModuleInfo('logo', 'Rewind Logo', Icons.album_rounded),
    HudModuleInfo('title', 'Folder & Title', Icons.subtitles_outlined),
    HudModuleInfo('lock', 'Screen Lock', Icons.lock_outline_rounded),
    HudModuleInfo('sleep', 'Sleep Timer', Icons.bedtime_rounded),
    HudModuleInfo('wifi', 'Wi-Fi Share', Icons.wifi_tethering_rounded),
    HudModuleInfo('inspector', 'Inspector Drawer', Icons.tune_rounded),
  ];

  static const List<HudModuleInfo> allBottomModules = [
    HudModuleInfo('prev', 'Previous Track', Icons.skip_previous_rounded),
    HudModuleInfo('play', 'Play / Pause', Icons.play_arrow_rounded),
    HudModuleInfo('next', 'Next Track', Icons.skip_next_rounded),
    HudModuleInfo('skip_back', 'Skip Backward', Icons.replay_10_rounded),
    HudModuleInfo('skip_fwd', 'Skip Forward', Icons.forward_10_rounded),
    HudModuleInfo('repeat', 'Repeat / Loop', Icons.repeat_rounded),
    HudModuleInfo('seek', 'Cassette Seek Bar', Icons.linear_scale_rounded),
    HudModuleInfo('volume', 'Volume & Mute', Icons.volume_up_rounded),
    HudModuleInfo('subtitles', 'Subtitles', Icons.closed_caption_rounded),
    HudModuleInfo('audio', 'Audio & EQ', Icons.equalizer_rounded),
    HudModuleInfo('queue', 'Up Next Queue', Icons.queue_music_rounded),
    HudModuleInfo('settings', 'Speed & Video', Icons.speed_rounded),
  ];

  List<String> topOrder = allTopModules.map((e) => e.id).toList();
  List<String> bottomOrder = allBottomModules.map((e) => e.id).toList();
  Set<String> hiddenIds = {'wifi'};
  bool compactHud = true;
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final t = List<String>.from(m['topOrder'] ?? const []);
      final b = List<String>.from(m['bottomOrder'] ?? const []);
      final h = Set<String>.from(m['hiddenIds'] ?? const []);
      final validTopIds = allTopModules.map((e) => e.id).toSet();
      final validBottomIds = allBottomModules.map((e) => e.id).toSet();
      if (t.length == allTopModules.length && t.toSet().containsAll(validTopIds)) {
        topOrder = t;
      }
      if (b.length == allBottomModules.length && b.toSet().containsAll(validBottomIds)) {
        bottomOrder = b;
      }
      hiddenIds = h;
      compactHud = m['compactHud'] as bool? ?? true;
      notifyListeners();
    } catch (_) {}
  }

  bool isVisible(String id) => !hiddenIds.contains(id);

  Future<void> setCompactHud(bool value) async {
    compactHud = value;
    await _save();
    notifyListeners();
  }

  Future<void> toggleVisibility(String id) async {
    if (hiddenIds.contains(id)) {
      hiddenIds.remove(id);
    } else {
      hiddenIds.add(id);
    }
    await _save();
    notifyListeners();
  }

  Future<void> moveModule({
    required bool isTop,
    required int index,
    required int delta,
  }) async {
    final list = isTop ? topOrder : bottomOrder;
    final target = index + delta;
    if (target < 0 || target >= list.length) return;
    final item = list.removeAt(index);
    list.insert(target, item);
    await _save();
    notifyListeners();
  }

  Future<void> applyPreset(String preset) async {
    topOrder = allTopModules.map((e) => e.id).toList();
    bottomOrder = allBottomModules.map((e) => e.id).toList();
    if (preset == 'minimal') {
      hiddenIds = {
        'logo',
        'sleep',
        'wifi',
        'prev',
        'next',
        'repeat',
        'volume',
        'audio',
        'queue',
        'settings',
      };
    } else if (preset == 'audio') {
      hiddenIds = {
        'wifi',
        'subtitles',
        'settings',
      };
    } else {
      // 'full' — Rewind Default
      hiddenIds = {'wifi'};
    }
    await _save();
    notifyListeners();
  }

  Future<void> reset() async {
    topOrder = allTopModules.map((e) => e.id).toList();
    bottomOrder = allBottomModules.map((e) => e.id).toList();
    hiddenIds = {'wifi'};
    compactHud = true;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode({
        'topOrder': topOrder,
        'bottomOrder': bottomOrder,
        'hiddenIds': hiddenIds.toList(),
        'compactHud': compactHud,
      }),
    );
  }
}

class CustomizeHudScreen extends StatefulWidget {
  final RewindController controller;
  const CustomizeHudScreen({super.key, required this.controller});

  @override
  State<CustomizeHudScreen> createState() => _CustomizeHudScreenState();
}

class _CustomizeHudScreenState extends State<CustomizeHudScreen> {
  final HudLayoutStore _store = HudLayoutStore.instance;
  int _selectedBarTab = 0; // 0 = Top Bar, 1 = Bottom Bar
  bool _landscapeLocked = true;

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _store.ensureLoaded();
    if (_isMobile) {
      _applyLandscape(true);
    }
  }

  @override
  void dispose() {
    if (_isMobile) {
      try {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      } catch (_) {}
    }
    super.dispose();
  }

  void _applyLandscape(bool landscape) {
    _landscapeLocked = landscape;
    if (!_isMobile) return;
    try {
      if (landscape) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } else {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      }
    } catch (_) {}
  }

  HudModuleInfo _infoFor(String id, bool isTop) {
    final pool = isTop ? HudLayoutStore.allTopModules : HudLayoutStore.allBottomModules;
    return pool.firstWhere((e) => e.id == id, orElse: () => pool.first);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = c.paletteFor(MediaQuery.platformBrightnessOf(context));
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 620;

    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        if (isWide) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left Pane: Sticky Live Stage Preview + Presets + Density
                Expanded(
                  flex: 5,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _headerRow(c, p),
                        const SizedBox(height: 10),
                        _liveStageCard(p),
                        const SizedBox(height: 10),
                        _presetsAndScaleCard(c, p),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Right Pane: Tabbed Top (7) / Bottom (12) Module Controls
                Expanded(
                  flex: 6,
                  child: _modulePanel(p, scrollable: true),
                ),
              ],
            ),
          );
        }

        // Compact stacked layout (only if user manually unlocks portrait)
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _headerRow(c, p),
            const SizedBox(height: 10),
            _liveStageCard(p),
            const SizedBox(height: 10),
            _presetsAndScaleCard(c, p),
            const SizedBox(height: 10),
            _modulePanel(p, scrollable: false),
          ],
        );
      },
    );
  }

  Widget _headerRow(RewindController c, RewindThemePalette p) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: p.accentPrimary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.dashboard_customize_rounded, size: 16, color: p.onAccent),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Customize HUD',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              Text(
                '19 floating player controls • live preview',
                style: TextStyle(fontSize: 11, color: p.textSecondary),
              ),
            ],
          ),
        ),
        if (_isMobile)
          InkWell(
            onTap: () => setState(() => _applyLandscape(!_landscapeLocked)),
            borderRadius: BorderRadius.circular(7),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: _landscapeLocked ? p.accentPrimary.withOpacity(0.18) : p.chipBg,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: _landscapeLocked ? p.accentPrimary : p.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.screen_rotation_rounded,
                    size: 13,
                    color: _landscapeLocked ? p.accentReadable : p.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _landscapeLocked ? 'Landscape' : 'Auto',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _landscapeLocked ? p.accentReadable : p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Reset HUD Layout',
          visualDensity: VisualDensity.compact,
          onPressed: () {
            _store.reset();
            c.showToast('HUD Layout Reset to Default', important: true);
          },
          icon: Icon(Icons.restore_rounded, size: 18, color: p.accentReadable),
        ),
      ],
    );
  }

  Widget _liveStageCard(RewindThemePalette p) {
    return Container(
      padding: const EdgeInsets.all(10),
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
              Expanded(
                child: Text(
                  'LIVE PLAYER STAGE PREVIEW',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: p.textMuted,
                  ),
                ),
              ),
              Text(
                _store.compactHud ? 'Compact HUD' : 'Standard HUD',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: p.accentReadable,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: const LinearGradient(
                  colors: [Color(0xFF1F1B24), Color(0xFF0E0E13)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _previewBar(p, isTop: true),
                  RewindCassetteLogo(height: 28, accentColor: p.accentPrimary),
                  _previewBar(p, isTop: false),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _presetsAndScaleCard(RewindController c, RewindThemePalette p) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PRESETS & HUD SCALE',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: p.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _presetPill('Rewind Full', () {
                _store.applyPreset('full');
                c.showToast('Applied Rewind Full HUD');
              }, p),
              _presetPill('Minimal Cinema', () {
                _store.applyPreset('minimal');
                c.showToast('Applied Minimal Cinema HUD');
              }, p),
              _presetPill('Audio Focus', () {
                _store.applyPreset('audio');
                c.showToast('Applied Audio Focus HUD');
              }, p),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Compact sleek HUD bars',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.82,
                child: Switch(
                  value: _store.compactHud,
                  onChanged: (v) => _store.setCompactHud(v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _presetPill(String label, VoidCallback onTap, RewindThemePalette p) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: p.secondaryCardBg,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: p.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _previewBar(RewindThemePalette p, {required bool isTop}) {
    final ids = (isTop ? _store.topOrder : _store.bottomOrder)
        .where(_store.isVisible)
        .toList();
    final compact = _store.compactHud;
    final iconSize = compact ? 10.5 : 12.5;
    final padV = compact ? 4.0 : 6.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7, vertical: padV),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.62),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          for (final id in ids)
            if (id == 'title')
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    'Sample Series • Ep 01',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, color: Colors.white70),
                  ),
                ),
              )
            else if (id == 'seek')
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _miniCassetteSeekPreview(p),
                ),
              )
            else if (id == 'volume')
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.volume_up_rounded, size: iconSize, color: Colors.white70),
                    const SizedBox(width: 3),
                    Container(
                      width: 22,
                      height: 3,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: 0.7,
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.accentPrimary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (id == 'logo')
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: RewindCassetteLogo(
                  height: compact ? 11 : 13,
                  accentColor: p.accentPrimary,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 4 : 5,
                    vertical: compact ? 2.5 : 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: (id == 'back' || id == 'play')
                        ? p.accentPrimary
                        : Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Icon(
                    _infoFor(id, isTop).icon,
                    size: iconSize,
                    color: (id == 'back' || id == 'play') ? p.onAccent : Colors.white,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _miniCassetteSeekPreview(RewindThemePalette p) {
    return Row(
      children: List.generate(12, (i) {
        final filled = i < 5;
        return Expanded(
          child: Container(
            height: 4,
            margin: const EdgeInsets.symmetric(horizontal: 0.8),
            decoration: BoxDecoration(
              color: filled ? p.accentPrimary : Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }

  Widget _modulePanel(RewindThemePalette p, {required bool scrollable}) {
    final isTop = _selectedBarTab == 0;
    final ids = isTop ? _store.topOrder : _store.bottomOrder;
    final topVis = _store.topOrder.where(_store.isVisible).length;
    final botVis = _store.bottomOrder.where(_store.isVisible).length;

    final listBody = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < ids.length; i++) ...[
          _moduleRow(
            index: i,
            total: ids.length,
            info: _infoFor(ids[i], isTop),
            isTop: isTop,
            p: p,
          ),
          if (i < ids.length - 1) const SizedBox(height: 5),
        ],
      ],
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _barTabPill(
                  label: 'Top Bar ($topVis/${_store.topOrder.length})',
                  active: _selectedBarTab == 0,
                  onTap: () => setState(() => _selectedBarTab = 0),
                  p: p,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _barTabPill(
                  label: 'Bottom Bar ($botVis/${_store.bottomOrder.length})',
                  active: _selectedBarTab == 1,
                  onTap: () => setState(() => _selectedBarTab = 1),
                  p: p,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (scrollable)
            Expanded(child: SingleChildScrollView(child: listBody))
          else
            listBody,
        ],
      ),
    );
  }

  Widget _barTabPill({
    required String label,
    required bool active,
    required VoidCallback onTap,
    required RewindThemePalette p,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? p.accentPrimary : p.secondaryCardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? p.accentPrimary : p.border),
        ),
        child: Text(
          label,
          maxLines: 1,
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

  Widget _moduleRow({
    required int index,
    required int total,
    required HudModuleInfo info,
    required bool isTop,
    required RewindThemePalette p,
  }) {
    final visible = _store.isVisible(info.id);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: p.secondaryCardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: p.accentReadable,
              ),
            ),
          ),
          if (info.id == 'logo')
            Opacity(
              opacity: visible ? 1.0 : 0.4,
              child: RewindCassetteLogo(height: 12, accentColor: p.accentPrimary),
            )
          else
            Icon(info.icon, size: 15, color: visible ? p.accentPrimary : p.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              info.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: visible ? p.textPrimary : p.textMuted,
              ),
            ),
          ),
          InkWell(
            onTap: index > 0
                ? () => _store.moveModule(isTop: isTop, index: index, delta: -1)
                : null,
            borderRadius: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.chevron_left_rounded,
                size: 16,
                color: index > 0 ? p.textPrimary : p.textMuted.withOpacity(0.35),
              ),
            ),
          ),
          InkWell(
            onTap: index < total - 1
                ? () => _store.moveModule(isTop: isTop, index: index, delta: 1)
                : null,
            borderRadius: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: index < total - 1 ? p.textPrimary : p.textMuted.withOpacity(0.35),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: () => _store.toggleVisibility(info.id),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 30,
              height: 26,
              decoration: BoxDecoration(
                color: visible ? p.accentPrimary : p.chipBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(
                visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                size: 14,
                color: visible ? p.onAccent : p.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
