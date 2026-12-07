import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../my_documents/temporary_badge.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/media_repository.dart';
import '../../../data/models/shared_item.dart';
import '../../../services/auth_storage.dart';
import '../../global_search/widgets/global_search_date_dropdown.dart';
import '../state/sender_profiles_state.dart';
import '../widgets/video_poster.dart';
import 'conversation_info_state.dart';
import 'media_item_viewer.dart';
import 'media_thumb_action_handler.dart';
import 'widgets/file_list_preview.dart';
import 'widgets/link_list_preview.dart';
import 'widgets/media_thumb_actions.dart';
import 'widgets/media_thumb_image.dart';
import 'widgets/storage_sender_dropdown.dart';
import 'widgets/mobile_storage_panel.dart';
import '../../../core/errors/user_facing_error.dart';

/// Panel "Kho lưu trữ" — render BÊN TRONG cột thứ 4 (Info Panel),
/// KHÔNG phải route fullscreen. Khi user bấm "Xem tất cả" trong panel info,
/// [infoPanelViewProvider] chuyển sang storage view → chat_shell render
/// widget này thay vì [ConversationInfoPanel].
///
/// Đặc điểm:
/// - Không Scaffold (đã ở trong khung panel của cột 4 — width = ChatPanesLayout.sidePanelWidth).
/// - Header nội bộ với nút back (← quay về Info), tiêu đề, nút "Chọn" (stub).
/// - 3 tab: Ảnh/Video · Files · Links. Tab cuối cùng người dùng chọn được
///   giữ bởi `initialTab` truyền từ panel info.
/// - **Cả 3 tab đều group theo ngày** với header "Ngày D Tháng M" + dải
///   separator paneAltBg giữa các nhóm (bám sát ảnh Zalo).
class StoragePanel extends ConsumerStatefulWidget {
  const StoragePanel({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.initialTab,
    this.onBack,
  });

  final String conversationId;

  /// Peer id của DM hiện tại. Cần để derive channel hide-for-me và navigate
  /// "Xem tin nhắn gốc" về đúng khung chat.
  final String peerId;

  final StorageTab initialTab;

  /// Override hành vi nút back. Null = set [infoPanelViewProvider] về
  /// [InfoPanelView.info] (wide-layout panel). Mobile wrapper truyền callback
  /// pop route.
  final VoidCallback? onBack;

  @override
  ConsumerState<StoragePanel> createState() => _StoragePanelState();
}

enum StorageTab { media, files, links, texts }

/// Wrapper cho mobile (route fullscreen). Wide-layout dùng [StoragePanel]
/// trực tiếp trong cột 4. Mobile cần Scaffold + onBack pop route.
class StorageScreen extends StatelessWidget {
  const StorageScreen({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.initialTab,
  });

  final String conversationId;
  final String peerId;
  final StorageTab initialTab;

