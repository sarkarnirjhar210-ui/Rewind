import 'dart:convert';
import 'package:path/path.dart' as p;
import '../theme/rewind_theme.dart';

enum MediaKind { video, music }

class MediaItem {
  final String id;
  final String title;
  final String filePath;
  final String folderLabel;
  final MediaKind kind;
  final int fileSizeBytes;
  double durationSeconds;
  double watchedProgress;
  double lastPlayedPositionSeconds;
  int? lastPlayedTimestampMs;
  String resolution;
  int audioTrackCount;
  int subtitleTrackCount;
  String? thumbnailPath;
  bool isPinned;

  MediaItem({
    required this.id,
    required this.title,
    required this.filePath,
    required this.folderLabel,
    required this.kind,
    required this.fileSizeBytes,
    this.durationSeconds = 0,
    this.watchedProgress = 0,
    this.lastPlayedPositionSeconds = 0,
    this.lastPlayedTimestampMs,
    this.resolution = 'Media',
    this.audioTrackCount = 1,
    this.subtitleTrackCount = 0,
    this.thumbnailPath,
    this.isPinned = false,
  });

  bool get isWatched => watchedProgress >= 0.92;

  String get fileSizeText {
    final mb = fileSizeBytes / (1024.0 * 1024.0);
    if (mb >= 1024.0) {
      return '${(mb / 1024.0).toStringAsFixed(2)} GB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  String get technicalMetadataLine {
    if (kind == MediaKind.music) {
      return 'AUDIO • $audioTrackCount Track${audioTrackCount == 1 ? '' : 's'}';
    }
    final subLabel = subtitleTrackCount == 0
        ? 'No Sub'
        : '$subtitleTrackCount Sub${subtitleTrackCount == 1 ? '' : 's'}';
    return '$resolution • $audioTrackCount Audio • $subLabel';
  }

  String displayTitle({required bool optimised}) {
    if (!optimised) return title;
    var clean = p.basenameWithoutExtension(title);
    clean = clean.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    clean = clean.replaceAll(RegExp(r'\([^)]*\)'), ' ');
    clean = clean.replaceAll(RegExp(r'[_\.]+'), ' ');
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.isEmpty ? title : clean;
  }

  /// VLC-style smart anime/series folder inference matching Rewind iPadOS.
  String? get inferredSeriesFolderName {
    var s = p.basenameWithoutExtension(title);
    s = s.replaceAll(RegExp(r'^\[[^\]]+\][\s_\-]*'), '');
    s = s.replaceAll(
      RegExp(
        r'^(animepahe|subsplease|erai[\-_\s]?raws|horriblesubs|judas|ember)[\s_\-]+',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'[_\.]+'), ' ');
    final markers = [
      RegExp(r'\s*-\s*\d{1,4}\b.*'),
      RegExp(r'\bS\d{1,2}\s*E\d{1,3}\b.*', caseSensitive: false),
      RegExp(r'\b(?:Ep|Episode|Part|Lecture|Ch)\s*\d{1,4}\b.*', caseSensitive: false),
      RegExp(
        r'\b(?:2160p|1080p|720p|480p|4K|HDR|BD|WebRip|x264|x265|HEVC|VP9|AV1)\b.*',
        caseSensitive: false,
      ),
      RegExp(r'\[[^\]]*\].*'),
    ];
    for (final m in markers) {
      s = s.replaceFirst(m, '');
    }
    s = s.replaceAll(RegExp(r'[\s\-]+$'), '').trim();
    if (s.length < 3) return null;
    return s;
  }

  Map<String, dynamic> toCacheJson() => {
        'durationSeconds': durationSeconds,
        'watchedProgress': watchedProgress,
        'lastPlayedPositionSeconds': lastPlayedPositionSeconds,
        'lastPlayedTimestampMs': lastPlayedTimestampMs,
        'resolution': resolution,
        'audioTrackCount': audioTrackCount,
        'subtitleTrackCount': subtitleTrackCount,
        'thumbnailPath': thumbnailPath,
      };

  void applyCacheJson(Map<String, dynamic> m) {
    durationSeconds = (m['durationSeconds'] as num?)?.toDouble() ?? durationSeconds;
    watchedProgress = (m['watchedProgress'] as num?)?.toDouble() ?? watchedProgress;
    lastPlayedPositionSeconds =
        (m['lastPlayedPositionSeconds'] as num?)?.toDouble() ?? lastPlayedPositionSeconds;
    lastPlayedTimestampMs = (m['lastPlayedTimestampMs'] as num?)?.toInt() ?? lastPlayedTimestampMs;
    if (m['resolution'] is String && (m['resolution'] as String).isNotEmpty) {
      resolution = m['resolution'] as String;
    }
    audioTrackCount = (m['audioTrackCount'] as num?)?.toInt() ?? audioTrackCount;
    subtitleTrackCount = (m['subtitleTrackCount'] as num?)?.toInt() ?? subtitleTrackCount;
    if (m['thumbnailPath'] is String && (m['thumbnailPath'] as String).isNotEmpty) {
      thumbnailPath = m['thumbnailPath'] as String;
    }
  }

  static int naturalCompare(String a, String b) {
    final reg = RegExp(r'(\d+|\D+)');
    final partsA = reg.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
    final partsB = reg.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
    final len = partsA.length < partsB.length ? partsA.length : partsB.length;
    for (var i = 0; i < len; i++) {
      final na = int.tryParse(partsA[i]);
      final nb = int.tryParse(partsB[i]);
      if (na != null && nb != null) {
        if (na != nb) return na.compareTo(nb);
      } else {
        final c = partsA[i].compareTo(partsB[i]);
        if (c != 0) return c;
      }
    }
    return partsA.length.compareTo(partsB.length);
  }
}

class CustomLibraryFolder {
  final String id;
  String name;
  List<String> itemPaths;

