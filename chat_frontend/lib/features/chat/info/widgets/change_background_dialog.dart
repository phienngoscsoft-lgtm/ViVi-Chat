import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../services/chat_wallpaper_service.dart';
import '../../state/chat_background_state.dart';
import 'chat_doodle_decoration.dart';
import '../../../../core/l10n/current_l10n.dart';
import '../../../../l10n/app_localizations.dart';

class ChatBackgroundStyle {
  /// Kiểu Viber: nền mặc định có hình vẽ nét mảnh mờ (bộ hình riêng của ViVi).
  static const Decoration _defaultDecoration = ChatDoodleDecoration(
    backgroundColor: AppColors.chatBg,
    doodleColor: AppColors.chatDoodle,
  );

  final String key;
  final String name;
  final Decoration decoration;
  final bool isDark;

  const ChatBackgroundStyle({
    required this.key,
    required this.name,
    required this.decoration,
    this.isDark = false,
  });

  static List<ChatBackgroundStyle> getStyles() {
    return [
      ChatBackgroundStyle(
        key: 'default',
        name: currentL10n().bgDefault,
        decoration: _defaultDecoration,
      ),
      ChatBackgroundStyle(
        key: 'solid_blue',
        name: currentL10n().bgSoftBlue,
        decoration: BoxDecoration(color: Color(0xFFD4E4FF)),
      ),
      ChatBackgroundStyle(
        key: 'solid_green',
        name: currentL10n().bgFreshGreen,
        decoration: BoxDecoration(color: Color(0xFFD2EBD4)),
      ),
      ChatBackgroundStyle(
        key: 'solid_pink',
        name: currentL10n().bgDreamyPink,
        decoration: BoxDecoration(color: Color(0xFFFADAE2)),
      ),
      ChatBackgroundStyle(
        key: 'solid_amber',
        name: currentL10n().bgWarmYellow,
        decoration: BoxDecoration(color: Color(0xFFFFF3CD)),
      ),
      ChatBackgroundStyle(
        key: 'solid_dark',
        name: currentL10n().bgMinimalGray,
        decoration: BoxDecoration(color: Color(0xFF2B2D31)),
        isDark: true,
      ),
      const ChatBackgroundStyle(
        key: 'gradient_sunset',
        name: 'Sunset Glow',
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFF9A9E), Color(0xFFFECFEF)],
          ),
        ),
      ),
      const ChatBackgroundStyle(
        key: 'gradient_ocean',
        name: 'Ocean Breeze',
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF89F7FE), Color(0xFF66A6FF)],
          ),
        ),
      ),
      const ChatBackgroundStyle(
        key: 'gradient_forest',
        name: 'Forest Fresh',
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE2EBF0), Color(0xFFCFD9DF)],
          ),
        ),
      ),
    ];
  }

  static Decoration getDecoration(String key, {bool isWide = false}) {
    if (key == 'default') return _defaultDecoration;
    if (key.startsWith(chatBackgroundImageKeyPrefix)) {
      final image = chatWallpaperDecorationImage(
        key.substring(chatBackgroundImageKeyPrefix.length),
      );
      // File ảnh đã mất (xóa app data, đổi máy...) → rơi về nền mặc định.
      if (image == null) return getDecoration('default', isWide: isWide);
      return BoxDecoration(image: image);
    }
    final all = getStyles();
    final match = all.firstWhere(
      (element) => element.key == key,
      orElse: () => all.first,
    );
    return match.decoration;
  }
}

class ChangeBackgroundDialog extends ConsumerWidget {
  const ChangeBackgroundDialog._({required this.chatId});

  final String chatId;

  static Future<void> show(
    BuildContext context, {
    required String chatId,
  }) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => ChangeBackgroundDialog._(chatId: chatId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentBg = ref.watch(chatBackgroundProvider(chatId));
    final styles = ChatBackgroundStyle.getStyles();

    return AlertDialog(
      backgroundColor: AppColors.paneBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        AppLocalizations.of(context)!.changeChatBackground,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
      ),
      content: SizedBox(
        width: 380,
        child: GridView.builder(
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.85,
          ),
          // Ô cuối cùng là "Ảnh từ thiết bị" (chỉ trên native — web chưa có
          // filesystem bền vững để giữ ảnh nền).
          itemCount: styles.length + (chatWallpaperSupported ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == styles.length) {
              return _DeviceImageTile(
                chatId: chatId,
                isSelected: currentBg.startsWith(chatBackgroundImageKeyPrefix),
                onPicked: (fileName) async {
                  await ref
                      .read(chatBackgroundProvider(chatId).notifier)
                      .changeBackground(
                        '$chatBackgroundImageKeyPrefix$fileName',
                      );
                  if (context.mounted) {
                    AppToast.show(
                      context,
                      AppLocalizations.of(context)!.backgroundFromPhotoApplied,
                    );
                    Navigator.of(context).pop();
                  }
                },
              );
            }
            final style = styles[index];
            final isSelected = currentBg == style.key;

            return InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: () async {
                await ref
                    .read(chatBackgroundProvider(chatId).notifier)
                    .changeBackground(style.key);
                if (context.mounted) {
                  AppToast.show(
                    context,
                    AppLocalizations.of(context)!.backgroundApplied(style.name),
                  );
                  Navigator.of(context).pop();
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isSelected
                        ? AppColors.brandBlue
                        : Colors.grey.shade300,
                    width: isSelected ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: style.decoration,
                        child: isSelected
                            ? Center(
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    color: AppColors.brandBlue,
                                    size: 16,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: Text(
                        style.name,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? AppColors.brandBlue
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            AppLocalizations.of(context)!.cancel,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

/// Ô "Ảnh từ thiết bị" trong lưới chọn nền: mở thư viện ảnh, lưu ảnh đã chọn
/// làm wallpaper cho hội thoại rồi báo về qua [onPicked].
class _DeviceImageTile extends StatelessWidget {
  const _DeviceImageTile({
    required this.chatId,
    required this.isSelected,
    required this.onPicked,
  });

  final String chatId;
  final bool isSelected;
  final ValueChanged<String> onPicked;

  Future<void> _pick(BuildContext context) async {
    final fileName = await pickAndSaveChatWallpaper(chatId);
    if (fileName != null) onPicked(fileName);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected ? AppColors.brandBlue : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: AppColors.paneAltBg,
                child: const Icon(
                  Icons.add_photo_alternate_outlined,
                  color: AppColors.textSecondary,
                  size: 28,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Text(
                AppLocalizations.of(context)!.photoFromDevice,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected
                      ? AppColors.brandBlue
                      : AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
