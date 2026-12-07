import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/user_facing_error.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/api_client.dart';
import '../../l10n/app_localizations.dart';
import 'call_controller.dart';

/// Bắt đầu cuộc gọi từ một nút trên giao diện rồi mở màn hình gọi; mọi lỗi
/// được báo bằng toast trên [context].
///
/// DM truyền [peerId], nhóm truyền [conversationId] (đúng một trong hai).
/// Dùng chung cho header khung chat và popup hồ sơ để cùng một lỗi (máy bận,
/// thiếu quyền micro…) luôn ra cùng một câu.
Future<void> startCallAndOpenScreen(
  BuildContext context, {
  String? peerId,
  String? conversationId,
  required bool video,
  required String peerName,
  String? peerAvatarUrl,
}) async {
  assert((peerId == null) != (conversationId == null));
  final controller = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(callControllerProvider.notifier);
  final router = GoRouter.of(context);
  try {
    final started = await controller.startCall(
      conversationId: conversationId,
      peerId: peerId,
      video: video,
      peerName: peerName,
      peerAvatarUrl: peerAvatarUrl,
    );
    if (started) router.push('/call');
  } on CallPermissionDeniedException {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    AppToast.show(
      context,
      video ? l10n.callPermissionCameraMic : l10n.callPermissionMic,
    );
  } on ApiException catch (e) {
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final label = switch (e.code) {
      'CALLEE_BUSY' => l10n.callCalleeBusy,
      'CALLER_BUSY' => l10n.callCallerBusy,
      'CALL_FULL' => l10n.callFull,
      _ => l10n.callFailedWith(e.message),
    };
    AppToast.show(context, label);
  } catch (e) {
    if (!context.mounted) return;
    showErrorToast(
      context,
      e,
      action: AppLocalizations.of(context)!.callFailed,
    );
  }
}