  @override
  Widget build(BuildContext context) {
    final paddingTop = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F5F7),
      body: Column(
        children: [
          Container(color: AppColors.brandBlue, height: paddingTop),
          Expanded(
            child: MobileStoragePanel(
              conversationId: conversationId,
              peerId: peerId,
              initialTab: initialTab,
              onBack: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoragePanelState extends ConsumerState<StoragePanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  final List<MediaItem> _media = [];
  final List<FileItem> _files = [];
  final List<LinkItem> _links = [];

  /// Feature 030 — Tab "Văn bản": tin chữ thuần, không kèm link.
  final List<TextItem> _texts = [];
  final ScrollController _textsScroll = ScrollController();
  bool _textsLoading = false;
  bool _textsHasMore = true;
  DateTime? _textsBefore;
  Object? _textsError;

  DateTime? _mediaBefore, _filesBefore, _linksBefore;
  bool _mediaLoading = false, _filesLoading = false, _linksLoading = false;
  bool _mediaHasMore = true, _filesHasMore = true, _linksHasMore = true;
  Object? _mediaError, _filesError, _linksError;

  final _mediaScroll = ScrollController();
  final _filesScroll = ScrollController();
  final _linksScroll = ScrollController();

  static const int _pageSize = 30;

  // State bộ lọc
  String? _selectedSenderId;
  String? _selectedSenderName;
  DateTime? _filterFrom;
  DateTime? _filterTo;

  // Lớp định vị cửa sổ nổi Overlay
  final _senderLink = LayerLink();
  final _dateLink = LayerLink();
  OverlayEntry? _senderOverlay;
  OverlayEntry? _dateOverlay;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.index,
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

    if (cachedMedia.isNotEmpty) _media.addAll(cachedMedia);
    if (cachedFiles.isNotEmpty) _files.addAll(cachedFiles);
    if (cachedLinks.isNotEmpty) _links.addAll(cachedLinks);

    _mediaScroll.addListener(() => _onScroll(_mediaScroll, _loadMoreMedia));
    _filesScroll.addListener(() => _onScroll(_filesScroll, _loadMoreFiles));
    _linksScroll.addListener(() => _onScroll(_linksScroll, _loadMoreLinks));
    _loadMoreMedia(initial: true);
    _loadMoreFiles(initial: true);
    _loadMoreLinks(initial: true);
    _textsScroll.addListener(() => _onScroll(_textsScroll, _loadMoreTexts));
    _loadMoreTexts(initial: true);
  }

  @override
  void dispose() {
    _senderOverlay?.remove();
    _senderOverlay = null;
    _dateOverlay?.remove();
    _dateOverlay = null;
    _tabCtrl.dispose();
    _mediaScroll.dispose();
    _filesScroll.dispose();
    _linksScroll.dispose();
    _textsScroll.dispose();
    super.dispose();
  }

  void _closeSender() {
    _senderOverlay?.remove();
    _senderOverlay = null;
    if (mounted) setState(() {});
  }

  void _closeDate() {
    _dateOverlay?.remove();
    _dateOverlay = null;
    if (mounted) setState(() {});
  }

  void _toggleSender() {
    if (_senderOverlay != null) {
      _closeSender();
    } else {
      _closeDate();
      _senderOverlay = OverlayEntry(
        builder: (_) => StorageSenderDropdown(
          layerLink: _senderLink,
          conversationId: widget.conversationId,
          selectedSenderId: _selectedSenderId,
          onSelected: (result) {
            setState(() {
              if (result.isCleared) {
                _selectedSenderId = null;
                _selectedSenderName = null;
              } else {
                _selectedSenderId = result.senderId;
                _selectedSenderName = result.senderDisplayName;
              }
            });
            _applyFilters();
            _closeSender();
          },
          onClose: _closeSender,
        ),
      );
      Overlay.of(context).insert(_senderOverlay!);
      setState(() {});
    }
  }

  void _toggleDate() {
    if (_dateOverlay != null) {
      _closeDate();
    } else {
      _closeSender();
      _dateOverlay = OverlayEntry(
        builder: (_) => GlobalSearchDateDropdown(
          layerLink: _dateLink,
          initialFrom: _filterFrom,
          initialTo: _filterTo,
          onConfirm: (result) {
            setState(() {
              if (result.isCleared) {
                _filterFrom = null;
                _filterTo = null;
              } else {
                _filterFrom = result.from;
                _filterTo = result.to;
              }
            });
            _applyFilters();
            _closeDate();
          },
          onClose: _closeDate,
        ),
      );
      Overlay.of(context).insert(_dateOverlay!);
      setState(() {});
    }
  }

  void _applyFilters() {
    setState(() {
      _media.clear();
      _mediaBefore = null;
      _mediaHasMore = true;
      _mediaError = null;

      _files.clear();
      _filesBefore = null;
      _filesHasMore = true;
      _filesError = null;

      _links.clear();
      _linksBefore = null;
      _linksHasMore = true;
      _linksError = null;
    });

    _loadMoreMedia(initial: true);
    _loadMoreFiles(initial: true);
    _loadMoreLinks(initial: true);
    _loadMoreTexts(initial: true);
  }

  void _onScroll(ScrollController c, VoidCallback loadMore) {
    if (c.position.pixels >= c.position.maxScrollExtent - 200) loadMore();
  }

  Future<void> _loadMoreMedia({bool initial = false}) async {
    if (_mediaLoading || (!_mediaHasMore && !initial)) return;
    setState(() => _mediaLoading = true);
    try {
      final page = await ref
          .read(mediaRepositoryProvider)
          .listConversationMedia(
            widget.conversationId,
            type: 'both',
            limit: _pageSize,
            before: _mediaBefore,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          );
      if (!mounted) return;
      setState(() {
        if (initial) _media.clear();
        _media.addAll(page.items);
        _mediaBefore = page.nextBefore;
        _mediaHasMore = page.nextBefore != null;
      });
    } catch (e) {
      if (mounted) setState(() => _mediaError = e);
    } finally {
      if (mounted) setState(() => _mediaLoading = false);
    }
  }

  Future<void> _loadMoreFiles({bool initial = false}) async {
    if (_filesLoading || (!_filesHasMore && !initial)) return;
    setState(() => _filesLoading = true);
    try {
      final page = await ref
          .read(mediaRepositoryProvider)
          .listConversationFiles(
            widget.conversationId,
            limit: _pageSize,
            before: _filesBefore,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          );
      if (!mounted) return;
      setState(() {
        if (initial) _files.clear();
        _files.addAll(page.items);
        _filesBefore = page.nextBefore;
        _filesHasMore = page.nextBefore != null;
      });
    } catch (e) {
      if (mounted) setState(() => _filesError = e);
    } finally {
      if (mounted) setState(() => _filesLoading = false);
    }
  }

  Future<void> _loadMoreLinks({bool initial = false}) async {
    if (_linksLoading || (!_linksHasMore && !initial)) return;
    setState(() => _linksLoading = true);
    try {
      final page = await ref
          .read(mediaRepositoryProvider)
          .listConversationLinks(
            widget.conversationId,
            limit: _pageSize,
            before: _linksBefore,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          );
      if (!mounted) return;
      setState(() {
        if (initial) _links.clear();
        _links.addAll(page.items);
        _linksBefore = page.nextBefore;
        _linksHasMore = page.nextBefore != null;
      });
    } catch (e) {
      if (mounted) setState(() => _linksError = e);
    } finally {
      if (mounted) setState(() => _linksLoading = false);
    }
  }

  Future<void> _loadMoreTexts({bool initial = false}) async {
    if (_textsLoading || (!_textsHasMore && !initial)) return;
    setState(() => _textsLoading = true);
    try {
      final page = await ref
          .read(mediaRepositoryProvider)
          .listConversationTexts(
            widget.conversationId,
            limit: _pageSize,
            before: _textsBefore,
            senderId: _selectedSenderId,
            from: _filterFrom,
            to: _filterTo,
          );
      if (!mounted) return;
      setState(() {
        if (initial) _texts.clear();
        _texts.addAll(page.items);
        _textsBefore = page.nextBefore;
        _textsHasMore = page.nextBefore != null;
      });
    } catch (e) {
      if (mounted) setState(() => _textsError = e);
    } finally {
      if (mounted) setState(() => _textsLoading = false);
    }
  }

  // ─── Actions ──────────────────────────────────────────────────────────

  void _stub(String label) {
    final l10n = AppLocalizations.of(context)!;
    AppToast.show(context, l10n.featureUnderDevelopment(label));
  }

  void _backToInfo() {
    final cb = widget.onBack;
    if (cb != null) {
      cb();
    } else {
      ref.read(infoPanelViewProvider.notifier).state = InfoPanelView.info;
    }
  }

  void _openMedia(MediaItem tapped) {
    openMediaItemViewer(
      context,
      items: _media,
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

  // ─── Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Nạp sẵn hồ sơ người gửi để lúc mở ảnh fullscreen đã có tên + avatar
    // (API kho lưu trữ chỉ trả senderId).
    ref.watch(senderProfilesProvider(widget.conversationId));

    final hasSender = _selectedSenderId != null;
    final hasDate = _filterFrom != null && _filterTo != null;

    final senderLabel = hasSender
        ? (_selectedSenderName ?? l10n.filterBySender)
        : l10n.filterBySender;
    final dateLabel = hasDate
        ? _formatRange(_filterFrom!, _filterTo!)
        : l10n.filterByDate;

    // Material ancestor riêng để IconButton/TextButton/Tooltip dùng đúng
    // theme + tránh leak Material của Scaffold root xa phía trên (giảm khả
    // năng MouseRegion conflict gây assertion `mouse_tracker.dart:199`).
    return Material(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _Header(onBack: _backToInfo, onChoose: () => _stub(l10n.select)),
          _TabBar(controller: _tabCtrl),
          _FilterRow(
            senderLink: _senderLink,
            dateLink: _dateLink,
            senderLabel: senderLabel,
            dateLabel: dateLabel,
            senderSelected: hasSender || _senderOverlay != null,
            dateSelected: hasDate || _dateOverlay != null,
            onSender: _toggleSender,
            onDate: _toggleDate,
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildMediaTab(l10n),
                _buildFilesTab(l10n),
                _buildLinksTab(l10n),
                _buildTextsTab(l10n),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Feature 030 (FR-018) — Tab "Văn bản" có trạng thái rỗng riêng, nói rõ
  /// chưa có nội dung thuộc loại này thay vì để màn trắng.
  Widget _buildTextsTab(AppLocalizations l10n) {
    if (_textsError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_textsError))),
      );
    }
    if (_texts.isEmpty && _textsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_texts.isEmpty) {
      return Center(child: Text(l10n.noTextsShared));
    }
    return ListView.separated(
      controller: _textsScroll,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _texts.length,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, color: AppColors.divider),
      itemBuilder: (context, index) {
        final item = _texts[index];
        return ListTile(
          title: Text(
            item.text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14),
          ),
          subtitle: Text(
            _formatDayHeader(item.createdAt.toLocal(), l10n),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        );
      },
    );
  }

  Widget _buildMediaTab(AppLocalizations l10n) {
    if (_mediaError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_mediaError))),
      );
    }
    if (_media.isEmpty && _mediaLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_media.isEmpty) {
      return Center(child: Text(l10n.noPhotosOrVideos));
    }
    final groups = _groupByDay<MediaItem>(_media, (m) => m.createdAt);
    return CustomScrollView(
      controller: _mediaScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const _DaySeparator(),
          SliverToBoxAdapter(
            child: _DayHeader(label: _formatDayHeader(groups[gi].day, l10n)),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              delegate: SliverChildBuilderDelegate((_, i) {
                final m = groups[gi].items[i];
                final thumb = _MediaThumb(item: m, onTap: () => _openMedia(m));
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
      ],
    );
  }

  Widget _buildFilesTab(AppLocalizations l10n) {
    if (_filesError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_filesError))),
      );
    }
    if (_files.isEmpty && _filesLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_files.isEmpty) {
      return Center(child: Text(l10n.noFiles));
    }
    final groups = _groupByDay<FileItem>(_files, (f) => f.createdAt);
    return CustomScrollView(
      controller: _filesScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const _DaySeparator(),
          SliverToBoxAdapter(
            child: _DayHeader(label: _formatDayHeader(groups[gi].day, l10n)),
          ),
          SliverToBoxAdapter(
            child: FileListPreview(
              items: groups[gi].items,
              onTap: _openFile,
              maxItems: null,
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
      ],
    );
  }

  Widget _buildLinksTab(AppLocalizations l10n) {
    if (_linksError != null) {
      return Center(
        child: Text(l10n.errorWithMessage(friendlyErrorMessage(_linksError))),
      );
    }
    if (_links.isEmpty && _linksLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_links.isEmpty) {
      return Center(child: Text(l10n.noLinks));
    }
    final groups = _groupByDay<LinkItem>(_links, (l) => l.createdAt);
    return CustomScrollView(
      controller: _linksScroll,
      slivers: [
        for (int gi = 0; gi < groups.length; gi++) ...[
          if (gi > 0) const _DaySeparator(),
          SliverToBoxAdapter(
            child: _DayHeader(label: _formatDayHeader(groups[gi].day, l10n)),
          ),
          SliverToBoxAdapter(
            child: LinkListPreview(
              items: groups[gi].items,
              onTap: _openLink,
              maxItems: null,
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
      ],
    );
  }
}

// ─── Helpers: group theo ngày + format ──────────────────────────────────

class _DayGroup<T> {
  _DayGroup(this.day, this.items);
  final DateTime day;
  final List<T> items;
}

/// Group items theo year-month-day. Đầu vào đã sort `createdAt` desc bởi
/// backend (tin mới ở đầu). Giữ nguyên thứ tự — group ngày mới ở trên.
List<_DayGroup<T>> _groupByDay<T>(List<T> items, DateTime Function(T) tsOf) {
  final groups = <_DayGroup<T>>[];
  DateTime? currentKey;
  for (final it in items) {
    final ts = tsOf(it).toLocal();
    final key = DateTime(ts.year, ts.month, ts.day);
    if (currentKey == null || currentKey != key) {
      groups.add(_DayGroup<T>(key, [it]));
      currentKey = key;
    } else {
      groups.last.items.add(it);
    }
  }
  return groups;
}

String _formatDayHeader(DateTime day, AppLocalizations l10n) {
  final now = DateTime.now();
  final base = l10n.dateGroupHeader(day.day, day.month);
  return day.year == now.year ? base : '$base, ${day.year}';
}

// ─── Sub-widgets ────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.onBack, required this.onChoose});

  final VoidCallback onBack;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      height: 56,
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.back,
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
          ),
          Expanded(
            child: Text(
              l10n.storageArchive,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: onChoose,
            child: Text(
              l10n.select,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.controller});

  final TabController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: TabBar(
        controller: controller,
        labelPadding: EdgeInsets.zero,
        labelColor: AppColors.brandBlue,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.brandBlue,
        indicatorWeight: 2,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
        ),
        tabs: [
          Tab(text: l10n.mediaPhotosVideos),
          Tab(text: l10n.mediaFiles),
          Tab(text: l10n.mediaLinks),
          Tab(text: AppLocalizations.of(context)!.tabTexts),
        ],
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.senderLink,
    required this.dateLink,
    required this.senderLabel,
    required this.dateLabel,
    required this.senderSelected,
    required this.dateSelected,
    required this.onSender,
    required this.onDate,
  });

  final LayerLink senderLink;
  final LayerLink dateLink;
  final String senderLabel;
  final String dateLabel;
  final bool senderSelected;
  final bool dateSelected;
  final VoidCallback onSender;
  final VoidCallback onDate;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: CompositedTransformTarget(
              link: senderLink,
              child: _FilterChip(
                label: senderLabel,
                selected: senderSelected,
                onTap: onSender,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: CompositedTransformTarget(
              link: dateLink,
              child: _FilterChip(
                label: dateLabel,
                selected: dateSelected,
                onTap: onDate,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.brandBlueSoft : AppColors.paneAltBg;
    final border = selected ? AppColors.brandBlue : AppColors.divider;
    final fg = selected ? AppColors.brandBlue : AppColors.textPrimary;
    final iconColor = selected ? AppColors.brandBlue : AppColors.textSecondary;

    // GestureDetector thay InkWell — không tạo hiệu ứng hover kèm callback,
    // giảm rủi ro xung đột mouse_tracker khi view swap. MouseRegion ở đây chỉ
    // khai báo hình con trỏ (không onEnter/onExit) nên không dựng lại cây.
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: fg,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down, size: 18, color: iconColor),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatRange(DateTime from, DateTime to) {
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final sameYear = from.year == to.year && to.year == now.year;
  String fmt(DateTime d) => sameYear
      ? '${two(d.day)}/${two(d.month)}'
      : '${two(d.day)}/${two(d.month)}/${(d.year % 100).toString().padLeft(2, '0')}';
  return '${fmt(from)} - ${fmt(to)}';
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator();

  @override
  Widget build(BuildContext context) {
    return const SliverToBoxAdapter(
      child: SizedBox(height: 8, child: ColoredBox(color: AppColors.paneAltBg)),
    );
  }
}

class _MediaThumb extends StatelessWidget {
  const _MediaThumb({required this.item, this.onTap});

  final MediaItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.isVideo)
                  VideoPoster(url: item.url)
                else
                  MediaThumbImage(
                    item: item,
                    placeholder: Container(color: AppColors.paneAltBg),
                    errorWidget: Container(
                      color: AppColors.paneAltBg,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                if (item.isVideo)
                  const Center(
                    child: Icon(
                      Icons.play_circle_filled,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                // Feature 031 (FR-012) — Ô ảnh/video trong kho đang ở diện lưu
                // tạm: nhãn góc dưới cho biết còn bao lâu trước khi tự xoá.
                if (item.isTemporary)
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: TemporaryBadge(
                      expiresAt: item.expiresAt,
                      compact: true,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
