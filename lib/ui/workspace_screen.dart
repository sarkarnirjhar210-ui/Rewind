import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../state/rewind_controller.dart';
import '../theme/rewind_theme.dart';
import 'player_screen.dart';
import 'settings_screen.dart';

class WorkspaceScreen extends StatefulWidget {
  final RewindController controller;
  const WorkspaceScreen({super.key, required this.controller});

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _compactSearchExpanded = false;
  final TextEditingController _searchTextController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.scanDocumentsFolder(silent: true);
    } else if (state == AppLifecycleState.paused) {
      widget.controller.saveSettings();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchTextController.dispose();
    super.dispose();
  }

  void _openFullPlayer(MediaItem item, {List<MediaItem>? queue}) {
    widget.controller.playItem(item, queue: queue);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final p = c.paletteFor(MediaQuery.platformBrightnessOf(context));
        return LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 720;
            final sidebarWidth = constraints.maxWidth < 880 ? 228.0 : 244.0;
            final contentWidth = isCompact ? constraints.maxWidth : constraints.maxWidth - sidebarWidth - 1;

            return Scaffold(
              key: _scaffoldKey,
              backgroundColor: p.canvasBg,
              drawer: isCompact
                  ? Drawer(
                      width: 244,
                      backgroundColor: p.sidebarBg,
                      child: SafeArea(
                        child: _buildSidebar(c, p, closeDrawerOnTap: true),
                      ),
                    )
                  : null,
              body: SafeArea(
                child: Stack(
                  children: [
                    Row(
                      children: [
                        if (!isCompact) ...[
                          SizedBox(
                            width: sidebarWidth,
                            child: Container(
                              color: p.sidebarBg,
                              child: _buildSidebar(c, p, closeDrawerOnTap: false),
                            ),
                          ),
                          Container(width: 1, color: p.divider),
                        ],
                        Expanded(
                          child: Column(
                            children: [
                              _buildTopToolbar(c, p, isCompact: isCompact, width: contentWidth),
                              Container(height: 1, color: p.divider),
                              Expanded(child: _buildMainContent(c, p, isCompact: isCompact)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (c.currentItem != null)
                      Positioned(
                        left: isCompact ? 12 : (sidebarWidth + 20),
                        right: isCompact ? 12 : 20,
                        bottom: 14,
                        child: _buildMiniPlayer(c, p, isCompact: isCompact),
                      ),
                    if (c.toastMessage != null) _buildToastOverlay(c, p),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSidebar(RewindController c, RewindThemePalette p, {required bool closeDrawerOnTap}) {
    final libraryTabs = [
      ('Home', Icons.home_rounded),
      ('Videos', Icons.movie_rounded),
      ('Music', Icons.music_note_rounded),
      ('Playlists', Icons.queue_music_rounded),
      ('Wi-Fi Share', Icons.wifi_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: RewindStyle.topHeaderHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              RewindCassetteLogo(height: 24, accentColor: p.accentPrimary),
              const SizedBox(width: 12),
              Text(
                'Rewind',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: p.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        Container(height: 1, color: p.divider),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              InkWell(
                onTap: () {
                  if (closeDrawerOnTap) Navigator.of(context).pop();
                  c.importMediaFiles();
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [p.accentHighlight, p.accentPrimary]),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.upload_file_rounded, size: 16, color: p.onAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Upload / Open File',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.onAccent),
                        ),
                      ),
                      Icon(Icons.add, size: 15, color: p.onAccent),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  'LIBRARY & NETWORK',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: p.textMuted),
                ),
              ),
              for (final (tab, icon) in libraryTabs)
                _sidebarTabItem(
                  label: tab,
                  icon: icon,
                  selected: c.selectedTab == tab,
                  p: p,
                  onTap: () {
                    c.selectedTab = tab;
                    c.openedFolderId = null;
                    c.openedPlaylistId = null;
                    c.notifyListeners();
                    if (closeDrawerOnTap) Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ),
        Container(height: 1, color: p.divider),
        Padding(
          padding: const EdgeInsets.all(12),
          child: _sidebarTabItem(
            label: 'Settings',
            icon: Icons.settings_rounded,
            selected: c.selectedTab == 'Settings',
            p: p,
            onTap: () {
              c.selectedTab = 'Settings';
              c.notifyListeners();
              if (closeDrawerOnTap) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }

  Widget _sidebarTabItem({
    required String label,
    required IconData icon,
    required bool selected,
    required RewindThemePalette p,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? p.accentPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: selected ? p.onAccent : p.accentReadable),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? p.onAccent : p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopToolbar(
    RewindController c,
    RewindThemePalette p, {
    required bool isCompact,
    required double width,
  }) {
    const double h = 34;
    final useCompactSearch = isCompact || width < 540;

    return Container(
      height: RewindStyle.topHeaderHeight,
      color: p.sidebarBg,
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 12 : 16),
      child: Row(
        children: [
          if (useCompactSearch && (_compactSearchExpanded || c.searchQuery.isNotEmpty)) ...[
            Expanded(child: _buildSearchField(c, p, height: h)),
            const SizedBox(width: 8),
            _squareIconBtn(
              icon: Icons.close_rounded,
              p: p,
              height: h,
              onTap: () {
                _searchTextController.clear();
                c.searchQuery = '';
                c.notifyListeners();
                setState(() => _compactSearchExpanded = false);
              },
            ),
          ] else ...[
            if (isCompact) ...[
              _squareIconBtn(
                icon: Icons.menu_rounded,
                p: p,
                height: h,
                onTap: () => _scaffoldKey.currentState?.openDrawer(),
              ),
              const SizedBox(width: 8),
            ],
            Container(
              height: h,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: p.chipBg,
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                c.selectedTab,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
              ),
            ),
            const SizedBox(width: 8),
            if (useCompactSearch) ...[
              const Spacer(),
              _squareIconBtn(
                icon: Icons.search_rounded,
                p: p,
                height: h,
                onTap: () => setState(() => _compactSearchExpanded = true),
              ),
            ] else
              Expanded(child: _buildSearchField(c, p, height: h)),
            const SizedBox(width: 8),
            _squareIconBtn(
              icon: p.isLight ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              p: p,
              height: h,
              onTap: () {
                c.settings.appearanceMode = p.isLight ? 'Dark' : 'Light';
                c.saveSettings();
                c.notifyListeners();
              },
            ),
            if (c.selectedTab != 'Settings' && c.selectedTab != 'Wi-Fi Share') ...[
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Sort By',
                onSelected: (v) {
                  c.settings.sortOption = v;
                  c.saveSettings();
                  c.notifyListeners();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'Unwatched First', child: Text('Unwatched First')),
                  PopupMenuItem(value: 'Title (A-Z)', child: Text('Title (A-Z)')),
                  PopupMenuItem(value: 'Recently Added', child: Text('Recently Added')),
                ],
                child: Container(
                  height: h,
                  padding: EdgeInsets.symmetric(horizontal: width >= 680 ? 10 : 8),
                  decoration: BoxDecoration(
                    color: p.chipBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_vert_rounded, size: 15, color: p.accentReadable),
                      if (width >= 680) ...[
                        const SizedBox(width: 6),
                        Text(
                          c.settings.sortOption,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.textPrimary),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: h,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.chipBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _viewModePill(c, p, mode: 'thumbnails', icon: Icons.grid_view_rounded),
                    const SizedBox(width: 2),
                    _viewModePill(c, p, mode: 'list', icon: Icons.view_list_rounded),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _viewModePill(
    RewindController c,
    RewindThemePalette p, {
    required String mode,
    required IconData icon,
  }) {
    final active = c.settings.viewMode == mode;
    return InkWell(
      onTap: () {
        c.settings.viewMode = mode;
        c.saveSettings();
        c.notifyListeners();
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: active ? p.accentPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 15, color: active ? p.onAccent : p.textSecondary),
      ),
    );
  }

  Widget _squareIconBtn({
    required IconData icon,
    required RewindThemePalette p,
    required double height,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: height,
        height: height,
        decoration: BoxDecoration(
          color: p.chipBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 16, color: p.accentReadable),
      ),
    );
  }

  Widget _buildSearchField(RewindController c, RewindThemePalette p, {required double height}) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 15, color: p.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchTextController,
              onChanged: (v) {
                c.searchQuery = v;
                c.notifyListeners();
              },
              style: TextStyle(fontSize: 13, color: p.textPrimary),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Search library, videos, audio...',
                hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent(RewindController c, RewindThemePalette p, {required bool isCompact}) {
    if (c.selectedTab == 'Settings') {
      return SettingsScreen(controller: c, isCompact: isCompact);
    }
    if (c.selectedTab == 'Wi-Fi Share') {
      return _buildWiFiSharePage(c, p);
    }
    if (c.selectedTab == 'Playlists') {
      return _buildPlaylistsPage(c, p, isCompact: isCompact);
    }

    // Directional slide transition when opening/closing a folder
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (child, anim) {
        final offset = c.openedFolderId != null
            ? const Offset(0.18, 0)
            : const Offset(-0.18, 0);
        return SlideTransition(
          position: Tween<Offset>(begin: offset, end: Offset.zero).animate(
            CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          ),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
      child: c.openedFolderId != null
          ? _buildFolderDetailView(c, p, key: ValueKey('folder_${c.openedFolderId}'))
          : _buildLibraryDashboard(c, p, isCompact: isCompact, key: const ValueKey('library_root')),
    );
  }

  Widget _buildLibraryDashboard(
    RewindController c,
    RewindThemePalette p, {
    required bool isCompact,
    Key? key,
  }) {
    final entries = c.groupedLibraryEntries;
    return ListView(
      key: key,
      padding: EdgeInsets.fromLTRB(20, 20, 20, c.currentItem != null ? 96 : 28),
      children: [
        // Full-width Upload Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: p.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add media to Rewind',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${c.libraryItems.length} item(s) in library • Powered by libmpv (MKV, ASS, 4K HDR)',
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton.icon(
                    onPressed: c.importMediaFiles,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.accentPrimary,
                      foregroundColor: p.onAccent,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(isCompact ? 'Add' : 'Upload File'),
                  ),
                  if (c.libraryItems.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => _openFullPlayer(c.libraryItems.first),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.textPrimary,
                        side: BorderSide(color: p.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: const Text('Play'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                'Your Media Library',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.textPrimary),
              ),
            ),
            InkWell(
              onTap: () => _promptCreateFolder(c),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 32,
                padding: EdgeInsets.symmetric(horizontal: isCompact ? 10 : 12),
                decoration: BoxDecoration(
                  color: p.chipBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.create_new_folder_rounded, size: 15, color: p.accentReadable),
                    if (!isCompact) ...[
                      const SizedBox(width: 6),
                      Text(
                        'New Folder',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.accentReadable),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (entries.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: p.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                Icon(Icons.video_library_outlined, size: 32, color: p.textMuted),
                const SizedBox(height: 10),
                Text(
                  'Drop media into Rewind\'s Documents folder or tap Upload File.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: p.textSecondary),
                ),
              ],
            ),
          )
        else if (c.settings.viewMode == 'thumbnails')
          LayoutBuilder(
            builder: (context, gridConstraints) {
              final cols = (gridConstraints.maxWidth / 270).floor().clamp(1, 5);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: cols == 1 ? 1.75 : 1.38,
                ),
                itemCount: entries.length,
                itemBuilder: (_, idx) => _buildEntryCard(c, p, entries[idx]),
              );
            },
          )
        else
          Container(
            decoration: BoxDecoration(
              color: p.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  _buildEntryListRow(c, p, entries[i]),
                  if (i < entries.length - 1) Divider(height: 1, color: p.divider),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildEntryCard(RewindController c, RewindThemePalette p, LibraryDisplayEntry entry) {
    final first = entry.items.isEmpty ? null : entry.items.first;
    return InkWell(
      onTap: () {
        if (entry.isFolder) {
          c.openedFolderId = entry.id;
          c.notifyListeners();
        } else if (first != null) {
          _openFullPlayer(first);
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: p.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.border),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: LinearGradient(
                    colors: [p.secondaryCardBg, p.canvasBg],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    Center(
                      child: Icon(
                        entry.isFolder
                            ? (entry.isCustomFolder ? Icons.folder_rounded : Icons.video_collection_rounded)
                            : Icons.play_circle_fill_rounded,
                        size: 36,
                        color: Colors.white.withOpacity(0.88),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.62),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          entry.isFolder
                              ? '${entry.items.length} item(s)'
                              : (first?.resolution ?? 'MEDIA'),
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.isFolder
                            ? entry.name
                            : first!.displayTitle(optimised: c.settings.optimiseItemNamesForDisplay),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.isFolder
                            ? (entry.isCustomFolder ? 'Custom Folder' : 'Auto-Grouped Series')
                            : '${first!.folderLabel} • ${first.fileSizeText}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (!entry.isFolder && first != null) _itemOptionsMenu(c, p, first),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEntryListRow(RewindController c, RewindThemePalette p, LibraryDisplayEntry entry) {
    final first = entry.items.isEmpty ? null : entry.items.first;
    return ListTile(
      onTap: () {
        if (entry.isFolder) {
          c.openedFolderId = entry.id;
          c.notifyListeners();
        } else if (first != null) {
          _openFullPlayer(first);
        }
      },
      leading: Container(
        width: 44,
        height: 36,
        decoration: BoxDecoration(
          color: p.chipBg,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Icon(
          entry.isFolder ? Icons.folder_rounded : Icons.movie_rounded,
          color: p.accentReadable,
          size: 18,
        ),
      ),
      title: Text(
        entry.isFolder
            ? entry.name
            : first!.displayTitle(optimised: c.settings.optimiseItemNamesForDisplay),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
      ),
      subtitle: Text(
        entry.isFolder
            ? '${entry.items.length} items'
            : '${first!.folderLabel} • ${first.fileSizeText}',
        style: TextStyle(fontSize: 11, color: p.textSecondary),
      ),
      trailing: !entry.isFolder && first != null
          ? _itemOptionsMenu(c, p, first)
          : Icon(Icons.chevron_right_rounded, color: p.textMuted),
    );
  }

  Widget _itemOptionsMenu(RewindController c, RewindThemePalette p, MediaItem item) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_horiz_rounded, size: 18, color: p.accentReadable),
      onSelected: (action) {
        if (action == 'play') {
          _openFullPlayer(item);
        } else if (action == 'pin') {
          c.togglePin(item);
        } else if (action == 'remove') {
          c.removeItem(item);
        } else if (action.startsWith('folder:')) {
          c.moveItemToFolder(item, action.substring(7));
        } else if (action.startsWith('pl:')) {
          c.addItemToPlaylist(item, action.substring(3));
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'play', child: Text('Play')),
        PopupMenuItem(value: 'pin', child: Text(item.isPinned ? 'Unpin' : 'Pin to Sidebar')),
        for (final f in c.customFolders)
          PopupMenuItem(value: 'folder:${f.id}', child: Text('Move to "${f.name}"')),
        for (final pl in c.playlists)
          PopupMenuItem(value: 'pl:${pl.id}', child: Text('Add to "${pl.name}"')),
        const PopupMenuItem(
          value: 'remove',
          child: Text('Remove from Library', style: TextStyle(color: Colors.redAccent)),
        ),
      ],
    );
  }

  Widget _buildFolderDetailView(RewindController c, RewindThemePalette p, {Key? key}) {
    final matches = c.groupedLibraryEntries.where((e) => e.id == c.openedFolderId);
    final entry = matches.isEmpty ? null : matches.first;
    if (entry == null) {
      return Center(
        child: TextButton(
          onPressed: () {
            c.openedFolderId = null;
            c.notifyListeners();
          },
          child: const Text('Back to Library'),
        ),
      );
    }

    return ListView(
      key: key,
      padding: EdgeInsets.fromLTRB(20, 20, 20, c.currentItem != null ? 96 : 28),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () {
                c.openedFolderId = null;
                c.notifyListeners();
              },
              icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: p.accentReadable),
            ),
            Expanded(
              child: Text(
                entry.name,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.textPrimary),
              ),
            ),
            if (entry.items.isNotEmpty)
              ElevatedButton.icon(
                onPressed: () => _openFullPlayer(entry.items.first, queue: entry.items),
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.accentPrimary,
                  foregroundColor: p.onAccent,
                  elevation: 0,
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: const Text('Play All'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: p.cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < entry.items.length; i++) ...[
                ListTile(
                  onTap: () => _openFullPlayer(entry.items[i], queue: entry.items),
                  leading: Icon(Icons.play_circle_outline_rounded, color: p.accentReadable),
                  title: Text(
                    entry.items[i].displayTitle(optimised: c.settings.optimiseItemNamesForDisplay),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                  subtitle: Text(
                    entry.items[i].fileSizeText,
                    style: TextStyle(fontSize: 11, color: p.textSecondary),
                  ),
                  trailing: _itemOptionsMenu(c, p, entry.items[i]),
                ),
                if (i < entry.items.length - 1) Divider(height: 1, color: p.divider),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlaylistsPage(RewindController c, RewindThemePalette p, {required bool isCompact}) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Playlists',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.textPrimary),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _promptCreatePlaylist(c),
              style: ElevatedButton.styleFrom(
                backgroundColor: p.accentPrimary,
                foregroundColor: p.onAccent,
                elevation: 0,
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('New Playlist'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (c.playlists.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: p.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Text(
              'No playlists yet. Create one and add items from any card\'s ⋯ menu.',
              style: TextStyle(fontSize: 13, color: p.textSecondary),
            ),
          )
        else
          for (final pl in c.playlists)
            Card(
              color: p.cardBg,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: p.border),
              ),
              child: ListTile(
                leading: Icon(Icons.queue_music_rounded, color: p.accentReadable),
                title: Text(pl.name, style: TextStyle(fontWeight: FontWeight.w700, color: p.textPrimary)),
                subtitle: Text('${pl.itemPaths.length} item(s)', style: TextStyle(color: p.textSecondary)),
                trailing: ElevatedButton(
                  onPressed: () {
                    final matched = c.libraryItems
                        .where((i) => pl.itemPaths.contains(i.filePath))
                        .toList();
                    if (matched.isNotEmpty) {
                      _openFullPlayer(matched.first, queue: matched);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.accentPrimary,
                    foregroundColor: p.onAccent,
                    elevation: 0,
                  ),
                  child: const Text('Play'),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildWiFiSharePage(RewindController c, RewindThemePalette p) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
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
                  Icon(Icons.wifi_tethering_rounded, color: p.accentReadable),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sharing via Wi-Fi',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.textPrimary),
                    ),
                  ),
                  Switch(
                    value: c.settings.wifiSharingEnabled,
                    activeColor: p.accentPrimary,
                    onChanged: (v) => c.toggleWiFiSharing(v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                c.settings.wifiSharingEnabled
                    ? 'Open ${c.wifiAddress} in any browser on the same Wi-Fi network to upload videos straight into Rewind.'
                    : 'Enable Wi-Fi Sharing to transfer videos and music from any device over your local network.',
                style: TextStyle(fontSize: 13, color: p.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniPlayer(RewindController c, RewindThemePalette p, {required bool isCompact}) {
    final item = c.currentItem!;
    return RewindGlassBox(
      borderRadius: 14,
      enabled: c.settings.enableLiquidGlass,
      fallbackColor: p.cardBg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => PlayerScreen(controller: c)),
            ),
            child: Container(
              width: isCompact ? 44 : 60,
              height: 36,
              decoration: BoxDecoration(
                color: p.secondaryCardBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(Icons.movie_rounded, size: 18, color: p.accentReadable),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => PlayerScreen(controller: c)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.displayTitle(optimised: c.settings.optimiseItemNamesForDisplay),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.textPrimary),
                  ),
                  Text(
                    '${formatTimestamp(c.position)} / ${formatTimestamp(c.duration)}',
                    style: TextStyle(fontSize: 10, color: p.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: c.togglePlayPause,
            icon: Icon(
              c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: p.accentPrimary,
            ),
          ),
          IconButton(
            onPressed: c.nextTrack,
            icon: Icon(Icons.skip_next_rounded, color: p.textPrimary),
          ),
          IconButton(
            onPressed: c.closeMiniPlayer,
            icon: Icon(Icons.close_rounded, size: 18, color: p.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildToastOverlay(RewindController c, RewindThemePalette p) {
    Alignment align = Alignment.topRight;
    switch (c.settings.toastPosition) {
      case 'Top Left':
        align = Alignment.topLeft;
        break;
      case 'Middle-Top':
        align = Alignment.topCenter;
        break;
      case 'Center':
        align = Alignment.center;
        break;
      case 'Bottom Left':
        align = Alignment.bottomLeft;
        break;
      case 'Middle-Bottom':
        align = Alignment.bottomCenter;
        break;
      case 'Bottom Right':
        align = Alignment.bottomRight;
        break;
      default:
        align = Alignment.topRight;
    }
    return IgnorePointer(
      child: Align(
        alignment: align,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 68, 20, 90),
          child: RewindGlassBox(
            borderRadius: 12,
            enabled: c.settings.enableLiquidGlass,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: p.accentPrimary, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  c.toastMessage!,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _promptCreateFolder(RewindController c) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Custom Folder'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Folder name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Create')),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await c.createCustomFolder(name);
    }
  }

  Future<void> _promptCreatePlaylist(RewindController c) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Playlist'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Playlist name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Create')),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await c.createPlaylist(name);
    }
  }
}
