import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/gif_repository.dart';
import '../../../data/models/gif_item.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Dải GIF một hàng nằm sát trên ô soạn, phục vụ chế độ gõ lệnh `@GIF`.
///
/// Khác [GifPickerPanel] — lưới nằm trong bảng chọn nên bàn phím phải đóng —
/// dải này chỉ cao bằng một hàng ảnh, bàn phím giữ nguyên và người dùng gõ tới
/// đâu kết quả đổi tới đó. [query] là phần gõ sau `@GIF`, do composer truyền
/// vào; rỗng thì hiện GIF thịnh hành.
class GifInlineBar extends ConsumerStatefulWidget {
  const GifInlineBar({
    super.key,
    required this.query,
    required this.onPickGif,
    required this.onPickKeyword,
  });

  final String query;

  /// Gọi khi chạm một GIF. Việc tải về và gửi do màn chat lo.
  final ValueChanged<GifItem> onPickGif;

  /// Chạm một từ khoá gợi ý — composer ghi từ khoá đó vào ô soạn.
  final ValueChanged<String> onPickKeyword;

  @override
  ConsumerState<GifInlineBar> createState() => _GifInlineBarState();
}

class _GifInlineBarState extends ConsumerState<GifInlineBar> {
  /// Từ khoá gợi ý cho người chưa biết gõ gì — tiếng Việt đời thường, hiển thị
  /// viết hoa cho dễ quét mắt.
  static List<String> get _keywordSuggestions =>
      currentL10n().gifKeywordSuggestions.split(',');

  static const Duration _searchDebounce = Duration(milliseconds: 350);

  /// Còn cách mép phải bao nhiêu pixel thì nạp trang sau.
  static const double _loadMoreThreshold = 240;

  static const double _stripHeight = 88;
  static const double _tileMinWidth = 72;
  static const double _tileMaxWidth = 160;

  final ScrollController _scrollCtrl = ScrollController();

  Timer? _debounce;
  String _loadedQuery = '';
  List<GifItem> _items = const [];
  int _page = 1;
  bool _hasNext = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _loadedQuery = widget.query;
    _loadFirstPage();
  }

  @override
  void didUpdateWidget(GifInlineBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query == oldWidget.query) return;
    // Gõ liên tục thì chỉ trang cuối cùng mới đáng gọi mạng.
    _debounce?.cancel();
    _debounce = Timer(_searchDebounce, () {
      if (!mounted || widget.query == _loadedQuery) return;
      _loadedQuery = widget.query;
      _loadFirstPage();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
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
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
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
    return _loadedQuery.isEmpty
        ? repo.trending(page: page)
        : repo.search(_loadedQuery, page: page);
  }

  static String _describeError(Object error) {
    final text = error.toString();
    return text.contains('GIF_DISABLED')
        ? currentL10n().gifDisabled
        : currentL10n().gifLoadFailed;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: _stripHeight, child: _buildStrip()),
          _buildKeywordRow(),
        ],
      ),
    );
  }

  Widget _buildStrip() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_error != null) {
      return _buildStripMessage(_error!, onRetry: _loadFirstPage);
    }
    if (_items.isEmpty) {
      return _buildStripMessage(
        _loadedQuery.isEmpty
            ? AppLocalizations.of(context)!.noGifs
            : AppLocalizations.of(context)!.noMatchingGifs,
      );
    }
    return ListView.separated(
      controller: _scrollCtrl,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return const SizedBox(
            width: _tileMinWidth,
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final item = _items[index];
        return _GifStripTile(
          item: item,
          width: _tileWidthFor(item),
          onTap: () => widget.onPickGif(item),
        );
      },
    );
  }

  /// Giữ đúng dáng ảnh trong chiều cao cố định của dải, nhưng kẹp bề ngang để
  /// một GIF quá dài không nuốt trọn màn hình.
  static double _tileWidthFor(GifItem item) {
    const contentHeight = _stripHeight - 12;
    return (contentHeight * item.aspectRatio).clamp(
      _tileMinWidth,
      _tileMaxWidth,
    );
  }

  Widget _buildStripMessage(String message, {VoidCallback? onRetry}) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(AppLocalizations.of(context)!.retry),
            ),
        ],
      ),
    );
  }

  /// Hàng từ khoá gợi ý + ghi nguồn. Điều khoản API của KLIPY yêu cầu ghi nhận
  /// nguồn ngay trên giao diện nên dòng này nằm cố định, không cuộn theo chip.
  Widget _buildKeywordRow() {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _keywordSuggestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 18),
              itemBuilder: (context, index) {
                final keyword = _keywordSuggestions[index];
                return InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onTap: () => widget.onPickKeyword(keyword),
                  child: Center(
                    child: Text(
                      keyword.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 13,
                        letterSpacing: 0.4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              AppLocalizations.of(context)!.gifByKlipy,
              style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _GifStripTile extends StatelessWidget {
  const _GifStripTile({
    required this.item,
    required this.width,
    required this.onTap,
  });

  /// Trần kích thước giải mã — ô chỉ rộng ≤160dp, mà GIF động giữ nhiều khung
  /// hình trong bộ nhớ nên giải mã đúng cỡ hiển thị là khác biệt lớn khi lướt.
  static const int _decodeWidth = 320;

  final GifItem item;
  final double width;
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
        borderRadius: BorderRadius.circular(6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: width,
            child: CachedNetworkImage(
              imageUrl: item.previewUrl,
              fit: BoxFit.cover,
              memCacheWidth: _decodeWidth,
              placeholder: (_, _) => Container(color: AppColors.paneAltBg),
              errorWidget: (_, _, _) => Container(
                color: AppColors.paneAltBg,
                child: const Icon(
                  Icons.broken_image_outlined,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
