import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import 'app_update_state.dart';
import '../../core/l10n/current_l10n.dart';
import '../../l10n/app_localizations.dart';

/// Chèn [AppUpdateBanner] lên trên toàn bộ khung ứng dụng.
///
/// Đặt ở đây chứ không trong màn danh sách hội thoại vì bản quá cũ phải báo được
/// ngay ở màn đăng nhập — người chưa vào được mới là người cần biết nhất.
class AppUpdateBannerHost extends ConsumerWidget {
  final Widget child;

  const AppUpdateBannerHost({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBannerVisible = ref.watch(
      appUpdateProvider.select((state) => state.shouldShowBanner),
    );
    // Lề trên (thanh trạng thái) chỉ được tính MỘT lần: khi dải hiện thì dải
    // nhận lề, màn bên dưới bỏ lề; khi dải ẩn thì trả lề nguyên cho màn bên
    // dưới. Nếu SafeArea luôn bật, AppBar bên dưới vẫn tự cộng lề thanh trạng
    // thái → header mobile dày gấp đôi.
    //
    // Cấu trúc cây giữ cố định ở cả hai trạng thái (chỉ đổi cờ) để không dựng
    // lại Navigator bên dưới khi dải hiện/ẩn.
    return Column(
      children: [
        SafeArea(
          top: isBannerVisible,
          bottom: false,
          child: const AppUpdateBanner(),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: isBannerVisible,
            child: child,
          ),
        ),
      ],
    );
  }
}

/// Dải "có bản mới", đứng trên cùng khung ứng dụng.
///
/// Đây là kênh duy nhất báo cho người dùng biết họ đang chạy bản cũ: app không
/// tự cập nhật được trên bất kỳ nền tảng nào, nên trước đây một người có thể
/// dùng bản cũ hàng tháng mà không ai hay.
///
/// Widget này cũng là nơi châm ngòi việc kiểm tra: nó theo dõi vòng đời app và
/// hỏi lại backend mỗi lần người dùng quay lại (có giãn cách, xem
/// [AppUpdateNotifier.minCheckInterval]).
class AppUpdateBanner extends ConsumerStatefulWidget {
  const AppUpdateBanner({super.key});

  @override
  ConsumerState<AppUpdateBanner> createState() => _AppUpdateBannerState();
}

class _AppUpdateBannerState extends ConsumerState<AppUpdateBanner>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Sau frame đầu: gọi provider ngay trong initState sẽ sửa state khi cây
    // widget đang dựng.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(appUpdateProvider.notifier).checkForUpdate();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      ref.read(appUpdateProvider.notifier).checkForUpdate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateState = ref.watch(appUpdateProvider);
    if (!updateState.shouldShowBanner) return const SizedBox.shrink();

    final status = updateState.status!;
    final isRequired = status.updateRequired;
    final accent = isRequired ? AppColors.danger : AppColors.brandBlue;

    return Material(
      color: accent.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Icon(
              isRequired
                  ? Icons.warning_amber_rounded
                  : Icons.system_update_rounded,
              size: 22,
              color: accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isRequired
                        ? AppLocalizations.of(
                            context,
                          )!.appUpdateRequired(status.latestVersionName)
                        : AppLocalizations.of(
                            context,
                          )!.appUpdateAvailable(status.latestVersionName),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitleFor(status.releaseNotes, isRequired),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (status.downloadUrl != null)
              TextButton(
                onPressed: () => _openDownloadPage(status.downloadUrl!),
                child: Text(
                  AppLocalizations.of(context)!.appUpdateDownload,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                ),
              ),
            if (!isRequired)
              IconButton(
                tooltip: AppLocalizations.of(context)!.appUpdateLater,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                onPressed: () =>
                    ref.read(appUpdateProvider.notifier).dismissCurrent(),
              ),
          ],
        ),
      ),
    );
  }

  String _subtitleFor(String? releaseNotes, bool isRequired) {
    if (releaseNotes != null && releaseNotes.trim().isNotEmpty) {
      return releaseNotes.trim();
    }
    return isRequired
        ? currentL10n().appUpdateRequiredNote
        : currentL10n().appUpdateOptionalNote;
  }

  Future<void> _openDownloadPage(String url) async {
    final target = Uri.tryParse(url);
    // Mở bằng trình duyệt ngoài thay vì tải trong app: ý B (tự tải và tự cài)
    // làm sau, và mỗi nền tảng có cách cài khác nhau.
    final opened =
        target != null &&
        await launchUrl(target, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      AppToast.show(context, AppLocalizations.of(context)!.appUpdateOpenFailed);
    }
  }
}
