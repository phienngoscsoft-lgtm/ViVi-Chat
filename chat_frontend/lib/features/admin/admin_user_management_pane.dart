import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/admin_user_repository.dart';
import 'deactivate_user_dialog.dart';
import '../../data/models/user.dart';
import '../chat/widgets/avatar_with_presence.dart';
import '../profile/profile_state.dart';
import 'admin_users_controller.dart';
import 'audit/audit_log_screen.dart';
import '../../data/two_factor_repository.dart';
import '../../data/user_data_repository.dart';
import '../../services/file_downloader.dart';
import 'widgets/create_user_dialog.dart';
import 'widgets/edit_user_dialog.dart';
import 'widgets/reactivate_user_dialog.dart';
import 'widgets/temporary_password_dialog.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/l10n/current_l10n.dart';
import '../../l10n/app_localizations.dart';

/// Màn quản lý nhân viên dành cho admin.
///
/// Danh sách tải theo trang và cuộn tới đâu nạp tới đó — tìm kiếm cùng bộ lọc
/// trạng thái đều do server làm, nên số nhân sự lớn không kéo cả bảng về máy.
class AdminUserManagementPane extends ConsumerStatefulWidget {
  const AdminUserManagementPane({super.key});

  @override
  ConsumerState<AdminUserManagementPane> createState() =>
      _AdminUserManagementPaneState();
}