  CustomLibraryFolder({
    required this.id,
    required this.name,
    required this.itemPaths,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'itemPaths': itemPaths,
      };

  factory CustomLibraryFolder.fromJson(Map<String, dynamic> j) => CustomLibraryFolder(
        id: j['id'] as String,
        name: j['name'] as String,
        itemPaths: List<String>.from(j['itemPaths'] ?? const []),
      );
}

class RewindPlaylist {
  final String id;
  String name;
  List<String> itemPaths;

  RewindPlaylist({
    required this.id,
    required this.name,
    required this.itemPaths,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'itemPaths': itemPaths,
      };

  factory RewindPlaylist.fromJson(Map<String, dynamic> j) => RewindPlaylist(
        id: j['id'] as String,
        name: j['name'] as String,
        itemPaths: List<String>.from(j['itemPaths'] ?? const []),
      );
}

class EqualizerPreset {
  final String name;
  final double preAmpDB;
  final List<double> bands; // 60Hz, 230Hz, 910Hz, 3.6kHz, 8kHz, 14kHz

  const EqualizerPreset({
    required this.name,
    required this.preAmpDB,
    required this.bands,
  });
}

class LibraryDisplayEntry {
  final String id;
  final bool isFolder;
  final bool isCustomFolder;
  final String name;
  final List<MediaItem> items;

  const LibraryDisplayEntry({
    required this.id,
    required this.isFolder,
    required this.isCustomFolder,
    required this.name,
    required this.items,
  });

  double get totalDurationSeconds =>
      items.fold<double>(0.0, (sum, item) => sum + item.durationSeconds);

  String? get coverThumbnailPath {
    for (final item in items) {
      if (item.thumbnailPath != null && item.thumbnailPath!.isNotEmpty) {
        return item.thumbnailPath;
      }
    }
    return null;
  }

  MediaItem? get nextUnwatchedItem {
    if (items.isEmpty) return null;
    for (final item in items) {
      if (!item.isWatched) return item;
    }
    return items.first;
  }
}

class RewindSettings {
  String appearanceMode; // Automatic, Dark, Light
  double accentHue;
  double accentSaturation;
  double accentValue;
  String viewMode; // thumbnails, list
  String sortOption; // Unwatched First, Title (A-Z), Recently Added
  double defaultPlaybackSpeed;
  String resumePlaybackMode; // Always, Ask, Never
  bool autoPlayNextItem;
  bool optimiseItemNamesForDisplay;
  bool disableAutoMediaGrouping;
  bool enableLiquidGlass;
  String toastDisplayMode; // Off, Minimal, Full
  String toastPosition;
  bool timeStretchAudio;
  bool isEQEnabled; // OFF by default
  String selectedEQPresetName;
  double defaultPreAmpDB;
  List<double> eqBandValues;
  bool swipeUpDownForBrightness;
  bool swipeUpDownForVolume;
  bool doubleTapToSkip;
  bool longTouchToSpeedUp;
  double skipDurationSeconds;
  bool wifiSharingEnabled;

