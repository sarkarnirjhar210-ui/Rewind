import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/media_models.dart';
import '../theme/rewind_theme.dart';

class RewindController extends ChangeNotifier {
  static const _settingsKey = 'rewind_settings_v1';
  static const _foldersKey = 'rewind_custom_folders_v1';
  static const _playlistsKey = 'rewind_playlists_v1';
  static const _pinnedKey = 'rewind_pinned_paths_v1';

  static const Set<String> audioExtensions = {
    'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus', 'wma', 'alac', 'aiff',
  };
  static const Set<String> videoExtensions = {
    'mp4', 'mov', 'm4v', 'mkv', 'avi', 'webm', 'flv', 'wmv', 'ts', 'm2ts', 'mpg', 'mpeg', '3gp',
  };

  static const List<String> eqBandLabels = ['60Hz', '230Hz', '910Hz', '3.6k', '8kHz', '14kHz'];
  static const List<int> eqBandFrequencies = [60, 230, 910, 3600, 8000, 14000];

  static const List<EqualizerPreset> preloadedEQPresets = [
    EqualizerPreset(name: 'Flat', preAmpDB: 0.0, bands: [0, 0, 0, 0, 0, 0]),
    EqualizerPreset(name: 'Bass Boost', preAmpDB: 2.5, bands: [7.5, 5.5, 1.5, 0, 0.5, 1.0]),
    EqualizerPreset(name: 'Voice Clarity', preAmpDB: 2.0, bands: [-2.0, -1.0, 4.5, 6.0, 3.5, 1.0]),
    EqualizerPreset(name: 'Cinema Surround', preAmpDB: 3.0, bands: [5.0, 3.0, -1.0, 2.5, 5.0, 6.5]),
    EqualizerPreset(name: 'Treble Sparkle', preAmpDB: 1.5, bands: [-1.0, 0, 1.5, 4.0, 6.5, 8.0]),
  ];

  late final Player player;
  late final VideoController videoController;

  RewindSettings settings = RewindSettings();
  List<MediaItem> libraryItems = [];
  List<CustomLibraryFolder> customFolders = [];
  List<RewindPlaylist> playlists = [];
  Set<String> pinnedPaths = {};

  // Active playback & queue state
  MediaItem? currentItem;
  List<MediaItem> activeQueue = [];
  bool isPlaying = false;
  bool isMuted = false;
  double volume = 100.0;
  double playbackSpeed = 1.0;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  String aspectMode = 'Default (Fit)';
  double videoBrightness = 0.0; // -100 to 100
  double videoContrast = 0.0;
  double videoSaturation = 0.0;
  double videoGamma = 0.0;
  Duration? abLoopA;
  Duration? abLoopB;
  Timer? _sleepTimer;
  int? sleepTimerSecondsLeft;

  // Navigation & UI state
  String selectedTab = 'Home';
  String searchQuery = '';
  String settingsSearchQuery = '';
  String? openedFolderId;
  String? openedPlaylistId;
  String? toastMessage;
  Timer? _toastTimer;

  // Wi-Fi Sharing HTTP server
  HttpServer? _wifiServer;
  String wifiAddress = 'Off';

  Color get accentColor => HSVColor.fromAHSV(
        1.0,
        settings.accentHue,
        settings.accentSaturation,
        settings.accentValue,
      ).toColor();

  RewindThemePalette paletteFor(Brightness platformBrightness) {
    final isLight = settings.appearanceMode == 'Light' ||
        (settings.appearanceMode == 'Automatic' && platformBrightness == Brightness.light);
    return RewindThemePalette.from(isLight: isLight, accent: accentColor);
  }

