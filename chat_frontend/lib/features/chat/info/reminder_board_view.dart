import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/appointment_repository.dart';
import '../../../data/models/appointment.dart';
import '../../../data/models/conversation_info.dart';
import '../../../services/auth_storage.dart';
import '../widgets/appointment_calendar_tile.dart';
import '../widgets/appointment_context_menu.dart';
import '../widgets/appointment_detail_dialog.dart';
import '../widgets/appointment_dialog.dart';
import 'conversation_info_state.dart';

/// Subview "Nhắc hẹn" (Reminder board) hiển thị **bên trong** panel thông tin
/// hội thoại (không phải màn full-screen). Liệt kê nhắc hẹn sắp tới / đã qua,
/// cho tạo mới, sửa, huỷ. Tham chiếu Zalo.
class ReminderBoardView extends ConsumerStatefulWidget {
  final String peerId;
  final String conversationId;

  const ReminderBoardView({
    super.key,
    required this.peerId,
    required this.conversationId,
  });

  @override
  ConsumerState<ReminderBoardView> createState() => _ReminderBoardViewState();
}

class _ReminderBoardViewState extends ConsumerState<ReminderBoardView> {
  bool _loading = true;
  String? _error;
  List<Appointment> _items = const [];

  /// Chỉ gửi `conversationId` khi hội thoại đã tồn tại phía server. DM chưa có
  /// tin nhắn nào mang dm-key tổng hợp — id đó backend không tra được (404), nên
  /// gửi `peerId` để backend tự resolve (và tạo conversation khi lưu nhắc hẹn).
  String? get _apiConversationId =>
      ConversationInfo.isRealConversationId(widget.conversationId)
      ? widget.conversationId
      : null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _close() => ref.read(reminderBoardOpenProvider.notifier).state = false;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(appointmentRepositoryProvider);
      final list = await repo.listAppointments(
        conversationId: _apiConversationId,
        peerId: _apiConversationId == null ? widget.peerId : null,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context)!.remindersLoadFailed;
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final myId = ref.read(myUserIdProvider).valueOrNull ?? '';
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AppointmentDialog(myUserId: myId),
    );
    if (result == null) return;
    try {
      await ref
          .read(appointmentRepositoryProvider)
          .createAppointment(
            conversationId: _apiConversationId,
            peerId: _apiConversationId == null ? widget.peerId : null,
            title: result['title'] as String,
            appointmentTime: result['appointmentTime'] as int,
            repeatType: result['repeatType'] as String,
            remindAll: result['remindAll'] as bool,
            assigneeIds: (result['assigneeIds'] as List).cast<String>(),
          );
      await _load();
    } catch (e) {
      if (mounted)
        AppToast.show(
          context,
          AppLocalizations.of(context)!.appointmentCreateFailedShort,
        );
    }
  }

  Future<void> _edit(Appointment appointment) async {
    final myId = ref.read(myUserIdProvider).valueOrNull ?? '';
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          AppointmentDialog(existingAppointment: appointment, myUserId: myId),
    );
    if (result == null) return;
    try {
      await ref
          .read(appointmentRepositoryProvider)
          .updateAppointment(
            appointment.id,
            title: result['title'] as String,
            appointmentTime: result['appointmentTime'] as int,
            repeatType: result['repeatType'] as String,
            remindAll: result['remindAll'] as bool,
            assigneeIds: (result['assigneeIds'] as List).cast<String>(),
          );
      await _load();
      if (mounted)
        AppToast.show(
          context,
          AppLocalizations.of(context)!.appointmentUpdated,
        );
    } catch (e) {
      if (mounted)
        AppToast.show(
          context,
          AppLocalizations.of(context)!.appointmentUpdateFailedShort,
        );
    }
  }

  Future<void> _cancel(Appointment appointment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.cancelAppointment),
        content: Text(
          AppLocalizations.of(
            context,
          )!.cancelNamedAppointment(appointment.title),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(context)!.no),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(AppLocalizations.of(context)!.cancelAppointmentShort),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(appointmentRepositoryProvider)
          .cancelAppointment(appointment.id);
      await _load();
    } catch (e) {
      if (mounted)
        AppToast.show(
          context,
          AppLocalizations.of(context)!.appointmentCancelFailedShort,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _header(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.back,
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            onPressed: _close,
          ),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.appointment,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.createAppointment,
            icon: const Icon(Icons.add, size: 22),
            onPressed: _create,
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _ErrorRetry(message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return _EmptyState(onCreate: _create);
    }

    final myId = ref.watch(myUserIdProvider).valueOrNull ?? '';
    final upcoming = _items.where((a) => a.status == 'active').toList();
    final past = _items.where((a) => a.status != 'active').toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          if (upcoming.isNotEmpty) ...[
            _sectionHeader(
              AppLocalizations.of(context)!.appointmentUpcomingStatus,
            ),
            ...upcoming.map((a) => _tile(a, myId)),
          ],
          if (past.isNotEmpty) ...[
            _sectionHeader(AppLocalizations.of(context)!.pastSection),
            ...past.map((a) => _tile(a, myId)),
          ],
        ],
      ),
    );
  }

  Widget _sectionHeader(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: AppColors.textSecondary,
      ),
    ),
  );

  Widget _tile(Appointment appointment, String myId) {
    // Chỉ người tạo mới sửa / huỷ được, và chỉ khi nhắc hẹn còn hiệu lực —
    // nhắc hẹn của người khác hoặc đã qua thì không có menu ngữ cảnh.
    final canManage =
        appointment.creatorId == myId && appointment.status == 'active';
    return AppointmentCalendarTile(
      appointment: appointment,
      onTap: () => _showDetail(appointment, myId),
      onMenuRequested: canManage
          ? (position) => _showContextMenu(appointment, position)
          : null,
    );
  }

  Future<void> _showContextMenu(
    Appointment appointment,
    Offset globalPosition,
  ) async {
    final action = await showAppointmentContextMenu(
      context,
      globalPosition: globalPosition,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case AppointmentMenuAction.edit:
        await _edit(appointment);
      case AppointmentMenuAction.cancel:
        await _cancel(appointment);
    }
  }

  /// Chi tiết mở dạng hộp thoại; sửa / huỷ được chọn ở đó rồi quay về đây thực
  /// hiện, nên danh sách luôn tự nạp lại sau thao tác.
  Future<void> _showDetail(Appointment appointment, String myId) async {
    final action = await AppointmentDetailDialog.show(
      context,
      appointment: appointment,
      myUserId: myId,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case AppointmentDetailAction.edit:
        await _edit(appointment);
      case AppointmentDetailAction.cancel:
        await _cancel(appointment);
    }
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyState({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_note_outlined,
              size: 96,
              color: AppColors.brandBlue.withValues(alpha: 0.25),
            ),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context)!.noRemindersShared,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.alarm_add, size: 18),
                label: Text(AppLocalizations.of(context)!.createAppointment),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandBlue.withValues(alpha: 0.15),
                  foregroundColor: AppColors.brandBlue,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorRetry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context)!.retry),
          ),
        ],
      ),
    );
  }
}
