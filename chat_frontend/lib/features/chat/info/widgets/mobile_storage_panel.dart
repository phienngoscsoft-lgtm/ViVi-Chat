import '../../../../core/theme/app_colors.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/app_toast.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../data/media_repository.dart';
import '../../state/sender_profiles_state.dart';
import '../../../../data/message_repository.dart';
import '../../../../data/models/shared_item.dart';
import '../../../../data/models/shared_item.dart' as sm show Page;
import '../../../../services/auth_storage.dart';
import '../media_item_viewer.dart';
import '../../widgets/share_arrow_icon.dart';
import '../media_thumb_action_handler.dart';
import '../../search/chat_search_state.dart';
import '../storage_screen.dart' show StorageTab;
import 'file_list_preview.dart';
import 'link_list_preview.dart';
import 'media_thumb_actions.dart';
import 'media_thumb_image.dart';
import 'storage_share_screen.dart';
import 'mobile_date_filter_sheet.dart';
import 'mobile_file_type_sheet.dart';
import 'mobile_sender_filter_sheet.dart';
import 'storage_day_group.dart';
import 'storage_mobile_tiles.dart';
import 'storage_voice_list_tile.dart';
import '../../../../core/errors/user_facing_error.dart';

/// Widget quản lý "Kho lưu trữ" (Ảnh, file, link) phong cách Zalo Mobile.
/// Sử dụng cho thiết bị di động (Mobile/Narrow Layout).
class MobileStoragePanel extends ConsumerStatefulWidget {
  const MobileStoragePanel({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.initialTab,
    this.onBack,
    this.embedded = false,
    this.showSenderFilter = true,
    this.pickerMode = false,
    this.onSendSelected,
  });

  final String conversationId;
  final String peerId;

  /// Tab mở đầu. Ở chế độ [embedded] đây cũng là tab đang xem: widget cha đổi
  /// giá trị này thì panel chuyển tab theo, không cần TabBar của riêng nó.
  final StorageTab initialTab;

  /// Bỏ trống khi [embedded] — lúc đó panel không vẽ header nên không có nút back.
  final VoidCallback? onBack;

  /// Feature 030 — Nhúng thẳng vào thân màn khác (My Documents) thay vì chiếm
  /// nguyên một route: ẩn header và TabBar nội bộ để không lặp lại tiêu đề và
  /// thanh tab mà màn cha đã vẽ.
  final bool embedded;

  /// Kho cá nhân chỉ có một người nên lọc theo người gửi là vô nghĩa ở đó.
  final bool showSenderFilter;

  /// "Gửi từ My Documents" — panel vào thẳng select mode (chạm là chọn, không
  /// cần long-press) và không tự thoát select mode khi đổi tab. Thanh hành
  /// động dưới cùng chỉ còn nút "Gửi" gọi [onSendSelected] thay vì Share/Xem
  /// tin nhắn/Xoá (những hành động đó vô nghĩa trong một picker).
  final bool pickerMode;

  /// Bắt buộc khi [pickerMode]. Nhận danh sách messageId đã chọn khi người
  /// dùng bấm "Gửi".
  final Future<void> Function(List<String> messageIds)? onSendSelected;

  @override
  ConsumerState<MobileStoragePanel> createState() => _MobileStoragePanelState();
}