  Future<void> initialize() async {
    player = Player(
      configuration: const PlayerConfiguration(
        title: 'Rewind',
        osc: false,
      ),
    );
    videoController = VideoController(player);

    await _loadPersistedData();
    playbackSpeed = settings.defaultPlaybackSpeed;

    // Configure libmpv pitch-corrected speed-up (scaletempo2) & hardware decoding
    await _applyMpvAudioAndVideoProperties();

    player.stream.playing.listen((playing) {
      isPlaying = playing;
      WakelockPlus.toggle(enable: playing);
      notifyListeners();
    });
    player.stream.position.listen((pos) {
      position = pos;
      if (abLoopA != null && abLoopB != null && pos >= abLoopB!) {
        player.seek(abLoopA!);
      }
      if (currentItem != null && duration.inSeconds > 0) {
        currentItem!.watchedProgress =
            (pos.inSeconds / duration.inSeconds).clamp(0.0, 1.0);
      }
      notifyListeners();
    });
    player.stream.duration.listen((dur) {
      duration = dur;
      if (currentItem != null && dur.inSeconds > 0) {
        currentItem!.durationSeconds = dur.inSeconds.toDouble();
      }
      notifyListeners();
    });
    player.stream.completed.listen((done) {
      if (done && settings.autoPlayNextItem) {
        nextTrack();
      }
    });

    await scanDocumentsFolder(silent: true);
    if (settings.wifiSharingEnabled) {
      await toggleWiFiSharing(true);
    }
  }

  Future<Directory> getRewindDocumentsDir() async {
    final dir = await getApplicationDocumentsDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Zero-copy recursive scan of Rewind's Documents folder (VLC-style).
  Future<void> scanDocumentsFolder({bool silent = true}) async {
    final docsDir = await getRewindDocumentsDir();
    final allowed = {...videoExtensions, ...audioExtensions};
    final foundPaths = <String>{};
    final existingByPath = {for (final item in libraryItems) item.filePath: item};
    int addedCount = 0;

    await for (final entity in docsDir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      final ext = p.extension(name).replaceFirst('.', '').toLowerCase();
      if (!allowed.contains(ext)) continue;

      final canonical = p.normalize(entity.path);
      foundPaths.add(canonical);
      if (existingByPath.containsKey(canonical)) continue;

      final stat = await entity.stat();
      final isAudio = audioExtensions.contains(ext);
      final relParent = p.relative(p.dirname(canonical), from: docsDir.path);
      final folderLabel = (relParent == '.' || relParent.isEmpty) ? 'Rewind Folder' : relParent;

      libraryItems.add(
        MediaItem(
          id: canonical,
          title: name,
          filePath: canonical,
          folderLabel: folderLabel,
          kind: isAudio ? MediaKind.music : MediaKind.video,
          fileSizeBytes: stat.size,
          resolution: isAudio ? 'Audio' : ext.toUpperCase(),
          isPinned: pinnedPaths.contains(canonical),
        ),
      );
      addedCount++;
    }

    // Remove deleted ghost entries that were inside docsDir
    libraryItems.removeWhere(
      (item) => item.filePath.startsWith(docsDir.path) && !foundPaths.contains(item.filePath),
    );
    libraryItems.sort((a, b) => MediaItem.naturalCompare(a.title, b.title));

    if (!silent) {
      showToast(
        addedCount > 0
            ? 'Added $addedCount new item(s) from Rewind folder'
            : 'Rewind folder up to date (${libraryItems.length} items)',
        important: true,
      );
    } else if (addedCount > 0) {
      showToast('Auto-imported $addedCount file(s) from Rewind folder', important: true);
    }
    notifyListeners();
  }

  /// Pick media files from OS file picker without double-storing if already in Rewind folder.
  Future<void> importMediaFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: [...videoExtensions, ...audioExtensions],
    );
    if (result == null || result.files.isEmpty) return;

    final docsDir = await getRewindDocumentsDir();
    int added = 0;

    for (final picked in result.files) {
      final srcPath = picked.path;
      if (srcPath == null) continue;
      final srcFile = File(srcPath);
      if (!await srcFile.exists()) continue;

      String finalPath = p.normalize(srcPath);
      // On desktop, reference in-place to save 100% storage! On mobile, store once in Documents.
      if (Platform.isIOS || Platform.isAndroid) {
        if (!finalPath.startsWith(docsDir.path)) {
          final dest = File(p.join(docsDir.path, p.basename(srcPath)));
          final srcLen = await srcFile.length();
          if (await dest.exists() && await dest.length() == srcLen) {
            finalPath = p.normalize(dest.path);
          } else {
            await srcFile.copy(dest.path);
            finalPath = p.normalize(dest.path);
          }
        }
      }

      if (!libraryItems.any((e) => e.filePath == finalPath)) {
        final ext = p.extension(finalPath).replaceFirst('.', '').toLowerCase();
        final isAudio = audioExtensions.contains(ext);
        final stat = await File(finalPath).stat();
        libraryItems.insert(
          0,
          MediaItem(
            id: finalPath,
            title: p.basename(finalPath),
            filePath: finalPath,
            folderLabel: 'Rewind Folder',
            kind: isAudio ? MediaKind.music : MediaKind.video,
            fileSizeBytes: stat.size,
            resolution: isAudio ? 'Audio' : ext.toUpperCase(),
            isPinned: pinnedPaths.contains(finalPath),
          ),
        );
        added++;
      }
    }