  RewindSettings({
    this.appearanceMode = 'Dark',
    this.accentHue = RewindStyle.defaultAccentHue,
    this.accentSaturation = RewindStyle.defaultAccentSaturation,
    this.accentValue = RewindStyle.defaultAccentValue,
    this.viewMode = 'thumbnails',
    this.sortOption = 'Unwatched First',
    this.defaultPlaybackSpeed = 1.0,
    this.resumePlaybackMode = 'Always',
    this.autoPlayNextItem = true,
    this.optimiseItemNamesForDisplay = false,
    this.disableAutoMediaGrouping = false,
    this.enableLiquidGlass = true,
    this.toastDisplayMode = 'Full',
    this.toastPosition = 'Top Right',
    this.timeStretchAudio = true,
    this.isEQEnabled = false,
    this.selectedEQPresetName = '',
    this.defaultPreAmpDB = 0.0,
    List<double>? eqBandValues,
    this.swipeUpDownForBrightness = true,
    this.swipeUpDownForVolume = true,
    this.doubleTapToSkip = true,
    this.longTouchToSpeedUp = true,
    this.skipDurationSeconds = 10.0,
    this.wifiSharingEnabled = false,
  }) : eqBandValues = eqBandValues ?? [0, 0, 0, 0, 0, 0];

  String toJsonString() => jsonEncode({
        'appearanceMode': appearanceMode,
        'accentHue': accentHue,
        'accentSaturation': accentSaturation,
        'accentValue': accentValue,
        'viewMode': viewMode,
        'sortOption': sortOption,
        'defaultPlaybackSpeed': defaultPlaybackSpeed,
        'resumePlaybackMode': resumePlaybackMode,
        'autoPlayNextItem': autoPlayNextItem,
        'optimiseItemNamesForDisplay': optimiseItemNamesForDisplay,
        'disableAutoMediaGrouping': disableAutoMediaGrouping,
        'enableLiquidGlass': enableLiquidGlass,
        'toastDisplayMode': toastDisplayMode,
        'toastPosition': toastPosition,
        'timeStretchAudio': timeStretchAudio,
        'isEQEnabled': isEQEnabled,
        'selectedEQPresetName': selectedEQPresetName,
        'defaultPreAmpDB': defaultPreAmpDB,
        'eqBandValues': eqBandValues,
        'swipeUpDownForBrightness': swipeUpDownForBrightness,
        'swipeUpDownForVolume': swipeUpDownForVolume,
        'doubleTapToSkip': doubleTapToSkip,
        'longTouchToSpeedUp': longTouchToSpeedUp,
        'skipDurationSeconds': skipDurationSeconds,
        'wifiSharingEnabled': wifiSharingEnabled,
      });

  factory RewindSettings.fromJsonString(String raw) {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    final eq = (m['eqBandValues'] as List?)?.map((e) => (e as num).toDouble()).toList();
    return RewindSettings(
      appearanceMode: m['appearanceMode'] ?? 'Dark',
      accentHue: (m['accentHue'] as num?)?.toDouble() ?? RewindStyle.defaultAccentHue,
      accentSaturation: (m['accentSaturation'] as num?)?.toDouble() ?? RewindStyle.defaultAccentSaturation,
      accentValue: (m['accentValue'] as num?)?.toDouble() ?? RewindStyle.defaultAccentValue,
      viewMode: m['viewMode'] ?? 'thumbnails',
      sortOption: m['sortOption'] ?? 'Unwatched First',
      defaultPlaybackSpeed: (m['defaultPlaybackSpeed'] as num?)?.toDouble() ?? 1.0,
      resumePlaybackMode: m['resumePlaybackMode'] ?? 'Always',
      autoPlayNextItem: m['autoPlayNextItem'] ?? true,
      optimiseItemNamesForDisplay: m['optimiseItemNamesForDisplay'] ?? false,
      disableAutoMediaGrouping: m['disableAutoMediaGrouping'] ?? false,
      enableLiquidGlass: m['enableLiquidGlass'] ?? true,
      toastDisplayMode: m['toastDisplayMode'] ?? 'Full',
      toastPosition: m['toastPosition'] ?? 'Top Right',
      timeStretchAudio: m['timeStretchAudio'] ?? true,
      isEQEnabled: m['isEQEnabled'] ?? false,
      selectedEQPresetName: m['selectedEQPresetName'] ?? '',
      defaultPreAmpDB: (m['defaultPreAmpDB'] as num?)?.toDouble() ?? 0.0,
      eqBandValues: (eq != null && eq.length == 6) ? eq : [0, 0, 0, 0, 0, 0],
      swipeUpDownForBrightness: m['swipeUpDownForBrightness'] ?? true,
      swipeUpDownForVolume: m['swipeUpDownForVolume'] ?? true,
      doubleTapToSkip: m['doubleTapToSkip'] ?? true,
      longTouchToSpeedUp: m['longTouchToSpeedUp'] ?? true,
      skipDurationSeconds: (m['skipDurationSeconds'] as num?)?.toDouble() ?? 10.0,
      wifiSharingEnabled: m['wifiSharingEnabled'] ?? false,
    );
  }
}

String formatTimestamp(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  if (h > 0) return '$h:${two(m)}:${two(s)}';
  return '${two(m)}:${two(s)}';
}
