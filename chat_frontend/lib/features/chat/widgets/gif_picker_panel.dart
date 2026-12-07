import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/gif_repository.dart';
import '../../../data/models/gif_item.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Tab GIF: ô tìm kiếm + lưới GIF, nạp thêm khi cuộn tới đáy.
///
/// Ô tìm kiếm trống thì hiện GIF thịnh hành. Mỗi lần gõ chờ
/// [_searchDebounce] rồi mới gọi mạng — người dùng gõ liên tục không tạo ra một
/// chuỗi request thừa.
class GifPickerPanel extends ConsumerStatefulWidget {
  const GifPickerPanel({super.key, required this.onPickGif});

  /// Gọi khi người dùng chọn một GIF. Việc tải về và gửi do màn chat lo.
  final ValueChanged<GifItem> onPickGif;

  @override
  ConsumerState<GifPickerPanel> createState() => _GifPickerPanelState();
}

class _GifPickerPanelState extends ConsumerState<GifPickerPanel> {
  static const Duration _searchDebounce = Duration(milliseconds: 350);

  /// Còn cách đáy bao nhiêu pixel thì bắt đầu nạp trang sau.
  static const double _loadMoreThreshold = 300;

  /// Số cột của lưới GIF. Cũng là số ô loading chèn thêm khi nạp trang sau —
  /// đủ lấp trọn một hàng nên lưới không bị so le lúc đang tải.
  static const int _gridColumnCount = 3;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  Timer? _debounce;
  String _query = '';
  List<GifItem> _items = const [];
  int _page = 1;
  bool _hasNext = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    _scrollCtrl.addListener(_onScroll);
    _loadFirstPage();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final next = _searchCtrl.text.trim();
    if (next == _query) return;
    _debounce?.cancel();
    _debounce = Timer(_searchDebounce, () {
      _query = next;
      _loadFirstPage();
    });
  }

  void _onScroll() {
    if (!_hasNext || _loadingMore || _loading) return;
    final position = _scrollCtrl.position;
    if (position.pixels >= position.maxScrollExtent - _loadMoreThreshold) {
      _loadNextPage();
    }
  }

  Future<void> _loadFirstPage() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _fetchPage(1);
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _page = page.page;
        _hasNext = page.hasNext;
        _loading = false;
      });
      // Lưới ngắn hơn khung thì sự kiện cuộn không bao giờ chạy — chủ động nạp
      // thêm để tab không đứng yên với vài ô lẻ.
      _fillViewportIfNeeded();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _describeError(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadNextPage() async {
    setState(() => _loadingMore = true);
    try {
      final page = await _fetchPage(_page + 1);
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...page.items];
        _page = page.page;
        _hasNext = page.hasNext;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Lỗi khi nạp thêm không xoá kết quả đang xem; dừng nạp là đủ.
      setState(() {
        _loadingMore = false;
        _hasNext = false;
      });
    }
  }

  Future<GifPage> _fetchPage(int page) {
    final repo = ref.read(gifRepositoryProvider);
    return _query.isEmpty
        ? repo.trending(page: page)
        : repo.search(_query, page: page);
  }

  void _fillViewportIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasNext || _loadingMore) return;
      if (!_scrollCtrl.hasClients) return;
      if (_scrollCtrl.position.maxScrollExtent <= 0) {
        _loadNextPage();
      }
    });
  }

  static String _describeError(Object error) {
    final text = error.toString();
    return text.contains('GIF_DISABLED')
        ? currentL10n().gifDisabled
        : currentL10n().gifLoadFailed;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildSearchField(),
        Expanded(child: _buildBody()),
        _buildAttribution(),
      ],
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.paneAltBg,
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            const Icon(Icons.search, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: const TextStyle(fontSize: 13.5),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context)!.searchGifHint,
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            if (_searchCtrl.text.isNotEmpty)
              InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: () => _searchCtrl.clear(),
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(
                    Icons.close,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_error != null) {
      return _buildMessage(_error!, showRetry: true);
    }
    if (_items.isEmpty) {
      return _buildMessage(
        _query.isEmpty
            ? AppLocalizations.of(context)!.noGifs
            : AppLocalizations.of(context)!.noMatchingGifs,
      );
    }
    return _buildGrid();
  }

  Widget _buildMessage(String message, {bool showRetry = false}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          if (showRetry) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _loadFirstPage,
              child: Text(AppLocalizations.of(context)!.retry),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGrid() {
    return GridView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _gridColumnCount,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.4,
      ),
      itemCount: _items.length + (_loadingMore ? _gridColumnCount : 0),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return _GifTile(
          item: _items[index],
          onTap: () => widget.onPickGif(_items[index]),
        );
      },
    );
  }

  /// Điều kiện dùng API của KLIPY yêu cầu ghi nhận nguồn ngay trên giao diện.
  Widget _buildAttribution() {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Text(
        AppLocalizations.of(context)!.gifByKlipy,
        style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
    );
  }
}

class _GifTile extends StatelessWidget {
  const _GifTile({required this.item, required this.onTap});

  /// Trần kích thước giải mã. Ô lưới chỉ rộng ~170dp; GIF động giữ nhiều khung
  /// hình trong bộ nhớ nên giải mã đúng cỡ hiển thị thay vì cỡ gốc là khác biệt
  /// lớn khi cuộn qua vài chục ảnh trên máy yếu.
  static const int _decodeWidth = 360;

  final GifItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: item.title.isEmpty
          ? AppLocalizations.of(context)!.gifImage
          : AppLocalizations.of(context)!.gifImageTitled(item.title),
      button: true,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: CachedNetworkImage(
            imageUrl: item.previewUrl,
            fit: BoxFit.cover,
            memCacheWidth: _decodeWidth,
            placeholder: (_, _) => Container(color: AppColors.paneAltBg),
            errorWidget: (_, _, _) => Container(
              color: AppColors.paneAltBg,
              child: const Icon(
                Icons.broken_image_outlined,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
