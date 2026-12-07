import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/layout/responsive.dart';

import '../../core/app_version.dart';
import '../../core/env.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import 'settings_state.dart';
import 'widgets/message_retention_notice.dart';

/// Phiên bản của bản cài đang chạy, đọc từ chính gói cài đặt (xem
/// [readAppVersion]) để tab Giới thiệu không lệch với bản thật.
final _installedAppVersionProvider =
    FutureProvider.autoDispose<AppVersionInfo?>((ref) => readAppVersion());

/// Bọc [Env.privacyPolicyUrl] (hằng lúc build) để test đổi được giá trị.
final privacyPolicyUrlProvider = Provider<String>(
  (ref) => Env.privacyPolicyUrl,
);

/// Một Dialog Cài đặt đa tab lấy cảm hứng từ Zalo PC.
/// Gồm sidebar bên trái để chọn danh mục và vùng chi tiết bên phải.
class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog._();

  static Future<void> show(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const SettingsDialog._(),
    );
  }

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

enum _SettingsTab { general, notifications, shortcuts, about }

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  _SettingsTab _activeTab = _SettingsTab.general;
  bool _showSubPaneOnMobile = false;

  @override
  Widget build(BuildContext context) {
    // 2 cột là chuyện đủ chỗ; tab Phím tắt là chuyện có bàn phím — hai quyết
    // định tách nhau để cửa sổ máy tính hẹp vẫn thấy Phím tắt.
    final twoColumn =
        MediaQuery.sizeOf(context).width >= Breakpoints.dialogTwoColumnFrom;
    final showShortcuts = !usesMobileUi(context);
    if (!showShortcuts && _activeTab == _SettingsTab.shortcuts) {
      _activeTab = _SettingsTab.general;
    }

    Widget content;
    if (twoColumn) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSidebar(twoColumn, showShortcuts: showShortcuts),
          const VerticalDivider(width: 1, color: AppColors.divider),
          Expanded(
            child: Container(
              color: AppColors.paneBg,
              child: _buildDetailsPane(twoColumn),
            ),
          ),
        ],
      );
    } else {
      content = AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: _showSubPaneOnMobile
            ? Container(
                key: ValueKey('details_${_activeTab.name}'),
                color: AppColors.paneBg,
                height: double.infinity,
                child: _buildDetailsPane(twoColumn),
              )
            : Container(
                key: const ValueKey('sidebar'),
                color: AppColors.paneAltBg,
                height: double.infinity,
                child: _buildSidebar(twoColumn, showShortcuts: showShortcuts),
              ),
      );
    }

    final isShowingSubPane = !twoColumn && _showSubPaneOnMobile;
    return PopScope(
      // Dạng một cột: đang ở trong một mục thì nút Back / Esc quay về danh sách
      // mục như nút mũi tên trên header, chứ không đóng luôn cả hộp thoại.
      canPop: !isShowingSubPane,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _showSubPaneOnMobile = false);
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: twoColumn ? 680 : 340,
            maxHeight: twoColumn ? 500 : 540,
          ),
          child: Material(
            color: AppColors.paneBg,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _buildHeader(context, twoColumn),
                const Divider(height: 1, color: AppColors.divider),
                Expanded(child: content),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool twoColumn) {
    final l10n = AppLocalizations.of(context)!;
    final showBack = !twoColumn && _showSubPaneOnMobile;

    String titleText = l10n.settings;
    if (showBack) {
      titleText = switch (_activeTab) {
        _SettingsTab.general => l10n.settingsGeneral,
        _SettingsTab.notifications => l10n.settingsNotifications,
        _SettingsTab.shortcuts => l10n.settingsShortcuts,
        _SettingsTab.about => l10n.settingsAbout,
      };
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      color: AppColors.paneBg,
      child: Row(
        children: [
          if (showBack) ...[
            IconButton(
              onPressed: () => setState(() => _showSubPaneOnMobile = false),
              icon: const Icon(Icons.arrow_back, size: 20),
              color: AppColors.textPrimary,
              splashRadius: 20,
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.only(right: 12),
            ),
          ],
          Expanded(
            child: Text(
              titleText,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.textSecondary,
            splashRadius: 20,
            constraints: const BoxConstraints(),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(bool twoColumn, {required bool showShortcuts}) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: twoColumn ? 180 : double.infinity,
      color: AppColors.paneAltBg,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView(
        shrinkWrap: false,
        physics: const ClampingScrollPhysics(),
        children: [
          _SidebarItem(
            icon: Icons.settings_outlined,
            label: l10n.settingsGeneral,
            isSelected: _activeTab == _SettingsTab.general,
            onTap: () {
              setState(() {
                _activeTab = _SettingsTab.general;
                if (!twoColumn) _showSubPaneOnMobile = true;
              });
            },
            showChevron: !twoColumn,
          ),
          _SidebarItem(
            icon: Icons.notifications_none_outlined,
            label: l10n.settingsNotifications,
            isSelected: _activeTab == _SettingsTab.notifications,
            onTap: () {
              setState(() {
                _activeTab = _SettingsTab.notifications;
                if (!twoColumn) _showSubPaneOnMobile = true;
              });
            },
            showChevron: !twoColumn,
          ),
          if (showShortcuts)
            _SidebarItem(
              icon: Icons.keyboard_outlined,
              label: l10n.settingsShortcuts,
              isSelected: _activeTab == _SettingsTab.shortcuts,
              onTap: () {
                setState(() {
                  _activeTab = _SettingsTab.shortcuts;
                  if (!twoColumn) _showSubPaneOnMobile = true;
                });
              },
              showChevron: !twoColumn,
            ),
          _SidebarItem(
            icon: Icons.info_outline,
            label: l10n.settingsAbout,
            isSelected: _activeTab == _SettingsTab.about,
            onTap: () {
              setState(() {
                _activeTab = _SettingsTab.about;
                if (!twoColumn) _showSubPaneOnMobile = true;
              });
            },
            showChevron: !twoColumn,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsPane(bool twoColumn) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final l10n = AppLocalizations.of(context)!;

    switch (_activeTab) {
      case _SettingsTab.general:
        final isDesktop =
            !kIsWeb &&
            (io.Platform.isMacOS ||
                io.Platform.isWindows ||
                io.Platform.isLinux);
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (twoColumn) ...[
              Text(
                l10n.settingsGeneral,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (isDesktop) ...[
              _buildSwitchRow(
                title: l10n.startWithSystem,
                description: l10n.startWithSystemDesc,
                value: settings.startWithSystem,
                onChanged: notifier.updateStartWithSystem,
              ),
              const SizedBox(height: 20),
              const Divider(color: AppColors.divider),
              const SizedBox(height: 20),
            ],
            Text(
              l10n.languageDisplay,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.divider),
                borderRadius: BorderRadius.circular(6),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: settings.language,
                  items: [
                    DropdownMenuItem(value: 'vi', child: Text(l10n.languageVi)),
                    DropdownMenuItem(value: 'en', child: Text(l10n.languageEn)),
                  ],
                  onChanged: (val) {
                    if (val != null) notifier.updateLanguage(val);
                  },
                  isExpanded: true,
                  icon: const Icon(
                    Icons.arrow_drop_down,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(color: AppColors.divider),
            const SizedBox(height: 20),
            Text(
              l10n.settingsMessages,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            _buildSwitchRow(
              title: l10n.autoMentionOnReply,
              description: l10n.autoMentionOnReplyDesc,
              value: settings.autoMentionOnReply,
              onChanged: notifier.updateAutoMentionOnReply,
            ),
          ],
        );

      case _SettingsTab.notifications:
        final isMobile =
            !kIsWeb && (io.Platform.isAndroid || io.Platform.isIOS);
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (twoColumn) ...[
              Text(
                l10n.notificationConfig,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
            ],
            _buildSwitchRow(
              title: l10n.playNotificationSound,
              description: l10n.playNotificationSoundDesc,
              value: settings.playSound,
              onChanged: notifier.updatePlaySound,
            ),
            const SizedBox(height: 20),
            const Divider(color: AppColors.divider),
            const SizedBox(height: 20),
            Text(
              isMobile ? l10n.sysNotifications : l10n.desktopNotifications,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            _buildSwitchRow(
              title: l10n.showDesktopNotifications,
              description: isMobile
                  ? l10n.sysNotificationsDesc
                  : l10n.showDesktopNotificationsDesc,
              value: settings.showNotifications,
              onChanged: notifier.updateShowNotifications,
            ),
            const SizedBox(height: 16),
            _buildSwitchRow(
              title: l10n.previewMessage,
              description: l10n.previewMessageDesc,
              value: settings.previewMessage,
              onChanged: settings.showNotifications
                  ? notifier.updatePreviewMessage
                  : null,
            ),
            const MessageRetentionNotice(),
          ],
        );

      case _SettingsTab.shortcuts:
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l10n.shortcutList,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.shortcutDesc,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            _buildShortcutRow(l10n.shortcutSendMessage, 'Enter'),
            _buildShortcutRow(l10n.shortcutNewLine, 'Shift + Enter'),
            _buildShortcutRow(l10n.shortcutSearch, _searchShortcutKeys),
            _buildShortcutRow(l10n.shortcutClose, 'Esc'),
          ],
        );

      case _SettingsTab.about:
        final installedVersion = ref
            .watch(_installedAppVersionProvider)
            .valueOrNull;
        final privacyPolicyUrl = ref.watch(privacyPolicyUrlProvider);
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo gradient tròn
                Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF00C6FF), Color(0xFF0072FF)],
                    ),
                  ),
                  child: const Icon(
                    Icons.chat_bubble_outline,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.aboutAppTitle,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                // Không đọc được số thật thì bỏ hẳn dòng này — hiện một số đoán
                // sẽ lại sai như bản ghi cứng trước đây.
                if (installedVersion != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    l10n.aboutVersion(
                      installedVersion.versionName,
                      '${installedVersion.versionCode}',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Text(
                    l10n.aboutDesc,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (privacyPolicyUrl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () => _openPrivacyPolicy(privacyPolicyUrl),
                    icon: const Icon(Icons.privacy_tip_outlined, size: 18),
                    label: Text(l10n.privacyPolicy),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.brandBlue,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const Divider(color: AppColors.divider),
                const SizedBox(height: 12),
                Text(
                  l10n.aboutCopyright,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }

  Future<void> _openPrivacyPolicy(String url) async {
    final target = Uri.tryParse(url);
    final opened =
        target != null &&
        await launchUrl(target, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.privacyPolicyOpenFailed,
      );
    }
  }

  Widget _buildSwitchRow({
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final isDisabled = onChanged == null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: isDisabled
                      ? AppColors.textSecondary.withValues(alpha: 0.5)
                      : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: AppColors.brandBlue,
        ),
      ],
    );
  }

  /// Chỉ hiện phím của đúng nền tảng đang chạy — ⌘ chỉ có trên bàn phím Mac.
  /// Khung chat nhận cả hai tổ hợp nên hiện một cái là đủ.
  static String get _searchShortcutKeys =>
      defaultTargetPlatform == TargetPlatform.macOS ? '⌘ + F' : 'Ctrl + F';

  Widget _buildShortcutRow(String action, String keyCombo) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10.0),
      child: Row(
        children: [
          // Hộp thoại một cột trên cửa sổ hẹp chỉ còn ~290px — nhãn phải xuống
          // dòng được, nếu không sẽ đẩy ô phím tràn khỏi khung.
          Expanded(
            child: Text(
              action,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.paneAltBg,
              border: Border.all(color: AppColors.divider),
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  offset: const Offset(0, 1),
                  blurRadius: 1,
                ),
              ],
            ),
            child: Text(
              keyCombo,
              style: const TextStyle(
                fontSize: 12,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.showChevron = false,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.brandBlue : AppColors.textPrimary;
    return Material(
      color: isSelected ? AppColors.selected : Colors.transparent,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: color,
                  ),
                ),
              ),
              if (showChevron)
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: AppColors.textSecondary.withValues(alpha: 0.7),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
