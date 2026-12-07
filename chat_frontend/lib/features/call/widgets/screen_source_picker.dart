import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/screen_source_picker_service.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 023 — Mở hộp thoại chọn nguồn chia sẻ màn hình trên desktop và trả
/// về `sourceId` người dùng chọn (null nếu huỷ). Web KHÔNG dùng hàm này —
/// trình duyệt tự mở getDisplayMedia (FR-002).
///
/// [service] tiêm được để widget test không đụng platform channel.
Future<String?> showScreenSourcePicker(
  BuildContext context, {
  ScreenSourcePickerService service = const ScreenSourcePickerService(),
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _ScreenSourcePickerDialog(service: service),
  );
}

class _ScreenSourcePickerDialog extends StatefulWidget {
  final ScreenSourcePickerService service;

  const _ScreenSourcePickerDialog({required this.service});

  @override
  State<_ScreenSourcePickerDialog> createState() =>
      _ScreenSourcePickerDialogState();
}

class _ScreenSourcePickerDialogState extends State<_ScreenSourcePickerDialog> {
  /// Nhịp gọi refreshThumbnails để native phát ảnh thu nhỏ; lặp có giới hạn để
  /// preview (macOS hay trống lần đầu) hiện dần rồi DỪNG — không poll vô hạn.
  static const _refreshInterval = Duration(milliseconds: 1200);
  static const _maxRefreshes = 5;

  /// Nguồn theo id, hợp nhất từ listSources (danh sách) + thumbnailChanges (ảnh
  /// điền dần). Dùng map để cập nhật đúng ô khi ảnh của nó tới sau.
  final Map<String, ScreenSource> _byId = {};
  bool _loaded = false;
  Object? _error;
  int _refreshes = 0;
  Timer? _refreshTimer;
  StreamSubscription<ScreenSource>? _thumbSub;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _thumbSub?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    // Lắng nghe ảnh thu nhỏ tới sau (native phát bất đồng bộ) → cập nhật đúng ô.
    _thumbSub = widget.service.thumbnailChanges().listen((source) {
      if (!mounted) return;
      setState(() => _byId[source.id] = source);
    });
    try {
      final sources = await widget.service.listSources();
      if (!mounted) return;
      setState(() {
        for (final s in sources) {
          _byId[s.id] = s;
        }
        _loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      return;
    }
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (_refreshes >= _maxRefreshes) return;
    _refreshes++;
    // Kích ngay lần đầu, các lần sau cách nhau _refreshInterval.
    final delay = _refreshes == 1 ? Duration.zero : _refreshInterval;
    _refreshTimer = Timer(delay, () async {
      if (!mounted) return;
      await widget.service.refreshThumbnails();
      if (!mounted) return;
      _scheduleRefresh();
    });
  }

  /// Màn hình trước, cửa sổ sau — để nguồn "share tất cả" nằm đầu danh sách.
  List<ScreenSource> get _sortedSources {
    final list = _byId.values.toList();
    list.sort((a, b) {
      if (a.isScreen == b.isScreen) return 0;
      return a.isScreen ? -1 : 1;
    });
    return list;
  }

  Widget _buildContent() {
    if (_error != null) {
      return Center(
        child: Text(
          AppLocalizations.of(
            context,
          )!.listSourcesFailed(friendlyErrorMessage(_error)),
        ),
      );
    }
    if (!_loaded && _byId.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final sources = _sortedSources;
    if (sources.isEmpty) {
      return Center(child: Text(AppLocalizations.of(context)!.noShareSources));
    }
    return GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 16 / 11,
      children: [
        for (final source in sources)
          _SourceCard(
            key: Key('screen-source-${source.id}'),
            source: source,
            onTap: () => Navigator.of(context).pop(source.id),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(AppLocalizations.of(context)!.chooseWhatToShare),
      content: SizedBox(
        width: 560,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Gợi ý phân biệt hai loại nguồn: chọn "Màn hình" để chia sẻ toàn
            // bộ (đổi tab/app vẫn thấy), "Cửa sổ" chỉ hiện đúng ứng dụng đó.
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                AppLocalizations.of(context)!.shareSourceHint,
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
            Expanded(child: _buildContent()),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('screen-source-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
      ],
    );
  }
}

/// Một ô nguồn: ảnh thu nhỏ + tên + icon phân biệt màn hình/cửa sổ.
class _SourceCard extends StatelessWidget {
  final ScreenSource source;
  final VoidCallback onTap;

  const _SourceCard({super.key, required this.source, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final thumbnail = source.thumbnail;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(8),
              ),
              child: thumbnail != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(thumbnail, fit: BoxFit.contain),
                    )
                  : const Icon(Icons.desktop_windows, size: 48),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(source.isScreen ? Icons.monitor : Icons.web_asset, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  // Màn hình: gắn tiền tố "Toàn màn hình" để người dùng nhận ra
                  // đây là nguồn chia sẻ tất cả, không phải một cửa sổ đơn lẻ.
                  source.isScreen
                      ? AppLocalizations.of(context)!.entireScreen(source.name)
                      : source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