class _MobileStoragePanelState extends ConsumerState<MobileStoragePanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // Mỗi tab (ảnh/file/link/voice) gom state phân trang + cuộn vào một holder
  // `_StorageTab`, dùng chung một thuật toán tải trang `_loadMore`. Khởi tạo ở
  // initState vì fetch closure cần `ref`/`widget`.
  late final _StorageTab<MediaItem> _mediaTab;
  late final _StorageTab<FileItem> _filesTab;
  late final _StorageTab<LinkItem> _linksTab;
  late final _StorageTab<TextItem> _textsTab;
  late final _StorageTab<VoiceItem> _voicesTab;

  /// Thứ tự tab, dùng chung cho TabController, TabBarView và ánh xạ
  /// [StorageTab] → chỉ mục. Sửa thứ tự ở đây là đủ cho cả ba chỗ.
  static const List<StorageTab> _tabOrder = [
    StorageTab.media,
    StorageTab.files,
    StorageTab.links,
    StorageTab.texts,
  ];

  // Getter tương thích: code build đọc theo tên phẳng như trước khi gom holder.
  List<MediaItem> get _media => _mediaTab.items;
  List<FileItem> get _files => _filesTab.items;
  List<LinkItem> get _links => _linksTab.items;
  List<TextItem> get _texts => _textsTab.items;
  List<VoiceItem> get _voices => _voicesTab.items;
  bool get _mediaLoading => _mediaTab.loading;
  bool get _filesLoading => _filesTab.loading;
  bool get _linksLoading => _linksTab.loading;
  bool get _textsLoading => _textsTab.loading;
  bool get _voicesLoading => _voicesTab.loading;
  Object? get _mediaError => _mediaTab.error;
  Object? get _filesError => _filesTab.error;
  Object? get _linksError => _linksTab.error;
  Object? get _textsError => _textsTab.error;
  Object? get _voicesError => _voicesTab.error;
  ScrollController get _mediaScroll => _mediaTab.scroll;
  ScrollController get _filesScroll => _filesTab.scroll;
  ScrollController get _linksScroll => _linksTab.scroll;
  ScrollController get _textsScroll => _textsTab.scroll;
  ScrollController get _voicesScroll => _voicesTab.scroll;

  static const int _pageSize = 30;

  // Trạng thái bộ lọc
  String? _selectedSenderId;
  String? _selectedSenderName;
  DateTime? _filterFrom;
  DateTime? _filterTo;
  bool _onlyVideos = false;
  FileTypeFilter _fileType = FileTypeFilter.all;
  int _mediaGridCount = 3;

  // Trạng thái lựa chọn (Select Mode)
  bool _isSelectMode = false;
  final Set<String> _selectedItemIds = {};

  // Tìm kiếm
  bool _isSearching = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  final _searchFocusNode = FocusNode();

  void _toggleSelect(String messageId) {
    setState(() {
      if (_selectedItemIds.contains(messageId)) {
        _selectedItemIds.remove(messageId);
      } else {
        _selectedItemIds.add(messageId);
      }
    });
  }

  void _activateSelectModeWith(String messageId) {
    if (!_isSelectMode) {
      setState(() {
        _isSelectMode = true;
        _selectedItemIds.clear();
        _selectedItemIds.add(messageId);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _isSelectMode = widget.pickerMode;
    _tabCtrl = TabController(
      length: _tabOrder.length + 1, // + tab Tin nhắn thoại (chỉ có ở mobile)
      vsync: this,
      initialIndex: _indexOf(widget.initialTab),
    );
    _tabCtrl.addListener(() {
      // Rebuild để cập nhật hiển thị chip bộ lọc và reset trạng thái chọn khi đổi tab
      // (ở picker mode select mode không tự thoát, chỉ xoá lựa chọn cũ).
      if (mounted) {
        setState(() {
          _isSelectMode = widget.pickerMode;
          _selectedItemIds.clear();
        });
      }
    });

    // Khởi tạo holder từng tab với hàm fetch riêng (đọc filter hiện tại lúc gọi).
    _mediaTab = _StorageTab<MediaItem>(
      fetch: ({before}) => ref
          .read(mediaRepositoryProvider)
          .listConversationMedia(
            widget.conversationId,
            type: _onlyVideos ? 'video' : 'both',
            limit: _pageSize,
            before: before,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          ),
    );
    _filesTab = _StorageTab<FileItem>(
      fetch: ({before}) => ref
          .read(mediaRepositoryProvider)
          .listConversationFiles(
            widget.conversationId,
            limit: _pageSize,
            before: before,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
            fileType: _fileType.wireValue,
          ),
    );
    _linksTab = _StorageTab<LinkItem>(
      fetch: ({before}) => ref
          .read(mediaRepositoryProvider)
          .listConversationLinks(
            widget.conversationId,
            limit: _pageSize,
            before: before,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          ),
    );
    _textsTab = _StorageTab<TextItem>(
      fetch: ({before}) => ref
          .read(mediaRepositoryProvider)
          .listConversationTexts(
            widget.conversationId,
            limit: _pageSize,
            before: before,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          ),
    );
    _voicesTab = _StorageTab<VoiceItem>(
      fetch: ({before}) => ref
          .read(mediaRepositoryProvider)
          .listConversationVoices(
            widget.conversationId,
            limit: _pageSize,
            before: before,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          ),
    );

    // Tải cache đồng bộ ngay lập tức để hiển thị 0ms không xoay loading
    final repo = ref.read(mediaRepositoryProvider);
    final cachedMedia = repo.getCachedConversationMediaSync(
      widget.conversationId,
    );
    final cachedFiles = repo.getCachedConversationFilesSync(
      widget.conversationId,
    );
    final cachedLinks = repo.getCachedConversationLinksSync(
      widget.conversationId,
    );

    if (cachedMedia.isNotEmpty) _mediaTab.items.addAll(cachedMedia);
    if (cachedFiles.isNotEmpty) _filesTab.items.addAll(cachedFiles);
    if (cachedLinks.isNotEmpty) _linksTab.items.addAll(cachedLinks);

    _mediaTab.scroll.addListener(
      () => _onScroll(_mediaTab.scroll, () => _loadMore(_mediaTab)),
    );
    _filesTab.scroll.addListener(
      () => _onScroll(_filesTab.scroll, () => _loadMore(_filesTab)),
    );
    _linksTab.scroll.addListener(
      () => _onScroll(_linksTab.scroll, () => _loadMore(_linksTab)),
    );
    _textsTab.scroll.addListener(
      () => _onScroll(_textsTab.scroll, () => _loadMore(_textsTab)),
    );
    _voicesTab.scroll.addListener(
      () => _onScroll(_voicesTab.scroll, () => _loadMore(_voicesTab)),
    );

    for (final tab in _allTabs) {
      _loadMore(tab, initial: true);
    }
  }

  /// Chuyển tab khi widget cha đổi [MobileStoragePanel.initialTab] — đường đi
  /// duy nhất để đổi tab ở chế độ nhúng, vì TabBar nội bộ bị ẩn.
  @override
  void didUpdateWidget(covariant MobileStoragePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      _tabCtrl.index = _indexOf(widget.initialTab);
    }
  }

  List<_StorageTab> get _allTabs => [
    _mediaTab,
    _filesTab,
    _linksTab,
    _textsTab,
    _voicesTab,
  ];

  static int _indexOf(StorageTab tab) => _tabOrder.indexOf(tab);

  @override
  void dispose() {
    _tabCtrl.dispose();
    for (final tab in _allTabs) {
      tab.dispose();
    }
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _applyFilters() {
    setState(() {
      for (final tab in _allTabs) {
        tab.reset();
      }
    });

    for (final tab in _allTabs) {
      _loadMore(tab, initial: true);
    }
  }

  void _onScroll(ScrollController c, VoidCallback loadMore) {
    if (c.position.pixels >= c.position.maxScrollExtent - 200) loadMore();
  }

  /// Tải một trang cho [tab] (chung cho ảnh/file/link/voice). [initial]=true là
  /// lần tải đầu (bỏ qua cờ hasMore, thay toàn bộ danh sách).
  Future<void> _loadMore<T>(_StorageTab<T> tab, {bool initial = false}) async {
    if (tab.loading || (!tab.hasMore && !initial)) return;
    setState(() => tab.loading = true);
    try {
      final page = await tab.fetch(before: tab.before);
      if (!mounted) return;
      setState(() {
        if (initial) tab.items.clear();
        tab.items.addAll(page.items);
        tab.before = page.nextBefore;
        tab.hasMore = page.nextBefore != null;
      });
    } catch (e) {
      if (mounted) setState(() => tab.error = e);
    } finally {
      if (mounted) setState(() => tab.loading = false);
    }
  }

  void _openMedia(MediaItem tapped, List<MediaItem> filteredList) {
    openMediaItemViewer(
      context,
      items: filteredList,
      tapped: tapped,
      headerTitle: AppLocalizations.of(context)!.mediaPhotosVideos,
      senderProfiles:
          ref.read(senderProfilesProvider(widget.conversationId)).valueOrNull ??
          const {},
    );
  }

  Future<void> _openFile(FileItem f) async {
    final uri = Uri.tryParse(f.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openLink(LinkItem l) async {
    final uri = Uri.tryParse(l.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // Lọc nội dung dựa trên SearchQuery
  List<MediaItem> get _filteredMedia {
    if (_searchQuery.trim().isEmpty) return _media;
    final query = _searchQuery.toLowerCase();
    return _media.where((m) {
      final fileName = Uri.tryParse(m.url)?.pathSegments.lastOrNull ?? '';
      return fileName.toLowerCase().contains(query);
    }).toList();
  }

  List<FileItem> get _filteredFiles {
    if (_searchQuery.trim().isEmpty) return _files;
    final query = _searchQuery.toLowerCase();
    return _files.where((f) => f.name.toLowerCase().contains(query)).toList();
  }

  List<LinkItem> get _filteredLinks {
    if (_searchQuery.trim().isEmpty) return _links;
    final query = _searchQuery.toLowerCase();
    return _links
        .where(
          (l) =>
              (l.snippet ?? '').toLowerCase().contains(query) ||
              l.url.toLowerCase().contains(query),
        )
        .toList();
  }

  List<TextItem> get _filteredTexts {
    if (_searchQuery.trim().isEmpty) return _texts;
    final query = _searchQuery.toLowerCase();
    return _texts.where((t) => t.text.toLowerCase().contains(query)).toList();
  }

  List<VoiceItem> get _filteredVoices {
    if (_searchQuery.trim().isEmpty) return _voices;
    final query = _searchQuery.toLowerCase();
    return _voices
        .where((v) => v.senderId.toLowerCase().contains(query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Nạp sẵn hồ sơ người gửi để lúc mở ảnh fullscreen đã có tên + avatar
    // (API kho lưu trữ chỉ trả senderId).
    ref.watch(senderProfilesProvider(widget.conversationId));

    // Nếu đang tìm kiếm và có gõ keyword, ta hiển thị kết quả tìm kiếm tổng hợp
    final showSearchResults = _isSearching && _searchQuery.trim().isNotEmpty;

    return Column(
      children: [
        if (!widget.embedded) _buildHeader(l10n),
        if (!showSearchResults) ...[
          if (!widget.embedded) _buildTabBar(l10n),
          _buildFilterRow(l10n),
        ],
        Expanded(
          child: showSearchResults
              ? _buildSearchResultsView(l10n)
              : TabBarView(
                  controller: _tabCtrl,
                  // Nhúng trong màn khác thì vuốt ngang thuộc về màn cha (đổi
                  // hội thoại / mở panel), không phải để đổi tab.
                  physics: widget.embedded
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  children: [
                    _buildMediaTab(l10n),
                    _buildFilesTab(l10n),
                    _buildLinksTab(l10n),
                    _buildTextsTab(l10n),
                    _buildVoicesTab(l10n),
                  ],
                ),
        ),
        if (_isSelectMode && !showSearchResults) _buildBottomActionBar(l10n),
      ],
    );
  }

  void _navigateToTab(int tabIndex) {
    setState(() {
      _tabCtrl.index = tabIndex;
      _isSearching = false;
      _searchQuery = '';
      _searchController.clear();
    });
  }

  Widget _buildSearchResultsView(AppLocalizations l10n) {
    final matchedMedia = _filteredMedia;
    final matchedFiles = _filteredFiles;
    final matchedLinks = _filteredLinks;
    final matchedVoices = _filteredVoices;

    if (matchedMedia.isEmpty &&
        matchedFiles.isEmpty &&
        matchedLinks.isEmpty &&
        matchedVoices.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text(
            AppLocalizations.of(context)!.noResultsFound,
            style: TextStyle(color: Colors.grey, fontSize: 15),
          ),
        ),
      );
    }

    final children = <Widget>[];

    // 1. Section Media
    if (matchedMedia.isNotEmpty) {
      children.add(_buildSearchSectionHeader('Media (${matchedMedia.length})'));
      children.add(
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(8),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: matchedMedia.length,
          itemBuilder: (context, idx) {
            final m = matchedMedia[idx];
            return InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: () => _navigateToTab(0), // Chuyển sang tab Media
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: MediaThumbImage(
                  item: m,
                  errorWidget: Container(
                    color: const Color(0xFFE5E5EA),
                    child: const Icon(Icons.image, color: Colors.grey),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    // 2. Section Files
    if (matchedFiles.isNotEmpty) {
      children.add(_buildSearchSectionHeader('Files (${matchedFiles.length})'));
      children.add(
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: matchedFiles.length,
          separatorBuilder: (_, _) =>
              const Divider(height: 1, color: Color(0xFFE5E5EA)),
          itemBuilder: (context, idx) {
            final f = matchedFiles[idx];
            return ListTile(
              leading: const Icon(
                Icons.insert_drive_file,
                color: AppColors.brandBlue,
              ),
              title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                f.sizeBytes != null
                    ? '${(f.sizeBytes! / 1024).toStringAsFixed(1)} KB'
                    : '',
              ),
              onTap: () => _navigateToTab(1), // Chuyển sang tab Files
            );
          },
        ),
      );
    }

    // 3. Section Links
    if (matchedLinks.isNotEmpty) {
      children.add(_buildSearchSectionHeader('Links (${matchedLinks.length})'));
      children.add(
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: matchedLinks.length,
          separatorBuilder: (_, _) =>
              const Divider(height: 1, color: Color(0xFFE5E5EA)),
          itemBuilder: (context, idx) {
            final l = matchedLinks[idx];
            return ListTile(
              leading: const Icon(Icons.link, color: AppColors.brandBlue),
              title: Text(
                l.snippet ?? l.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                l.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _navigateToTab(2), // Chuyển sang tab Links
            );
          },
        ),
      );
    }

    // 4. Section Voices
    if (matchedVoices.isNotEmpty) {
      children.add(
        _buildSearchSectionHeader('Voices (${matchedVoices.length})'),
      );
      children.add(
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: matchedVoices.length,
          separatorBuilder: (_, _) =>
              const Divider(height: 1, color: Color(0xFFE5E5EA)),
          itemBuilder: (context, idx) {
            final v = matchedVoices[idx];
            return ListTile(
              leading: const Icon(Icons.mic, color: AppColors.brandBlue),
              title: Text(
                'Voice message from ${v.senderId}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                v.durationMs != null
                    ? '${(v.durationMs! / 1000).toStringAsFixed(1)}s'
                    : '',
              ),
              onTap: () => _navigateToTab(3), // Chuyển sang tab Voices
            );
          },
        ),
      );
    }

    return ListView(children: children);
  }

  Widget _buildSearchSectionHeader(String title) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFF2F2F7),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF8E8E93),
        ),
      ),
    );
  }

  /// Thanh hành động của picker "Gửi từ My Documents" — chỉ một nút Gửi,
  /// khác với thanh Share/Xem tin nhắn/Xoá của luồng duyệt kho thông thường.
  bool _sending = false;

  Widget _buildSendActionBar(bool hasSelection) {
    final canSend = hasSelection && !_sending;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE0E0E0), width: 1.0)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: canSend
                  ? () async {
                      setState(() => _sending = true);
                      try {
                        await widget.onSendSelected!(_selectedItemIds.toList());
                      } finally {
                        if (mounted) setState(() => _sending = false);
                      }
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandBlue,
                disabledBackgroundColor: const Color(0xFFE0E0E0),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Text(
                      hasSelection
                          ? AppLocalizations.of(
                              context,
                            )!.sendWithCount(_selectedItemIds.length)
                          : AppLocalizations.of(context)!.send,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActionBar(AppLocalizations l10n) {
    final hasSelection = _selectedItemIds.isNotEmpty;
    final singleSelection = _selectedItemIds.length == 1;

    if (widget.pickerMode) {
      return _buildSendActionBar(hasSelection);
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE0E0E0), width: 1.0)),
      ),
      child: SafeArea(
        top: false,
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // Nút Share
              Expanded(
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onTap: hasSelection
                      ? () async {
                          String fileType = 'photo';
                          if (_tabCtrl.index == 1) fileType = 'file';
                          if (_tabCtrl.index == 2) fileType = 'link';
                          if (_tabCtrl.index == 3) fileType = 'voice';

                          String? previewUrl;
                          if (fileType == 'photo' &&
                              _selectedItemIds.isNotEmpty) {
                            try {
                              final firstMedia = _media.firstWhere(
                                (m) =>
                                    _selectedItemIds.contains(m.messageId) &&
                                    !m.isVideo,
                              );
                              previewUrl = firstMedia.url;
                            } catch (_) {}
                          }

                          final result = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (context) => StorageShareScreen(
                                messageIds: _selectedItemIds.toList(),
                                fileType: fileType,
                                count: _selectedItemIds.length,
                                previewUrl: previewUrl,
                              ),
                            ),
                          );

                          if (result == true && mounted) {
                            setState(() {
                              _selectedItemIds.clear();
                              _isSelectMode = false;
                            });
                          }
                        }
                      : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ShareArrowIcon(
                        color: hasSelection
                            ? const Color(0xFF007AFF)
                            : Colors.grey,
                        size: 24,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Share',
                        style: TextStyle(
                          fontSize: 12,
                          color: hasSelection
                              ? const Color(0xFF007AFF)
                              : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Nút View message
              Expanded(
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onTap: singleSelection
                      ? () {
                          final msgId = _selectedItemIds.first;
                          ref
                              .read(highlightedMessageIdProvider.notifier)
                              .state = MessageHighlight(
                            messageId: msgId,
                            peerId: widget.peerId,
                          );
                          widget.onBack?.call();
                          if (context.mounted) {
                            context.go('/chat/${widget.peerId}');
                          }
                        }
                      : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.reply_outlined,
                        color: singleSelection
                            ? const Color(0xFF007AFF)
                            : Colors.grey,
                        size: 24,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'View message',
                        style: TextStyle(
                          fontSize: 12,
                          color: singleSelection
                              ? const Color(0xFF007AFF)
                              : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Nút Delete
              Expanded(
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onTap: hasSelection
                      ? () {
                          _showDeleteConfirmDialog();
                        }
                      : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.delete_outline,
                        color: hasSelection
                            ? const Color(0xFFD32F2F)
                            : Colors.grey,
                        size: 24,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Delete',
                        style: TextStyle(
                          fontSize: 12,
                          color: hasSelection
                              ? const Color(0xFFD32F2F)
                              : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeleteConfirmDialog() {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Delete items'),
          content: Text(
            'Are you sure you want to delete ${_selectedItemIds.length} selected items? This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                final count = _selectedItemIds.length;
                final idsToDelete = _selectedItemIds.toList();

                try {
                  // Gọi API ẩn/xóa tin nhắn hàng loạt trên server
                  final repo = ref.read(messageRepositoryProvider);
                  await repo.hideForMeBatch(idsToDelete, chatId: widget.peerId);

                  if (!mounted) return;

                  setState(() {
                    // Xóa khỏi các danh sách local để cập nhật UI ngay lập tức
                    _media.removeWhere(
                      (item) => idsToDelete.contains(item.messageId),
                    );
                    _files.removeWhere(
                      (item) => idsToDelete.contains(item.messageId),
                    );
                    _links.removeWhere(
                      (item) => idsToDelete.contains(item.messageId),
                    );
                    _voices.removeWhere(
                      (item) => idsToDelete.contains(item.messageId),
                    );

                    _selectedItemIds.clear();
                    _isSelectMode = false;
                  });
                  // ignore: use_build_context_synchronously
                  AppToast.show(context, 'Deleted $count items');
                } catch (e) {
                  if (!mounted) return;
                  // ignore: use_build_context_synchronously
                  showErrorToast(
                    context,
                    e,
                    action: AppLocalizations.of(context)!.deleteFileFailed,
                  );
                }
              },
              child: const Text(
                'Delete',
                style: TextStyle(color: Color(0xFFD32F2F)),
              ),
            ),
          ],
        );
      },
    );
  }

  // 1. Zalo-style Header với màu xanh chủ đạo
  Widget _buildHeader(AppLocalizations l10n) {
    if (_isSearching) {
      return Container(
        height: 56,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Color(0xFF5F6368)),
              onPressed: () {
                setState(() {
                  _isSearching = false;
                  _searchQuery = '';
                  _searchController.clear();
                });
              },
            ),
            Expanded(
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.brandBlue, width: 1.5),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Colors.grey, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        autofocus: true,
                        onChanged: (val) {
                          setState(() {
                            _searchQuery = val;
                          });
                        },
                        decoration: InputDecoration(
                          hintText: _getSearchPlaceholder(),
                          hintStyle: const TextStyle(
                            color: Color(0xFF757575),
                            fontSize: 14,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF1C1F23),
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _searchQuery = '';
                            _searchController.clear();
                          });
                        },
                        child: const Icon(
                          Icons.clear,
                          color: Colors.grey,
                          size: 18,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_isSelectMode) {
      return Container(
        height: 56,
        color: AppColors.brandBlue,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () {
                setState(() {
                  _isSelectMode = false;
                  _selectedItemIds.clear();
                });
              },
            ),
            Expanded(
              child: Text(
                'Selected: ${_selectedItemIds.length} items',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      height: 56,
      color: AppColors.brandBlue,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: widget.onBack,
          ),
          const Expanded(
            child: Text(
              'Media, files, links',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            tooltip: AppLocalizations.of(context)!.search,
            onPressed: () {
              setState(() {
                _isSearching = true;
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _searchFocusNode.requestFocus();
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            tooltip: AppLocalizations.of(context)!.actionsTooltip,
            onPressed: () => _showMoreActionsMenu(context),
          ),
        ],
      ),
    );
  }

  void _showMoreActionsMenu(BuildContext context) {
    final isMedia = _tabCtrl.index == 0;
    final String selectText;
    switch (_tabCtrl.index) {
      case 0:
        selectText = 'Select photos';
        break;
      case 1:
        selectText = 'Select files';
        break;
      case 2:
        selectText = 'Select links';
        break;
      default:
        selectText = 'Select voices';
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (BuildContext context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Khối chức năng chính
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.95),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      InkWell(
                        mouseCursor: WidgetStateMouseCursor.clickable,
                        onTap: () {
                          Navigator.pop(context);
                          setState(() {
                            _isSelectMode = true;
                            _selectedItemIds.clear();
                          });
                        },
                        borderRadius: BorderRadius.vertical(
                          top: const Radius.circular(14),
                          bottom: isMedia
                              ? Radius.zero
                              : const Radius.circular(14),
                        ),
                        child: Container(
                          width: double.infinity,
                          height: 54,
                          alignment: Alignment.center,
                          child: Text(
                            selectText,
                            style: const TextStyle(
                              color: Color(0xFF007AFF),
                              fontSize: 18,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                      if (isMedia) ...[
                        const Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: Color(0xFFC6C6C8),
                        ),
                        InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          onTap: () {
                            Navigator.pop(context);
                            setState(() {
                              _mediaGridCount = _mediaGridCount == 3 ? 4 : 3;
                            });
                            AppToast.show(
                              context,
                              AppLocalizations.of(
                                context,
                              )!.gridColumnsChanged(_mediaGridCount),
                            );
                          },
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(14),
                          ),
                          child: Container(
                            width: double.infinity,
                            height: 54,
                            alignment: Alignment.center,
                            child: const Text(
                              'Change layout',
                              style: TextStyle(
                                color: Color(0xFF007AFF),
                                fontSize: 18,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // Khối Cancel tách biệt phía dưới
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: InkWell(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: double.infinity,
                      height: 54,
                      alignment: Alignment.center,
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          color: Color(0xFF007AFF),
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _getSearchPlaceholder() {
    switch (_tabCtrl.index) {
      case 0:
        return 'Search media';
      case 1:
        return 'Search files';
      case 2:
        return 'Search files, links';
      case 3:
        return 'Search voices';
      default:
        return 'Search';
    }
  }

  // 2. TabBar 4 tab: Media | Files | Links | Voices
  Widget _buildTabBar(AppLocalizations l10n) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE4E6EB), width: 1)),
      ),
      child: TabBar(
        controller: _tabCtrl,
        labelColor: AppColors.brandBlue,
        unselectedLabelColor: const Color(0xFF757575),
        indicatorColor: AppColors.brandBlue,
        indicatorWeight: 2,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: const [
          Tab(text: 'Media'),
          Tab(text: 'Files'),
          Tab(text: 'Links'),
          Tab(text: 'Texts'),
          Tab(text: 'Voices'),
        ],
      ),
    );
  }

  void _showMobileSenderFilter() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return MobileSenderFilterSheet(
          conversationId: widget.conversationId,
          selectedSenderId: _selectedSenderId,
          onSelected: (senderId, senderName) {
            setState(() {
              _selectedSenderId = senderId;
              _selectedSenderName = senderName;
            });
            _applyFilters();
          },
        );
      },
    );
  }

  void _showFileTypeFilter() {
    showModalBottomSheet(
      context: context,
      // Bảy nhóm vượt chiều cao mặc định (9/16 màn hình) trên nhiều điện thoại,
      // làm mấy nhóm cuối bị cắt mà không có gì gợi ý là còn nữa.
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => MobileFileTypeSheet(
        selected: _fileType,
        onSelected: (type) {
          setState(() => _fileType = type);
          // Chỉ nạp lại tab Tệp: các tab khác không nhận tham số này nên tải
          // lại chúng chỉ tốn thêm bốn lượt gọi mạng không đổi kết quả.
          setState(_filesTab.reset);
          _loadMore(_filesTab, initial: true);
        },
      ),
    );
  }

  void _showMobileDateFilter() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return MobileDateFilterSheet(
          initialFrom: _filterFrom,
          initialTo: _filterTo,
          onSelected: (from, to) {
            setState(() {
              _filterFrom = from;
              _filterTo = to;
            });
            _applyFilters();
          },
        );
      },
    );
  }

  // 3. Filter chips phong cách di động
  Widget _buildFilterRow(AppLocalizations l10n) {
    final hasSender = _selectedSenderId != null;
    final hasDate = _filterFrom != null && _filterTo != null;

    final senderLabel = hasSender
        ? (_selectedSenderName ?? 'By sender')
        : 'By sender';
    final dateLabel = hasDate
        ? _formatRange(_filterFrom!, _filterTo!)
        : 'By time';

    final isMediaTab = _tabCtrl.index == _indexOf(StorageTab.media);
    final isFilesTab = _tabCtrl.index == _indexOf(StorageTab.files);

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Row(
        children: [
          if (widget.showSenderFilter)
            FilterChipMobile(
              label: senderLabel,
              selected: hasSender,
              icon: Icons.person_outline,
              onTap: _showMobileSenderFilter,
            ),
          if (isMediaTab) ...[
            if (widget.showSenderFilter) const SizedBox(width: 8),
            FilterChipMobile(
              label: 'Video',
              selected: _onlyVideos,
              icon: Icons.videocam_outlined,
              showArrow: false,
              onTap: () {
                setState(() {
                  _onlyVideos = !_onlyVideos;
                });
                _applyFilters();
              },
            ),
          ],
          // Chỉ tab Tệp mới có nhóm loại tệp; các tab khác không có gì để lọc.
          if (isFilesTab) ...[
            if (widget.showSenderFilter) const SizedBox(width: 8),
            FilterChipMobile(
              label: _fileType.label,
              selected: _fileType != FileTypeFilter.all,
              icon: _fileType.icon,
              onTap: _showFileTypeFilter,
            ),
          ],
          if (widget.showSenderFilter || isMediaTab || isFilesTab)
            const SizedBox(width: 8),
          FilterChipMobile(
            label: dateLabel,
            selected: hasDate,
            icon: Icons.access_time_outlined,
            onTap: _showMobileDateFilter,
          ),
        ],
      ),
    );
  }

  // Tab Media
  Widget _buildMediaTab(AppLocalizations l10n) {
    final filteredList = _filteredMedia;
    if (_mediaError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_mediaError))),
      );
    }
    if (filteredList.isEmpty && _mediaLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filteredList.isEmpty) {
      return StorageEmptySection(
        icon: Icons.photo_library_outlined,
        label: l10n.noMediaShared,
      );
    }
    final groups = groupByDay<MediaItem>(filteredList, (m) => m.createdAt);
    return CustomScrollView(
      controller: _mediaScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const DaySeparatorMobile(),
          Builder(
            builder: (context) {
              final groupItemIds = groups[gi].items
                  .map((m) => m.messageId)
                  .toList();
              final isSelectedAll = groupItemIds.every(
                (id) => _selectedItemIds.contains(id),
              );
              return SliverToBoxAdapter(
                child: DayHeaderMobile(
                  label: formatDayHeaderMobile(groups[gi].day, l10n),
                  isSelectMode: _isSelectMode,
                  isSelectedAll: isSelectedAll,
                  onSelectToggle: () {
                    setState(() {
                      if (isSelectedAll) {
                        for (final id in groupItemIds) {
                          _selectedItemIds.remove(id);
                        }
                      } else {
                        for (final id in groupItemIds) {
                          _selectedItemIds.add(id);
                        }
                      }
                    });
                  },
                ),
              );
            },
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _mediaGridCount,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              delegate: SliverChildBuilderDelegate((_, i) {
                final m = groups[gi].items[i];
                final isSelected = _selectedItemIds.contains(m.messageId);
                final thumb = MediaThumbMobile(
                  item: m,
                  isSelectMode: _isSelectMode,
                  isSelected: isSelected,
                  onTap: _isSelectMode
                      ? () => _toggleSelect(m.messageId)
                      : () => _openMedia(m, filteredList),
                  onLongPress: () => _activateSelectModeWith(m.messageId),
                  onSelectToggle: () => _toggleSelect(m.messageId),
                );
                if (_isSelectMode) return thumb;

                final myId = ref.watch(myUserIdProvider).valueOrNull;
                if (myId == null || m.isVideo) return thumb;
                return MediaThumbWithActions(
                  canRecall: m.senderId == myId,
                  onAction: (a) => handleMediaThumbAction(
                    context: context,
                    ref: ref,
                    action: a,
                    item: m,
                    peerId: widget.peerId,
                    myUserId: myId,
                  ),
                  child: thumb,
                );
              }, childCount: groups[gi].items.length),
            ),
          ),
        ],
        if (_mediaLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        // Footer thống kê số lượng tệp theo mốc thời gian giống Zalo Mobile
        SliverToBoxAdapter(
          child: FooterCountMobile(
            itemsCount: filteredList.length,
            items: filteredList.map((m) => m.createdAt).toList(),
          ),
        ),
      ],
    );
  }

  // Tab Files
  Widget _buildFilesTab(AppLocalizations l10n) {
    final filteredList = _filteredFiles;
    if (_filesError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_filesError))),
      );
    }
    if (filteredList.isEmpty && _filesLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filteredList.isEmpty) {
      // Rỗng vì lọc khác hẳn rỗng vì chưa có gì: nói đúng cái nào để người dùng
      // biết nên bỏ lọc hay nên gửi tệp.
      return StorageEmptySection(
        icon: _fileType.icon,
        label: _fileType == FileTypeFilter.all
            ? l10n.noFilesShared
            : l10n.noFilesCategoryMatch(_fileType.label),
      );
    }
    final groups = groupByDay<FileItem>(filteredList, (f) => f.createdAt);
    return CustomScrollView(
      controller: _filesScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const DaySeparatorMobile(),
          Builder(
            builder: (context) {
              final groupItemIds = groups[gi].items
                  .map((f) => f.messageId)
                  .toList();
              final isSelectedAll = groupItemIds.every(
                (id) => _selectedItemIds.contains(id),
              );
              return SliverToBoxAdapter(
                child: DayHeaderMobile(
                  label: formatDayHeaderMobile(groups[gi].day, l10n),
                  isSelectMode: _isSelectMode,
                  isSelectedAll: isSelectedAll,
                  onSelectToggle: () {
                    setState(() {
                      if (isSelectedAll) {
                        for (final id in groupItemIds) {
                          _selectedItemIds.remove(id);
                        }
                      } else {
                        for (final id in groupItemIds) {
                          _selectedItemIds.add(id);
                        }
                      }
                    });
                  },
                ),
              );
            },
          ),
          SliverToBoxAdapter(
            child: FileListPreview(
              items: groups[gi].items,
              onTap: _openFile,
              maxItems: null,
              isSelectMode: _isSelectMode,
              selectedItemIds: _selectedItemIds,
              onSelectToggle: _toggleSelect,
              onLongPress: _activateSelectModeWith,
            ),
          ),
        ],
        if (_filesLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        SliverToBoxAdapter(
          child: FooterCountMobile(
            itemsCount: filteredList.length,
            items: filteredList.map((f) => f.createdAt).toList(),
          ),
        ),
      ],
    );
  }

  // Tab Links
  Widget _buildLinksTab(AppLocalizations l10n) {
    final filteredList = _filteredLinks;
    if (_linksError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_linksError))),
      );
    }
    if (filteredList.isEmpty && _linksLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filteredList.isEmpty) {
      return StorageEmptySection(
        icon: Icons.link_outlined,
        label: l10n.noLinksShared,
      );
    }
    final groups = groupByDay<LinkItem>(filteredList, (l) => l.createdAt);
    return CustomScrollView(
      controller: _linksScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const DaySeparatorMobile(),
          Builder(
            builder: (context) {
              final groupItemIds = groups[gi].items
                  .map((l) => l.messageId)
                  .toList();
              final isSelectedAll = groupItemIds.every(
                (id) => _selectedItemIds.contains(id),
              );
              return SliverToBoxAdapter(
                child: DayHeaderMobile(
                  label: formatDayHeaderMobile(groups[gi].day, l10n),
                  isSelectMode: _isSelectMode,
                  isSelectedAll: isSelectedAll,
                  onSelectToggle: () {
                    setState(() {
                      if (isSelectedAll) {
                        for (final id in groupItemIds) {
                          _selectedItemIds.remove(id);
                        }
                      } else {
                        for (final id in groupItemIds) {
                          _selectedItemIds.add(id);
                        }
                      }
                    });
                  },
                ),
              );
            },
          ),
          SliverToBoxAdapter(
            child: LinkListPreview(
              items: groups[gi].items,
              onTap: _openLink,
              maxItems: null,
              isSelectMode: _isSelectMode,
              selectedItemIds: _selectedItemIds,
              onSelectToggle: _toggleSelect,
              onLongPress: _activateSelectModeWith,
            ),
          ),
        ],
        if (_linksLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        SliverToBoxAdapter(
          child: FooterCountMobile(
            itemsCount: filteredList.length,
            items: filteredList.map((l) => l.createdAt).toList(),
          ),
        ),
      ],
    );
  }

  /// Feature 030 (FR-018) — Tab "Văn bản": tin chữ thuần, không kèm tệp.
  ///
  /// Bản mobile trước đây không có tab này, nên mở `/info/texts` từ điện thoại
  /// rơi về tab Ảnh mà không báo gì.
  Widget _buildTextsTab(AppLocalizations l10n) {
    final filteredList = _filteredTexts;
    if (_textsError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_textsError))),
      );
    }
    if (filteredList.isEmpty && _textsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filteredList.isEmpty) {
      return StorageEmptySection(
        icon: Icons.notes_outlined,
        label: l10n.noTextsShared,
      );
    }
    final groups = groupByDay<TextItem>(filteredList, (t) => t.createdAt);
    return CustomScrollView(
      controller: _textsScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const DaySeparatorMobile(),
          SliverToBoxAdapter(
            child: DayHeaderMobile(
              label: formatDayHeaderMobile(groups[gi].day, l10n),
              isSelectMode: false,
              isSelectedAll: false,
              onSelectToggle: () {},
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = groups[gi].items[index];
              return ListTile(
                onTap: () => _jumpToMessage(item.messageId),
                title: Text(
                  item.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: Text(
                  formatDayHeaderMobile(item.createdAt.toLocal(), l10n),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              );
            }, childCount: groups[gi].items.length),
          ),
        ],
        if (_textsLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        SliverToBoxAdapter(
          child: FooterCountMobile(
            itemsCount: filteredList.length,
            items: filteredList.map((t) => t.createdAt).toList(),
          ),
        ),
      ],
    );
  }

  /// Mở tin gốc của một mục trong kho. Ở chế độ nhúng, [MobileStoragePanel.onBack]
  /// là thứ đưa màn cha về dòng thời gian — không điều hướng route lần nữa.
  void _jumpToMessage(String messageId) {
    ref.read(highlightedMessageIdProvider.notifier).state = MessageHighlight(
      messageId: messageId,
      peerId: widget.peerId,
    );
    widget.onBack?.call();
    if (!widget.embedded && mounted) context.go('/chat/${widget.peerId}');
  }

  // Tab Voices (Tin nhắn thoại) - Trạng thái động với trình phát âm thanh
  Widget _buildVoicesTab(AppLocalizations l10n) {
    final filteredList = _filteredVoices;
    if (_voicesError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_voicesError))),
      );
    }
    if (filteredList.isEmpty && _voicesLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (filteredList.isEmpty) {
      return StorageEmptySection(
        icon: Icons.mic_none_outlined,
        label: l10n.noVoicesShared,
      );
    }
    final groups = groupByDay<VoiceItem>(filteredList, (v) => v.createdAt);
    return CustomScrollView(
      controller: _voicesScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const DaySeparatorMobile(),
          Builder(
            builder: (context) {
              final groupItemIds = groups[gi].items
                  .map((v) => v.messageId)
                  .toList();
              final isSelectedAll = groupItemIds.every(
                (id) => _selectedItemIds.contains(id),
              );
              return SliverToBoxAdapter(
                child: DayHeaderMobile(
                  label: formatDayHeaderMobile(groups[gi].day, l10n),
                  isSelectMode: _isSelectMode,
                  isSelectedAll: isSelectedAll,
                  onSelectToggle: () {
                    setState(() {
                      if (isSelectedAll) {
                        for (final id in groupItemIds) {
                          _selectedItemIds.remove(id);
                        }
                      } else {
                        for (final id in groupItemIds) {
                          _selectedItemIds.add(id);
                        }
                      }
                    });
                  },
                ),
              );
            },
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = groups[gi].items[index];
              return StorageVoiceListTile(
                item: item,
                conversationId: widget.conversationId,
                peerId: widget.peerId,
                isSelectMode: _isSelectMode,
                isSelected: _selectedItemIds.contains(item.messageId),
                onSelectToggle: () => _toggleSelect(item.messageId),
                onLongPress: () => _activateSelectModeWith(item.messageId),
              );
            }, childCount: groups[gi].items.length),
          ),
        ],
        if (_voicesLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        SliverToBoxAdapter(
          child: FooterCountMobile(
            itemsCount: filteredList.length,
            items: filteredList.map((v) => v.createdAt).toList(),
          ),
        ),
      ],
    );
  }
}

String _formatRange(DateTime from, DateTime to) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(from.day)}/${two(from.month)} - ${two(to.day)}/${two(to.month)}';
}

/// Gom state phân trang + cuộn của một tab kho lưu trữ (ảnh/file/link/voice),
/// kèm hàm [fetch] tải trang kế tiếp để cả 4 tab dùng chung `_loadMore`.
class _StorageTab<T> {
  _StorageTab({required this.fetch});

  /// Tải một trang; [before] là con trỏ phân trang (null = trang đầu).
  final Future<sm.Page<T>> Function({DateTime? before}) fetch;

  final List<T> items = [];
  final ScrollController scroll = ScrollController();
  DateTime? before;
  bool loading = false;
  bool hasMore = true;
  Object? error;

  /// Đưa về trạng thái trang đầu (giữ fetch/scroll) trước khi reload theo filter.
  void reset() {
    items.clear();
    before = null;
    hasMore = true;
    error = null;
  }

  void dispose() => scroll.dispose();
}
