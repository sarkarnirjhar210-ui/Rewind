import 'dart:convert';
import 'package:flutter/material.dart';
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
class HudLayoutStore extends ChangeNotifier {
  static final HudLayoutStore instance = HudLayoutStore._();
  HudLayoutStore._();

  static const _storageKey = 'rewind_hud_layout_v1';

  static const List<HudModuleInfo> allTopModules = [
    HudModuleInfo('back', 'Library Back', Icons.chevron_left_rounded),
    HudModuleInfo('logo', 'Rewind Logo', Icons.album_rounded),
    HudModuleInfo('title', 'Folder & Title', Icons.subtitles_outlined),
    HudModuleInfo('lock', 'Screen Lock', Icons.lock_outline_rounded),
    HudModuleInfo('sleep', 'Sleep Timer', Icons.bedtime_rounded),
    HudModuleInfo('inspector', 'Inspector Drawer', Icons.tune_rounded),
  ];

  static const List<HudModuleInfo> allBottomModules = [
    HudModuleInfo('prev', 'Previous Track', Icons.skip_previous_rounded),
    HudModuleInfo('play', 'Play / Pause', Icons.play_arrow_rounded),
    HudModuleInfo('next', 'Next Track', Icons.skip_next_rounded),
    HudModuleInfo('skip_back', 'Skip Backward', Icons.replay_10_rounded),
    HudModuleInfo('skip_fwd', 'Skip Forward', Icons.forward_10_rounded),
    HudModuleInfo('seek', 'Seek Timeline', Icons.linear_scale_rounded),
    HudModuleInfo('eq', 'Quick Equalizer', Icons.equalizer_rounded),
  ];

  List<String> topOrder = allTopModules.map((e) => e.id).toList();
  List<String> bottomOrder = allBottomModules.map((e) => e.id).toList();
  Set<String> hiddenIds = {};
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
      if (t.length == allTopModules.length) topOrder = t;
      if (b.length == allBottomModules.length) bottomOrder = b;
      hiddenIds = h;
      notifyListeners();
    } catch (_) {}
  }

  bool isVisible(String id) => !hiddenIds.contains(id);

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

  Future<void> reset() async {
    topOrder = allTopModules.map((e) => e.id).toList();
    bottomOrder = allBottomModules.map((e) => e.id).toList();
    hiddenIds.clear();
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

  @override
  void initState() {
    super.initState();
    _store.ensureLoaded();
  }

  HudModuleInfo _infoFor(String id, bool isTop) {
    final pool = isTop ? HudLayoutStore.allTopModules : HudLayoutStore.allBottomModules;
    return pool.firstWhere((e) => e.id == id, orElse: () => pool.first);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = c.paletteFor(MediaQuery.platformBrightnessOf(context));

    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final topVisibleCount = _store.topOrder.where(_store.isVisible).length;
        final bottomVisibleCount = _store.bottomOrder.where(_store.isVisible).length;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Header Card
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: p.accentPrimary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.dashboard_customize_rounded, size: 18, color: p.onAccent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Customize HUD',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                      Text(
                        'Reorder or hide Top and Bottom player floating bar controls',
                        style: TextStyle(fontSize: 12, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Reset HUD Layout',
                  onPressed: () {
                    _store.reset();
                    c.showToast('HUD Layout Reset to Default', important: true);
                  },
                  icon: Icon(Icons.restore_rounded, color: p.accentReadable),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Live Player Stage Preview
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.cardBg,
                borderRadius: BorderRadius.circular(14),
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
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: p.textMuted,
                          ),
                        ),
                      ),
                      Text(
                        'Updates live',
                        style: TextStyle(fontSize: 11, color: p.accentReadable),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AspectRatio(
                    aspectRatio: 16 / 8.5,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF28193A), Color(0xFF13131C)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _previewBar(p, isTop: true),
                          RewindCassetteLogo(height: 36, accentColor: p.accentPrimary),
                          _previewBar(p, isTop: false),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Top Floating Bar Modules
            _moduleSection(
              title: 'TOP FLOATING BAR MODULES',
              visibleText: '$topVisibleCount of ${_store.topOrder.length} visible',
              ids: _store.topOrder,
              isTop: true,
              p: p,
            ),
            const SizedBox(height: 16),

            // Bottom Floating Bar Modules
            _moduleSection(
              title: 'BOTTOM FLOATING BAR MODULES',
              visibleText: '$bottomVisibleCount of ${_store.bottomOrder.length} visible',
              ids: _store.bottomOrder,
              isTop: false,
              p: p,
            ),
          ],
        );
      },
    );
  }

  Widget _previewBar(RewindThemePalette p, {required bool isTop}) {
    final ids = (isTop ? _store.topOrder : _store.bottomOrder)
        .where(_store.isVisible)
        .toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          for (final id in ids)
            if (id == 'title' || id == 'seek')
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: id == 'title'
                      ? const Text(
                          'Sample Series • Episode 01',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: Colors.white70),
                        )
                      : Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: 0.42,
                            child: Container(
                              decoration: BoxDecoration(
                                color: p.accentPrimary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: (id == 'back' || id == 'play')
                        ? p.accentPrimary
                        : Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    _infoFor(id, isTop).icon,
                    size: 13,
                    color: (id == 'back' || id == 'play') ? p.onAccent : Colors.white,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _moduleSection({
    required String title,
    required String visibleText,
    required List<String> ids,
    required bool isTop,
    required RewindThemePalette p,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: p.accentReadable,
                  ),
                ),
              ),
              Text(visibleText, style: TextStyle(fontSize: 11, color: p.textSecondary)),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < ids.length; i++) ...[
            _moduleRow(
              index: i,
              total: ids.length,
              info: _infoFor(ids[i], isTop),
              isTop: isTop,
              p: p,
            ),
            if (i < ids.length - 1) const SizedBox(height: 8),
          ],
        ],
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: p.secondaryCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: Text(
              '${index + 1}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.accentReadable),
            ),
          ),
          Icon(info.icon, size: 16, color: visible ? p.accentPrimary : p.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              info.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: visible ? p.textPrimary : p.textMuted,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: index > 0
                ? () => _store.moveModule(isTop: isTop, index: index, delta: -1)
                : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: index < total - 1
                ? () => _store.moveModule(isTop: isTop, index: index, delta: 1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: () => _store.toggleVisibility(info.id),
            borderRadius: BorderRadius.circular(7),
            child: Container(
              width: 34,
              height: 30,
              decoration: BoxDecoration(
                color: visible ? p.accentPrimary : p.chipBg,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(
                visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                size: 16,
                color: visible ? p.onAccent : p.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