class _AdminUserManagementPaneState
    extends ConsumerState<AdminUserManagementPane> {
  /// Khoảng cách tới đáy (px) mà tới đó đã bắt đầu nạp trang sau, để người dùng
  /// cuộn liên tục không thấy khựng.
  static const double _loadMoreThreshold = 240;

  final _scrollController = ScrollController();
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - _loadMoreThreshold) {
      ref.read(adminUsersControllerProvider.notifier).loadMore();
    }
  }

  AdminUsersController get _controller =>
      ref.read(adminUsersControllerProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(adminUsersControllerProvider);
    if (usesMobileUi(context)) return _buildMobileScaffold(asyncState);
    final state = asyncState.valueOrNull;

    return Scaffold(
      backgroundColor: AppColors.paneAltBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(state?.total),
              const SizedBox(height: 24),
              _buildToolbar(context, state),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.divider),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _buildBody(asyncState, dataView: _buildUserTable),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Điện thoại: màn được mở bằng route nên cần AppBar có nút quay lại; bảng
  /// nhiều cột không đọc nổi trên bề ngang hẹp nên đổi thành danh sách.
  Widget _buildMobileScaffold(AsyncValue<AdminUsersState> asyncState) {
    final state = asyncState.valueOrNull;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppColors.brandBlue,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.adminScreenTitle,
              style: const TextStyle(fontSize: 17),
            ),
            if (state != null)
              Text(
                AppLocalizations.of(context)!.adminAccountCount(state.total),
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: AppLocalizations.of(context)!.auditLogTitle,
            onPressed: () => AuditLogScreen.open(context),
          ),
          IconButton(
            icon: const Icon(Icons.person_add_alt_1),
            tooltip: AppLocalizations.of(context)!.adminCreateUser,
            onPressed: () => _showCreateUserDialog(context),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: _buildSearchField(
                    hint: AppLocalizations.of(context)!.adminSearchShortHint,
                  ),
                ),
                const SizedBox(width: 8),
                _buildStatusFilter(
                  state?.status ?? AdminUserStatusFilter.active,
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody(asyncState, dataView: _buildUserList)),
        ],
      ),
    );
  }

  Widget _buildBody(
    AsyncValue<AdminUsersState> asyncState, {
    required Widget Function(AdminUsersState) dataView,
  }) {
    return asyncState.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _buildErrorView(error),
      data: (state) =>
          state.users.isEmpty ? _buildEmptyView(state) : dataView(state),
    );
  }

  Widget _buildHeader(int? total) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Expanded để dòng mô tả xuống hàng thay vì tràn ngang ở cửa sổ hẹp.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    AppLocalizations.of(context)!.adminScreenTitle,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.5,
                    ),
                  ),
                  if (total != null) ...[
                    const SizedBox(width: 10),
                    Text(
                      AppLocalizations.of(context)!.adminAccountCount(total),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                AppLocalizations.of(context)!.adminPaneDescription,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary.withValues(alpha: 0.9),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        OutlinedButton.icon(
          onPressed: () => AuditLogScreen.open(context),
          icon: const Icon(Icons.history, size: 18),
          label: Text(AppLocalizations.of(context)!.auditLogTitle),
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, AdminUsersState? state) {
    return Row(
      children: [
        Expanded(
          child: _buildSearchField(
            hint: AppLocalizations.of(context)!.adminSearchHint,
          ),
        ),
        const SizedBox(width: 16),
        _buildStatusFilter(state?.status ?? AdminUserStatusFilter.active),
        const SizedBox(width: 16),
        ElevatedButton.icon(
          onPressed: () => _showCreateUserDialog(context),
          icon: const Icon(
            Icons.person_add_alt_1,
            size: 18,
            color: Colors.white,
          ),
          label: Text(
            AppLocalizations.of(context)!.adminCreateUser,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: Colors.white,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandBlue,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField({required String hint}) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.divider),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const Icon(Icons.search, color: AppColors.textSecondary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: _controller.search,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusFilter(AdminUserStatusFilter current) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.divider),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<AdminUserStatusFilter>(
          value: current,
          borderRadius: BorderRadius.circular(8),
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
          items: AdminUserStatusFilter.values
              .map(
                (filter) =>
                    DropdownMenuItem(value: filter, child: Text(filter.label)),
              )
              .toList(),
          onChanged: (filter) {
            if (filter != null) _controller.filterByStatus(filter);
          },
        ),
      ),
    );
  }

  Widget _buildErrorView(Object error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 48,
            color: AppColors.unreadRed,
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(
              context,
            )!.adminLoadListFailed(friendlyErrorMessage(error)),
            style: const TextStyle(
              color: AppColors.unreadRed,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _controller.refresh,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
            ),
            child: Text(
              AppLocalizations.of(context)!.retry,
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyView(AdminUsersState state) {
    final message = state.query.isNotEmpty
        ? AppLocalizations.of(context)!.adminNoMatchingEmployees
        : state.status == AdminUserStatusFilter.deactivated
        ? AppLocalizations.of(context)!.adminNoLockedAccounts
        : AppLocalizations.of(context)!.adminNoEmployees;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.people_outline,
            size: 48,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserTable(AdminUsersState state) {
    final myId = ref.watch(meProvider).valueOrNull?.id;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          controller: _scrollController,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Column(
                children: [
                  // ConstrainedBox riêng cho DataTable: Column truyền ràng buộc
                  // lỏng xuống con nên nếu không đặt lại minWidth, bảng chỉ rộng
                  // bằng nội dung và nằm co cụm giữa khung.
                  ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        AppColors.paneAltBg,
                      ),
                      dataRowMinHeight: 64,
                      dataRowMaxHeight: 64,
                      columnSpacing: 24,
                      columns: [
                        DataColumn(
                          label: _ColumnLabel(
                            AppLocalizations.of(context)!.adminColAccount,
                          ),
                        ),
                        DataColumn(
                          label: _ColumnLabel(
                            AppLocalizations.of(context)!.adminColDepartment,
                          ),
                        ),
                        DataColumn(
                          label: _ColumnLabel(
                            AppLocalizations.of(context)!.adminColJobTitle,
                          ),
                        ),
                        DataColumn(
                          label: _ColumnLabel(
                            AppLocalizations.of(context)!.adminColWorkEmail,
                          ),
                        ),
                        DataColumn(
                          label: _ColumnLabel(
                            AppLocalizations.of(context)!.adminColStatus,
                          ),
                        ),
                        DataColumn(
                          label: Align(
                            alignment: Alignment.centerRight,
                            child: _ColumnLabel(
                              AppLocalizations.of(context)!.adminColActions,
                            ),
                          ),
                        ),
                      ],
                      rows: state.users
                          .map(
                            (user) => _buildRow(user, isSelf: user.id == myId),
                          )
                          .toList(),
                    ),
                  ),
                  if (state.isLoadingMore)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildUserList(AdminUsersState state) {
    final myId = ref.watch(meProvider).valueOrNull?.id;
    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.users.length + (state.isLoadingMore ? 1 : 0),
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 68),
        itemBuilder: (context, index) {
          if (index >= state.users.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final user = state.users[index];
          return _buildUserListTile(user, isSelf: user.id == myId);
        },
      ),
    );
  }

  Widget _buildUserListTile(AppUser user, {required bool isSelf}) {
    final locked = !user.active;
    final details = [
      '@${user.username}',
      if (user.department?.isNotEmpty ?? false) user.department!,
      if (user.jobTitle?.isNotEmpty ?? false) user.jobTitle!,
    ];
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 12, right: 4),
      leading: AvatarWithPresence(
        displayName: user.displayName,
        seed: user.id,
        avatar: user.avatar,
        size: 44,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              user.displayName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: locked ? AppColors.textSecondary : AppColors.textPrimary,
              ),
            ),
          ),
          if (user.isAdmin) ...[const SizedBox(width: 6), _adminBadge],
          if (user.isLdapAccount) ...[const SizedBox(width: 6), _ldapBadge],
          if (locked) ...[const SizedBox(width: 6), _lockedBadge],
        ],
      ),
      subtitle: Text(
        details.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      trailing: _buildRowActions(user, isSelf: isSelf),
    );
  }

  DataRow _buildRow(AppUser user, {required bool isSelf}) {
    final locked = !user.active;
    final mutedColor = locked ? AppColors.textSecondary : AppColors.textPrimary;

    return DataRow(
      cells: [
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AvatarWithPresence(
                displayName: user.displayName,
                seed: user.id,
                avatar: user.avatar,
                size: 40,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Text(
                        user.displayName,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: mutedColor,
                        ),
                      ),
                      if (user.isAdmin) ...[
                        const SizedBox(width: 6),
                        _adminBadge,
                      ],
                      if (user.isLdapAccount) ...[
                        const SizedBox(width: 6),
                        _ldapBadge,
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${user.username}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        DataCell(_valueText(user.department, mutedColor)),
        DataCell(_valueText(user.jobTitle, mutedColor)),
        DataCell(_valueText(user.workEmail, mutedColor)),
        DataCell(
          locked
              ? _lockedBadge
              : _Badge(
                  text: AppLocalizations.of(context)!.active,
                  color: Color(0xFF1B873B),
                  background: Color(0x1A1B873B),
                ),
        ),
        DataCell(_buildRowActions(user, isSelf: isSelf)),
      ],
    );
  }

  Widget _buildRowActions(AppUser user, {required bool isSelf}) {
    return Row(
      // min: trailing của ListTile (bố cục điện thoại) không giới hạn bề ngang.
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          icon: const Icon(
            Icons.edit_outlined,
            color: AppColors.brandBlue,
            size: 20,
          ),
          tooltip: AppLocalizations.of(context)!.adminEditInfo,
          onPressed: user.active ? () => _showEditUserDialog(user) : null,
        ),
        // Không cho tự thao tác lên chính mình: backend cũng chặn, nhưng ẩn ở đây
        // để admin không bấm vào rồi nhận lỗi.
        if (!isSelf)
          PopupMenuButton<_RowAction>(
            tooltip: AppLocalizations.of(context)!.adminMoreActions,
            icon: const Icon(
              Icons.more_horiz,
              color: AppColors.textSecondary,
              size: 20,
            ),
            onSelected: (action) => _handleRowAction(action, user),
            itemBuilder: (context) => [
              // Mật khẩu tài khoản LDAP thuộc hệ thống của công ty (feature 041).
              if (!user.isLdapAccount)
                PopupMenuItem(
                  value: _RowAction.resetPassword,
                  enabled: user.active,
                  child: Text(AppLocalizations.of(context)!.adminResetPassword),
                ),
              PopupMenuItem(
                value: _RowAction.resetTwoFactor,
                child: Text(AppLocalizations.of(context)!.adminResetTwoFactor),
              ),
              PopupMenuItem(
                value: _RowAction.exportData,
                child: Text(AppLocalizations.of(context)!.adminExportUserData),
              ),
              // Xoá dữ liệu chỉ cho tài khoản đã khoá — backend cũng chặn.
              if (!user.active)
                PopupMenuItem(
                  value: _RowAction.eraseData,
                  child: Text(
                    AppLocalizations.of(context)!.adminEraseUserData,
                    style: const TextStyle(color: AppColors.unreadRed),
                  ),
                ),
              PopupMenuItem(
                value: user.isAdmin
                    ? _RowAction.revokeAdmin
                    : _RowAction.grantAdmin,
                enabled: user.active,
                child: Text(
                  user.isAdmin
                      ? AppLocalizations.of(context)!.adminRevokeAdmin
                      : AppLocalizations.of(context)!.adminGrantAdmin,
                ),
              ),
              PopupMenuItem(
                value: user.active
                    ? _RowAction.deactivate
                    : _RowAction.reactivate,
                child: Text(
                  user.active
                      ? AppLocalizations.of(context)!.adminLockAccount
                      : AppLocalizations.of(context)!.adminUnlockAccount,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _valueText(String? value, Color color) => Text(
    value == null || value.isEmpty ? '-' : value,
    style: TextStyle(fontSize: 13, color: color),
  );

  void _handleRowAction(_RowAction action, AppUser user) {
    switch (action) {
      case _RowAction.resetPassword:
        _confirmResetPassword(user);
      case _RowAction.resetTwoFactor:
        unawaited(_confirmResetTwoFactor(user));
      case _RowAction.exportData:
        unawaited(_exportUserData(user));
      case _RowAction.eraseData:
        unawaited(_confirmEraseUserData(user));
      case _RowAction.grantAdmin:
        _confirmRoleChange(user, UserRole.admin);
      case _RowAction.revokeAdmin:
        _confirmRoleChange(user, UserRole.user);
      case _RowAction.deactivate:
        // Khác các hành động cạnh bên: phải hỏi server danh sách nhóm trước khi
        // mở hộp thoại, nên handler này là async.
        unawaited(_confirmDeactivateUser(user));
      case _RowAction.reactivate:
        showDialog(
          context: context,
          builder: (_) => ReactivateUserDialog(
            user: user,
            onUserReactivated: _controller.refresh,
          ),
        );
    }
  }

  /// Feature 045 — xin link ngắn hạn rồi tải ZIP bằng bộ tải tệp sẵn có.
  Future<void> _exportUserData(AppUser user) async {
    try {
      final link = await ref
          .read(userDataRepositoryProvider)
          .requestExport(user.id);
      if (!mounted) return;
      await downloadFile(link.url, filename: link.fileName, context: context);
    } catch (e) {
      if (mounted) showErrorToast(context, e);
    }
  }

  /// Feature 045 — xoá dữ liệu cá nhân; mặc định GIỮ tin nhắn.
  Future<void> _confirmEraseUserData(AppUser user) async {
    final l10n = AppLocalizations.of(context)!;
    var deleteSentMessages = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.adminEraseUserData),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.adminEraseUserDataBody(user.displayName)),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteSentMessages,
                onChanged: (value) =>
                    setDialogState(() => deleteSentMessages = value ?? false),
                title: Text(l10n.adminEraseAlsoMessages),
                subtitle: Text(l10n.adminEraseAlsoMessagesHint),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.unreadRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.adminEraseConfirm),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(userDataRepositoryProvider)
          .erase(user.id, deleteSentMessages: deleteSentMessages);
      if (!mounted) return;
      AppToast.show(context, l10n.adminEraseDone);
      await _controller.refresh();
    } catch (e) {
      if (mounted) showErrorToast(context, e);
    }
  }

  /// Feature 043 — gỡ 2FA cho người mất điện thoại.
  Future<void> _confirmResetTwoFactor(AppUser user) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.adminResetTwoFactor),
        content: Text(l10n.adminResetTwoFactorConfirm(user.displayName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.adminResetTwoFactor),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(twoFactorRepositoryProvider).resetForUser(user.id);
      if (mounted) AppToast.show(context, l10n.adminResetTwoFactorDone);
    } catch (e) {
      if (mounted) showErrorToast(context, e);
    }
  }

  void _showCreateUserDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => CreateUserDialog(onUserCreated: _controller.refresh),
    );
  }

  void _showEditUserDialog(AppUser user) {
    showDialog(
      context: context,
      builder: (_) =>
          EditUserDialog(user: user, onUserUpdated: _controller.refresh),
    );
  }

  void _confirmResetPassword(AppUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppLocalizations.of(context)!.adminResetPasswordTitle,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          AppLocalizations.of(
            context,
          )!.adminResetPasswordBody(user.displayName, user.username),
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textPrimary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _resetPassword(user);
            },
            child: Text(AppLocalizations.of(context)!.adminResetPassword),
          ),
        ],
      ),
    );
  }

  Future<void> _resetPassword(AppUser user) async {
    try {
      final temporaryPassword = await ref
          .read(adminUserRepositoryProvider)
          .resetPassword(user.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        // Bắt buộc bấm nút đóng: mật khẩu tạm chỉ hiện một lần, lỡ tay chạm ra
        // ngoài mà mất là phải đặt lại từ đầu.
        barrierDismissible: false,
        builder: (_) => TemporaryPasswordDialog(
          user: user,
          temporaryPassword: temporaryPassword,
        ),
      );
      await _controller.refresh();
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.adminResetPasswordFailed,
        );
    }
  }

  void _confirmRoleChange(AppUser user, UserRole newRole) {
    final granting = newRole == UserRole.admin;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          granting
              ? AppLocalizations.of(context)!.adminGrantAdminTitle
              : AppLocalizations.of(context)!.adminRevokeAdminTitle,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          granting
              ? AppLocalizations.of(
                  context,
                )!.adminGrantAdminBody(user.displayName, user.username)
              : AppLocalizations.of(
                  context,
                )!.adminRevokeAdminBody(user.displayName, user.username),
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textPrimary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: granting
                  ? AppColors.brandBlue
                  : AppColors.unreadRed,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _updateRole(user, newRole);
            },
            child: Text(
              granting
                  ? AppLocalizations.of(context)!.adminGrant
                  : AppLocalizations.of(context)!.adminRevoke,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _updateRole(AppUser user, UserRole newRole) async {
    try {
      await ref.read(adminUserRepositoryProvider).updateRole(user.id, newRole);
      if (mounted) {
        AppToast.show(
          context,
          newRole == UserRole.admin
              ? AppLocalizations.of(
                  context,
                )!.adminGrantedToast(user.displayName)
              : AppLocalizations.of(
                  context,
                )!.adminRevokedToast(user.displayName),
        );
      }
      await _controller.refresh();
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.adminChangeRoleFailed,
        );
    }
  }

  /// Hỏi server xem người này đang làm trưởng nhóm nào trước khi mở hộp thoại:
  /// chuyển quyền trưởng nhóm là hệ quả duy nhất của việc khoá mà mở khoá không
  /// hoàn tác được, nên admin phải thấy nó trước khi bấm chứ không phải sau.
  ///
  /// Hỏi hỏng thì vẫn cho khoá — server tự chọn người kế nhiệm như trước, thà vậy
  /// còn hơn chặn admin khoá một tài khoản đang cần khoá gấp.
  Future<void> _confirmDeactivateUser(AppUser user) async {
    // Hộp thoại mở ngay, KHÔNG chờ API: nó tự tải danh sách nhóm bên trong. Chờ
    // xong mới mở thì máy chủ chậm biến cú bấm thành mười lăm giây im lặng.
    final decision = await showDeactivateUserDialog(
      context: context,
      displayName: user.displayName,
      username: user.username,
      ownedRooms: ref.read(adminUserRepositoryProvider).listOwnedRooms(user.id),
    );
    if (decision == null) return;

    await _deactivateUser(user, decision.successorByRoomId);
  }

  Future<void> _deactivateUser(
    AppUser user,
    Map<String, String> successorByRoomId,
  ) async {
    try {
      await ref
          .read(adminUserRepositoryProvider)
          .deactivateUser(user.id, successorByRoomId: successorByRoomId);
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.adminLockedToast(user.displayName),
        );
      }
      await _controller.refresh();
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.adminLockFailed,
        );
    }
  }
}

const _adminBadge = _Badge(
  text: 'Admin',
  color: AppColors.brandBlue,
  background: AppColors.brandBlueSoft,
);

/// Tài khoản đăng nhập bằng danh bạ công ty (feature 041).
_Badge get _ldapBadge => _Badge(
  text: currentL10n().authSourceLdapBadge,
  color: AppColors.textSecondary,
  background: AppColors.paneAltBg,
);

_Badge get _lockedBadge => _Badge(
  text: currentL10n().adminFilterLocked,
  color: AppColors.unreadRed,
  background: Color(0x1AE53935),
);

enum _RowAction {
  resetPassword,
  resetTwoFactor,
  exportData,
  eraseData,
  grantAdmin,
  revokeAdmin,
  deactivate,
  reactivate,
}

class _ColumnLabel extends StatelessWidget {
  final String text;
  const _ColumnLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
      fontSize: 12,
    ),
  );
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  final Color background;

  const _Badge({
    required this.text,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