    if (added > 0) {
      showToast('Imported $added file(s)', important: true);
      notifyListeners();
    }
  }

  Future<void> playItem(MediaItem item, {List<MediaItem>? queue}) async {
    currentItem = item;
    activeQueue = queue ?? List<MediaItem>.from(filteredItems);
    abLoopA = null;
    abLoopB = null;
    await player.open(Media(item.filePath), play: true);
    await player.setRate(playbackSpeed);
    await player.setVolume(isMuted ? 0.0 : volume);
    await _applyMpvAudioAndVideoProperties();
    showToast('Playing ${item.displayTitle(optimised: settings.optimiseItemNamesForDisplay)}');
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    await player.playOrPause();
  }

  Future<void> seekTo(Duration target) async {
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    await player.seek(clamped);
  }

  Future<void> skipBy(double seconds) async {
    await seekTo(position + Duration(milliseconds: (seconds * 1000).round()));
  }

  Future<void> nextTrack() async {
    if (activeQueue.isEmpty || currentItem == null) return;
    final idx = activeQueue.indexWhere((e) => e.id == currentItem!.id);
    if (idx >= 0 && idx + 1 < activeQueue.length) {
      await playItem(activeQueue[idx + 1], queue: activeQueue);
    }
  }

  Future<void> previousTrack() async {
    if (activeQueue.isEmpty || currentItem == null) return;
    final idx = activeQueue.indexWhere((e) => e.id == currentItem!.id);
    if (idx > 0) {
      await playItem(activeQueue[idx - 1], queue: activeQueue);
    } else {
      await seekTo(Duration.zero);
    }
  }

  Future<void> closeMiniPlayer() async {
    await player.stop();
    currentItem = null;
    isPlaying = false;
    WakelockPlus.disable();
    notifyListeners();
  }

  Future<void> setPlaybackSpeed(double speed) async {
    playbackSpeed = speed.clamp(0.25, 3.0);
    await player.setRate(playbackSpeed);
    await _applyMpvAudioAndVideoProperties();
    showToast('Speed ${playbackSpeed.toStringAsFixed(2)}x');
    notifyListeners();
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0.0, 100.0);
    isMuted = volume <= 0.1;
    await player.setVolume(volume);
    notifyListeners();
  }

  Future<void> setEQEnabled(bool enabled) async {
    settings.isEQEnabled = enabled;
    if (!enabled) {
      settings.selectedEQPresetName = '';
    }
    await _applyMpvAudioAndVideoProperties();
    await saveSettings();
    notifyListeners();
  }

  Future<void> applyEQPreset(EqualizerPreset preset) async {
    settings.isEQEnabled = true;
    settings.selectedEQPresetName = preset.name;
    settings.defaultPreAmpDB = preset.preAmpDB;
    settings.eqBandValues = List<double>.from(preset.bands);
    await _applyMpvAudioAndVideoProperties();
    await saveSettings();
    showToast('EQ Preset: ${preset.name}');
    notifyListeners();
  }

  Future<void> setEQBand(int index, double gainDB) async {
    settings.isEQEnabled = true;
    settings.selectedEQPresetName = 'Custom';
    settings.eqBandValues[index] = gainDB.clamp(-12.0, 12.0);
    await _applyMpvAudioAndVideoProperties();
    await saveSettings();
    notifyListeners();
  }

  Future<void> setPreAmp(double db) async {
    settings.defaultPreAmpDB = db.clamp(-12.0, 12.0);
    await _applyMpvAudioAndVideoProperties();
    await saveSettings();
    notifyListeners();
  }

  Future<void> _applyMpvAudioAndVideoProperties() async {
    final platform = player.platform;
    if (platform is! NativePlayer) return;

    // Clean VLC-grade pitch-preserving time stretching (scaletempo2)
    await platform.setProperty(
      'audio-pitch-correction',
      settings.timeStretchAudio ? 'yes' : 'no',
    );
    await platform.setProperty('hwdec', 'auto-safe');

    // Video filters via native libmpv shader properties
    await platform.setProperty('brightness', videoBrightness.round().toString());
    await platform.setProperty('contrast', videoContrast.round().toString());
    await platform.setProperty('saturation', videoSaturation.round().toString());
    await platform.setProperty('gamma', videoGamma.round().toString());

    // Real-time 6-band FFmpeg lavfi parametric EQ (completely bypassed when EQ is OFF)
    final hasNonZero = settings.defaultPreAmpDB.abs() > 0.05 ||
        settings.eqBandValues.any((b) => b.abs() > 0.05);
    if (!settings.isEQEnabled || !hasNonZero) {
      await platform.setProperty('af', '');
    } else {
      final filters = <String>[];
      if (settings.defaultPreAmpDB.abs() > 0.05) {
        filters.add('volume=${settings.defaultPreAmpDB.toStringAsFixed(1)}dB');
      }
      for (var i = 0; i < 6; i++) {
        final g = settings.eqBandValues[i];
        if (g.abs() > 0.05) {
          filters.add(
            'equalizer=f=${eqBandFrequencies[i]}:t=q:w=1.35:g=${g.toStringAsFixed(1)}',
          );
        }
      }
      filters.add('alimiter=limit=0.95');
      await platform.setProperty('af', 'lavfi=[${filters.join(",")}]');
    }
  }

  Future<void> updateVideoFilters({
    double? brightness,
    double? contrast,
    double? saturation,
    double? gamma,
  }) async {
    if (brightness != null) videoBrightness = brightness;
    if (contrast != null) videoContrast = contrast;
    if (saturation != null) videoSaturation = saturation;
    if (gamma != null) videoGamma = gamma;
    await _applyMpvAudioAndVideoProperties();
    notifyListeners();
  }

  void setSleepTimerMinutes(int? minutes) {
    _sleepTimer?.cancel();
    if (minutes == null) {
      sleepTimerSecondsLeft = null;
      showToast('Sleep Timer Off');
      notifyListeners();
      return;
    }
    sleepTimerSecondsLeft = minutes * 60;
    showToast('Sleep Timer: $minutes min', important: true);
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (sleepTimerSecondsLeft == null || sleepTimerSecondsLeft! <= 1) {
        timer.cancel();
        sleepTimerSecondsLeft = null;
        player.pause();
        showToast('Sleep Timer Ended — Paused', important: true);
      } else {
        sleepTimerSecondsLeft = sleepTimerSecondsLeft! - 1;
      }
      notifyListeners();
    });
    notifyListeners();
  }

  // Library filtering & VLC-style auto-grouping
  List<MediaItem> get filteredItems {
    var list = libraryItems.where((item) {
      if (selectedTab == 'Videos' && item.kind != MediaKind.video) return false;
      if (selectedTab == 'Music' && item.kind != MediaKind.music) return false;
      if (searchQuery.isNotEmpty) {
        final q = searchQuery.toLowerCase();
        return item.title.toLowerCase().contains(q) ||
            item.folderLabel.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    switch (settings.sortOption) {
      case 'Title (A-Z)':
        list.sort((a, b) => MediaItem.naturalCompare(a.title, b.title));
        break;
      case 'Recently Added':
        list = list.reversed.toList();
        break;
      default:
        list.sort((a, b) => a.watchedProgress.compareTo(b.watchedProgress));
    }
    return list;
  }

  List<LibraryDisplayEntry> get groupedLibraryEntries {
    final items = filteredItems;
    final assignedPaths = <String>{};
    final entries = <LibraryDisplayEntry>[];

    // 1. Custom user folders first
    for (final folder in customFolders) {
      final matched = items
          .where((i) => folder.itemPaths.contains(i.filePath))
          .toList()
        ..sort((a, b) => MediaItem.naturalCompare(a.title, b.title));
      if (matched.isNotEmpty || searchQuery.isEmpty) {
        for (final m in matched) {
          assignedPaths.add(m.filePath);
        }
        entries.add(
          LibraryDisplayEntry(
            id: 'custom:${folder.id}',
            isFolder: true,
            isCustomFolder: true,
            name: folder.name,
            items: matched,
          ),
        );
      }
    }

    final remaining = items.where((i) => !assignedPaths.contains(i.filePath)).toList();

    if (settings.disableAutoMediaGrouping) {
      for (final item in remaining) {
        entries.add(
          LibraryDisplayEntry(
            id: 'single:${item.id}',
            isFolder: false,
            isCustomFolder: false,
            name: item.title,
            items: [item],
          ),
        );
      }
      return entries;
    }

    // 2. VLC-style automatic series grouping (2+ episodes sharing series name)
    final buckets = <String, List<MediaItem>>{};
    final singles = <MediaItem>[];
    for (final item in remaining) {
      final inferred = item.inferredSeriesFolderName;
      if (inferred != null) {
        buckets.putIfAbsent(inferred, () => []).add(item);
      } else {
        singles.add(item);
      }
    }

    final sortedKeys = buckets.keys.toList()..sort(MediaItem.naturalCompare);
    for (final key in sortedKeys) {
      final group = buckets[key]!
        ..sort((a, b) => MediaItem.naturalCompare(a.title, b.title));
      if (group.length >= 2) {
        entries.add(
          LibraryDisplayEntry(
            id: 'auto:$key',
            isFolder: true,
            isCustomFolder: false,
            name: key,
            items: group,
          ),
        );
      } else {
        singles.addAll(group);
      }
    }

    for (final item in singles) {
      entries.add(
        LibraryDisplayEntry(
          id: 'single:${item.id}',
          isFolder: false,
          isCustomFolder: false,
          name: item.title,
          items: [item],
        ),
      );
    }
    return entries;
  }

  Future<void> createCustomFolder(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    customFolders.insert(
      0,
      CustomLibraryFolder(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: trimmed,
        itemPaths: [],
      ),
    );
    await _saveCollections();
    showToast('Created folder "$trimmed"', important: true);
    notifyListeners();
  }

  Future<void> moveItemToFolder(MediaItem item, String folderId) async {
    for (final f in customFolders) {
      f.itemPaths.remove(item.filePath);
      if (f.id == folderId) {
        f.itemPaths.add(item.filePath);
      }
    }
    await _saveCollections();
    showToast('Moved to folder');
    notifyListeners();
  }

  Future<void> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    playlists.insert(
      0,
      RewindPlaylist(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: trimmed,
        itemPaths: [],
      ),
    );
    await _saveCollections();
    showToast('Created playlist "$trimmed"', important: true);
    notifyListeners();
  }

  Future<void> addItemToPlaylist(MediaItem item, String playlistId) async {
    final matches = playlists.where((e) => e.id == playlistId);
    if (matches.isEmpty) return;
    final pl = matches.first;
    if (!pl.itemPaths.contains(item.filePath)) {
      pl.itemPaths.add(item.filePath);
      await _saveCollections();
      showToast('Added to ${pl.name}');
      notifyListeners();
    }
  }

  Future<void> togglePin(MediaItem item) async {
    item.isPinned = !item.isPinned;
    if (item.isPinned) {
      pinnedPaths.add(item.filePath);
    } else {
      pinnedPaths.remove(item.filePath);
    }
    await _saveCollections();
    notifyListeners();
  }

  Future<void> removeItem(MediaItem item) async {
    if (currentItem?.id == item.id) {
      await closeMiniPlayer();
    }
    libraryItems.removeWhere((e) => e.id == item.id);
    final docsDir = await getRewindDocumentsDir();
    if (item.filePath.startsWith(docsDir.path)) {
      final f = File(item.filePath);
      if (await f.exists()) {
        await f.delete();
      }
    }
    showToast('Removed from Library', important: true);
    notifyListeners();
  }

  /// Cross-platform Wi-Fi Sharing HTTP server (upload media straight into Rewind's folder).
  Future<void> toggleWiFiSharing(bool enable) async {
    settings.wifiSharingEnabled = enable;
    await saveSettings();
    if (!enable) {
      await _wifiServer?.close(force: true);
      _wifiServer = null;
      wifiAddress = 'Off';
      notifyListeners();
      return;
    }

    try {
      final docsDir = await getRewindDocumentsDir();
      final handler = (shelf.Request req) async {
        if (req.method == 'POST' && req.url.path == 'upload') {
          final rawName = req.headers['x-file-name'] ?? 'upload_${DateTime.now().millisecondsSinceEpoch}.mp4';
          final safeName = p.basename(Uri.decodeComponent(rawName));
          final dest = File(p.join(docsDir.path, safeName));
          final sink = dest.openWrite();
          await for (final chunk in req.read()) {
            sink.add(chunk);
          }
          await sink.close();
          await scanDocumentsFolder(silent: false);
          return shelf.Response.ok('{"ok":true}', headers: {'content-type': 'application/json'});
        }

        final html = '''
<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Rewind Wi-Fi Share</title>
<style>body{font-family:-apple-system,sans-serif;background:#0e0e12;color:#f4f4f6;padding:32px;max-width:640px;margin:auto}
.card{background:#1a1a22;padding:24px;border-radius:14px;border:1px solid #2b2b36}
button{background:#a69b98;color:#141418;border:none;padding:12px 20px;border-radius:10px;font-weight:700;cursor:pointer}</style>
</head><body><div class="card"><h2>Rewind Wi-Fi Transfer</h2>
<p>Drop video or audio files directly into Rewind without double-storing.</p>
<input id="f" type="file" multiple /><br><br>
<button onclick="send()">Upload to Rewind</button><p id="s"></p></div>
<script>async function send(){const files=document.getElementById('f').files;
const st=document.getElementById('s');for(const f of files){st.textContent='Uploading '+f.name+'...';
await fetch('/upload',{method:'POST',headers:{'x-file-name':encodeURIComponent(f.name)},body:f});}
st.textContent='Done! Imported '+files.length+' file(s).';}</script></body></html>''';
        return shelf.Response.ok(html, headers: {'content-type': 'text/html; charset=utf-8'});
      };

      _wifiServer = await shelf_io.serve(handler, InternetAddress.anyIPv4, 8080);
      final ip = await _detectLocalIP();
      wifiAddress = 'http://$ip:${_wifiServer!.port}';
      showToast('Wi-Fi Sharing: $wifiAddress', important: true);
    } catch (e) {
      wifiAddress = 'Unavailable';
      showToast('Wi-Fi Server error: $e', important: true);
    }
    notifyListeners();
  }

  Future<String> _detectLocalIP() async {
    try {
      final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback) return addr.address;
        }
      }
    } catch (_) {}
    return '127.0.0.1';
  }

  void showToast(String msg, {bool important = false}) {
    if (settings.toastDisplayMode == 'Off') return;
    if (settings.toastDisplayMode == 'Minimal' && !important) return;
    toastMessage = msg;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 2), () {
      toastMessage = null;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> resetAllSettings() async {
    settings = RewindSettings();
    playbackSpeed = 1.0;
    await _applyMpvAudioAndVideoProperties();
    await saveSettings();
    showToast('All Rewind Settings Reset to Default', important: true);
    notifyListeners();
  }

  Future<void> saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.toJsonString());
  }

  Future<void> _saveCollections() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _foldersKey,
      jsonEncode(customFolders.map((e) => e.toJson()).toList()),
    );
    await prefs.setString(
      _playlistsKey,
      jsonEncode(playlists.map((e) => e.toJson()).toList()),
    );
    await prefs.setStringList(_pinnedKey, pinnedPaths.toList());
  }

  Future<void> _loadPersistedData() async {
    final prefs = await SharedPreferences.getInstance();
    final rawSettings = prefs.getString(_settingsKey);
    if (rawSettings != null) {
      try {
        settings = RewindSettings.fromJsonString(rawSettings);
      } catch (_) {}
    }
    final rawFolders = prefs.getString(_foldersKey);
    if (rawFolders != null) {
      try {
        customFolders = (jsonDecode(rawFolders) as List)
            .map((e) => CustomLibraryFolder.fromJson(e))
            .toList();
      } catch (_) {}
    }
    final rawPlaylists = prefs.getString(_playlistsKey);
    if (rawPlaylists != null) {
      try {
        playlists = (jsonDecode(rawPlaylists) as List)
            .map((e) => RewindPlaylist.fromJson(e))
            .toList();
      } catch (_) {}
    }
    pinnedPaths = (prefs.getStringList(_pinnedKey) ?? []).toSet();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _toastTimer?.cancel();
    _wifiServer?.close(force: true);
    player.dispose();
    super.dispose();
  }
}
