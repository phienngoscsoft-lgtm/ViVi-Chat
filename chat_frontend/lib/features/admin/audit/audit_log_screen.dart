import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/errors/user_facing_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/audit_repository.dart';
import '../../../data/models/audit_event.dart';
import '../../../l10n/app_localizations.dart';

/// Màn "Nhật ký hoạt động" của admin (feature 042): sự kiện mới nhất trước,
/// lọc theo loại, tải thêm theo trang.
class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const AuditLogScreen()));

  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

/// Các loại sự kiện admin lọc được — khớp enum `AuditAction` ở backend.
const auditActionFilters = [
  'LOGIN_SUCCEEDED',
  'LOGIN_FAILED',
  'PASSWORD_CHANGED',
  'USER_CREATED',
  'USER_UPDATED',
  'USER_PASSWORD_RESET',
  'USER_ROLE_CHANGED',
  'USER_DEACTIVATED',
  'USER_REACTIVATED',
  'TWO_FACTOR_ENABLED',
  'TWO_FACTOR_DISABLED',
  'TWO_FACTOR_RESET',
  'TWO_FACTOR_RECOVERY_CODE_USED',
  'MESSAGES_EXPIRED',
  'USER_DATA_EXPORTED',
  'USER_DATA_ERASED',
];

/// Tên loại sự kiện cho người đọc; loại lạ (máy chủ mới hơn app) giữ nguyên mã.
String auditActionLabel(AppLocalizations l10n, String action) =>
    switch (action) {
      'LOGIN_SUCCEEDED' => l10n.auditActionLoginSucceeded,
      'LOGIN_FAILED' => l10n.auditActionLoginFailed,
      'PASSWORD_CHANGED' => l10n.auditActionPasswordChanged,
      'USER_CREATED' => l10n.auditActionUserCreated,
      'USER_UPDATED' => l10n.auditActionUserUpdated,
      'USER_PASSWORD_RESET' => l10n.auditActionUserPasswordReset,
      'USER_ROLE_CHANGED' => l10n.auditActionUserRoleChanged,
      'USER_DEACTIVATED' => l10n.auditActionUserDeactivated,
      'USER_REACTIVATED' => l10n.auditActionUserReactivated,
      'TWO_FACTOR_ENABLED' => l10n.auditActionTwoFactorEnabled,
      'TWO_FACTOR_DISABLED' => l10n.auditActionTwoFactorDisabled,
      'TWO_FACTOR_RESET' => l10n.auditActionTwoFactorReset,
      'TWO_FACTOR_RECOVERY_CODE_USED' =>
        l10n.auditActionTwoFactorRecoveryCodeUsed,
      'MESSAGES_EXPIRED' => l10n.auditActionMessagesExpired,
      'USER_DATA_EXPORTED' => l10n.auditActionUserDataExported,
      'USER_DATA_ERASED' => l10n.auditActionUserDataErased,
      _ => action,
    };

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  static const _pageSize = 50;
  static final _timeFormat = DateFormat('dd/MM/yyyy HH:mm:ss');

  final List<AuditEvent> _events = [];
  String? _actionFilter;
  int _total = 0;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _events.clear();
      _total = 0;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(auditRepositoryProvider)
          .listEvents(
            action: _actionFilter,
            limit: _pageSize,
            offset: _events.length,
          );
      if (!mounted) return;
      setState(() {
        _events.addAll(page.items);
        _total = page.total;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.paneAltBg,
      appBar: AppBar(
        backgroundColor: AppColors.brandBlue,
        foregroundColor: Colors.white,
        title: Text(l10n.auditLogTitle),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              l10n.auditLogDescription,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: _buildActionFilter(l10n),
          ),
          Expanded(child: _buildList(l10n)),
        ],
      ),
    );
  }

  Widget _buildActionFilter(AppLocalizations l10n) {
    return DropdownButtonFormField<String?>(
      initialValue: _actionFilter,
      isExpanded: true,
      decoration: const InputDecoration(
        isDense: true,
        border: OutlineInputBorder(),
        filled: true,
        fillColor: Colors.white,
      ),
      items: [
        DropdownMenuItem<String?>(child: Text(l10n.auditFilterAll)),
        for (final action in auditActionFilters)
          DropdownMenuItem<String?>(
            value: action,
            child: Text(auditActionLabel(l10n, action)),
          ),
      ],
      onChanged: (value) {
        _actionFilter = value;
        _reload();
      },
    );
  }

  Widget _buildList(AppLocalizations l10n) {
    if (_events.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_events.isEmpty && _error != null) {
      return Center(child: Text(friendlyErrorMessage(_error)));
    }
    if (_events.isEmpty) {
      return Center(
        child: Text(
          l10n.auditEmpty,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    final hasMore = _events.length < _total;
    return ListView.separated(
      itemCount: _events.length + (hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        if (index == _events.length) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: _loadMore,
                      child: Text(l10n.auditLoadMore),
                    ),
            ),
          );
        }
        return _AuditEventTile(
          event: _events[index],
          timeText: _timeFormat.format(_events[index].occurredAt),
        );
      },
    );
  }
}

class _AuditEventTile extends StatelessWidget {
  const _AuditEventTile({required this.event, required this.timeText});

  final AuditEvent event;
  final String timeText;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final who = event.actorUsername ?? '-';
    final target = event.targetLabel == null ? '' : ' → ${event.targetLabel}';
    final secondLine = [
      timeText,
      if (event.ipAddress != null) event.ipAddress!,
      if (event.detail != null) event.detail!,
    ].join(' · ');
    return Container(
      color: Colors.white,
      child: ListTile(
        leading: Icon(
          event.succeeded ? Icons.check_circle_outline : Icons.error_outline,
          color: event.succeeded ? Colors.green : AppColors.unreadRed,
        ),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: auditActionLabel(l10n, event.action),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              TextSpan(text: '  $who$target'),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          secondLine,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    );
  }
}
