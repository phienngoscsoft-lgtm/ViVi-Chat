import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/user_facing_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/models/conversation_info.dart';
import '../../data/models/profile_cover.dart';
import '../../data/models/user.dart';
import '../../data/user_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_storage.dart';
import '../call/start_call_action.dart';
import '../chat/info/conversation_info_state.dart';
import '../chat/info/media_item_viewer.dart';
import '../chat/info/widgets/edit_nickname_dialog.dart';
import '../chat/info/widgets/media_grid.dart';
import '../chat/state/conversations_notifier.dart';
import '../chat/state/sender_profiles_state.dart';
import '../chat/state/user_presence_state.dart';
import '../chat/widgets/avatar_with_presence.dart';
import 'account_info_modal.dart';
import 'widgets/flow_header.dart';
import 'widgets/profile_cover_band.dart';
import 'widgets/viewable_profile_image.dart';

/// Tự huỷ khi popup đóng: mỗi lần mở là một lần tải hồ sơ mới, nên người xem
/// thấy ngay ảnh bìa / avatar / chức danh vừa được đổi mà không cần realtime.
final peerProfileProvider = FutureProvider.autoDispose.family<AppUser, String>((
  ref,
  userId,
) async {
  return ref.watch(userRepositoryProvider).fetchUserProfile(userId);
});

/// Hội thoại 1-1 đã có với [peerId] (đã có tin nhắn) và tên mà người xem đang
/// thấy cho người đó — đã áp tên gợi nhớ. Null khi hai người chưa từng nhắn.
///
/// Chỉ tra danh sách hội thoại trong RAM, cố ý không gọi API "info theo peer":
/// API đó tạo hội thoại nếu chưa có, mà mở hồ sơ thì không được để lại dấu vết.
typedef _DmLink = ({String conversationId, String displayName});

final _dmLinkProvider = Provider.autoDispose.family<_DmLink?, String>((
  ref,
  peerId,
) {
  final conversations = ref.watch(conversationsProvider).valueOrNull;
  if (conversations == null) return null;
  for (final conversation in conversations) {
    final peer = conversation.peer;
    if (peer?.id != peerId) continue;
    if (!ConversationInfo.isRealConversationId(conversation.conversationId)) {
      continue;
    }
    return (
      conversationId: conversation.conversationId,
      displayName: peer!.displayName,
    );
  }
  return null;
});

/// Việc người dùng chọn trong popup mà phải làm SAU khi popup đóng — bằng
/// context của nơi mở popup, vì context của popup không còn khi đó.
sealed class _FollowUp {
  const _FollowUp();
}

class _OpenChat extends _FollowUp {
  const _OpenChat();
}

class _StartVoiceCall extends _FollowUp {
  const _StartVoiceCall({required this.peerName, this.peerAvatarUrl});

  final String peerName;
  final String? peerAvatarUrl;
}

/// Popup "Thông tin tài khoản" của một người khác — kiểu Zalo: ảnh bìa, avatar,
/// tên (+ đổi tên gợi nhớ), nút Gọi điện / Nhắn tin, thông tin công việc và
/// vài ảnh gần nhất trong hội thoại 1-1.
class PeerProfileDialog extends ConsumerWidget {
  const PeerProfileDialog._({required this.peerId});

  final String peerId;

  static const double _maxWidth = 400;
  static const double _avatarCallSize = 96;

  /// Mở hồ sơ của [peerId]. Bấm vào chính mình → mở hồ sơ của tôi (có sửa
  /// được) thay vì bản chỉ-xem dành cho người khác.
  static Future<void> show(
    BuildContext context, {
    required String peerId,
  }) async {
    final myId = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(myUserIdProvider).valueOrNull;
    if (myId == peerId) {
      await AccountInfoModal.show(context);
      return;
    }

    final followUp = await showDialog<_FollowUp>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => PeerProfileDialog._(peerId: peerId),
    );
    if (followUp == null || !context.mounted) return;
    switch (followUp) {
      case _OpenChat():
        GoRouter.of(context).go('/chat/$peerId');
      case _StartVoiceCall(:final peerName, :final peerAvatarUrl):
        await startCallAndOpenScreen(
          context,
          peerId: peerId,
          video: false,
          peerName: peerName,
          peerAvatarUrl: peerAvatarUrl,
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(peerProfileProvider(peerId));
    final l10n = AppLocalizations.of(context)!;
    final screenHeight = MediaQuery.sizeOf(context).height;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _maxWidth,
          maxHeight: screenHeight * 0.9,
        ),
        child: Material(
          color: AppColors.paneBg,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AvatarFlowHeader(
                title: l10n.accountInfo,
                onClose: () => Navigator.of(context).pop(),
              ),
              Flexible(
                child: profileAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 80),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      l10n.errorLoadingProfile(friendlyErrorMessage(e)),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  data: (user) => _ProfileBody(user: user),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dmLink = ref.watch(_dmLinkProvider(user.id));
    final isOnline = ref.watch(
      userPresenceProvider.select((presence) => presence.isOnline(user.id)),
    );
    final displayName = dmLink?.displayName ?? user.displayName;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CoverWithIdentity(
            user: user,
            displayName: displayName,
            isOnline: isOnline,
            onEditNickname: () => _editNickname(context, ref, dmLink),
            canEditNickname: dmLink != null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: _ActionButtons(
              // Tài khoản đã khoá không nhận được cuộc gọi — ẩn nút thay vì để
              // người dùng bấm rồi mới báo lỗi.
              onCall: user.active
                  ? () => Navigator.of(context).pop(
                      _StartVoiceCall(
                        peerName: displayName,
                        peerAvatarUrl: user.avatar?.urlForSize(
                          PeerProfileDialog._avatarCallSize,
                        ),
                      ),
                    )
                  : null,
              onMessage: () => Navigator.of(context).pop(const _OpenChat()),
            ),
          ),
          const _SectionDivider(),
          _PersonalInfoSection(user: user),
          if (dmLink != null)
            _RecentPhotosSection(conversationId: dmLink.conversationId),
        ],
      ),
    );
  }

  void _editNickname(BuildContext context, WidgetRef ref, _DmLink? dmLink) {
    if (dmLink == null) {
      // Tên gợi nhớ lưu theo hội thoại phía server — chưa nhắn thì chưa có chỗ
      // lưu (giống nút bút chì ở panel Thông tin).
      AppToast.show(context, AppLocalizations.of(context)!.needFirstMessage);
      return;
    }
    editNicknameWithFeedback(
      context,
      ref,
      conversationId: dmLink.conversationId,
      targetUserId: user.id,
      currentName: dmLink.displayName,
    );
  }
}

class _CoverWithIdentity extends StatelessWidget {
  const _CoverWithIdentity({
    required this.user,
    required this.displayName,
    required this.isOnline,
    required this.onEditNickname,
    required this.canEditNickname,
  });

  final AppUser user;
  final String displayName;
  final bool isOnline;
  final VoidCallback onEditNickname;
  final bool canEditNickname;

  static const double _avatarSize = 80;
  static const double _avatarBorder = 3;
  static const double _sidePadding = 16;
  static const double _identityGap = 12;

  /// Khối tên lùi xuống [_identityTopGap] so với mép dưới ảnh bìa.
  static const double _identityTopGap = 4;

  @override
  Widget build(BuildContext context) {
    final avatarUrl = ViewableProfileImage.avatarUrlOf(user.avatar);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Ảnh bìa lưu đúng 3:1 — giữ đúng tỉ lệ để không bị cắt thêm lần nữa.
        AspectRatio(
          aspectRatio: ProfileCover.aspectRatio,
          child: Stack(
            // Avatar trồi nửa dưới ra khỏi ảnh bìa (kiểu Zalo); phần trồi ra
            // nằm trong khoảng cao tối thiểu của khối tên bên dưới.
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ViewableProfileImage(
                  url: ViewableProfileImage.coverUrlOf(user.cover),
                  title: displayName,
                  child: ProfileCoverBand(cover: user.cover),
                ),
              ),
              Positioned(
                left: _sidePadding,
                bottom: -(_avatarSize / 2 + _avatarBorder),
                child: ViewableProfileImage(
                  url: avatarUrl,
                  title: displayName,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.paneBg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.paneBg,
                        width: _avatarBorder,
                      ),
                    ),
                    child: AvatarWithPresence(
                      displayName: displayName,
                      seed: user.id,
                      avatar: user.avatar,
                      size: _avatarSize,
                      isOnline: isOnline,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _sidePadding),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Nửa dưới avatar được vẽ trồi ra ngoài khung ảnh bìa, mà Stack
              // chỉ nhận chạm trong khung của nó → ô trong suốt này nhận chạm
              // thay cho nửa dưới đó. Phải nằm sát mép ảnh bìa: tâm avatar ở
              // đúng mép đó, hở một khe là bấm giữa avatar không ăn.
              ViewableProfileImage(
                url: avatarUrl,
                title: displayName,
                child: const SizedBox(
                  width: _avatarSize + _avatarBorder * 2,
                  height: _avatarSize / 2 + _avatarBorder,
                ),
              ),
              const SizedBox(width: _identityGap),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: _identityTopGap),
                  child: _NameWithNicknameButton(
                    displayName: displayName,
                    username: user.username,
                    onEditNickname: onEditNickname,
                    canEditNickname: canEditNickname,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NameWithNicknameButton extends StatelessWidget {
  const _NameWithNicknameButton({
    required this.displayName,
    required this.username,
    required this.onEditNickname,
    required this.canEditNickname,
  });

  final String displayName;
  final String username;
  final VoidCallback onEditNickname;
  final bool canEditNickname;

  static const double _editButtonSize = 28;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: canEditNickname
                  ? l10n.editNicknameTooltip
                  : l10n.needFirstMessage,
              onPressed: onEditNickname,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(
                width: _editButtonSize,
                height: _editButtonSize,
              ),
              icon: Icon(
                Icons.edit_outlined,
                size: 16,
                color: canEditNickname
                    ? AppColors.textSecondary
                    : AppColors.textSecondary.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
        Text(
          '@$username',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({required this.onCall, required this.onMessage});

  /// Null = ẩn nút gọi (tài khoản đã khoá).
  final VoidCallback? onCall;
  final VoidCallback onMessage;

  static const double _height = 40;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
    );
    return Row(
      children: [
        if (onCall != null) ...[
          Expanded(
            child: FilledButton(
              onPressed: onCall,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(_height),
                backgroundColor: AppColors.paneAltBg,
                foregroundColor: AppColors.textPrimary,
                shape: shape,
              ),
              child: Text(l10n.profileCallButton),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: FilledButton(
            onPressed: onMessage,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(_height),
              backgroundColor: AppColors.brandBlue,
              foregroundColor: Colors.white,
              shape: shape,
            ),
            child: Text(l10n.sendMessageButton),
          ),
        ),
      ],
    );
  }
}

class _PersonalInfoSection extends StatelessWidget {
  const _PersonalInfoSection({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Chỉ hiện trường admin đã nhập — không bịa giá trị mặc định cho trường
    // trống, người xem sẽ tưởng đó là thông tin thật.
    final rows = <(String, String)>[
      if (_hasText(user.department)) (l10n.department, user.department!),
      if (_hasText(user.jobTitle)) (l10n.jobTitle, user.jobTitle!),
      if (_hasText(user.workEmail)) (l10n.workEmail, user.workEmail!),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(l10n.profilePersonalInfo),
          const SizedBox(height: 4),
          if (!user.active) const _LockedAccountNotice(),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                l10n.profileNoPersonalInfo,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            for (final (label, value) in rows)
              _InfoRow(label: label, value: value),
        ],
      ),
    );
  }

  static bool _hasText(String? value) =>
      value != null && value.trim().isNotEmpty;
}

/// Tối đa 4 ảnh/video gần nhất của hội thoại 1-1 (ô cuối "•••" nếu còn nữa).
/// Không có ảnh nào → ẩn cả mục, không vẽ khung trống.
class _RecentPhotosSection extends ConsumerWidget {
  const _RecentPhotosSection({required this.conversationId});

  final String conversationId;

  static const int _maxThumbnails = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref
        .watch(conversationMediaProvider(conversationId))
        .valueOrNull;
    final items = page?.items ?? const [];
    // Phải watch (không chỉ read lúc bấm): provider tự huỷ khi không ai theo
    // dõi, read lúc bấm sẽ luôn rỗng → trình xem hiện id thô thay vì tên.
    final senderProfiles =
        ref.watch(senderProfilesProvider(conversationId)).valueOrNull ??
        const <String, SenderProfile>{};
    if (!items.any((item) => !item.isGif)) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionDivider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: _SectionTitle(l10n.profilePhotos),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: MediaGrid(
            items: items,
            maxItems: _maxThumbnails,
            markOverflow: true,
            onTap: (tapped) => openMediaItemViewer(
              context,
              items: items,
              tapped: tapped,
              headerTitle: l10n.profilePhotos,
              senderProfiles: senderProfiles,
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 8, thickness: 8, color: AppColors.paneAltBg);
  }
}

class _LockedAccountNotice extends StatelessWidget {
  const _LockedAccountNotice();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Icon(
            Icons.lock_person_outlined,
            size: 16,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            AppLocalizations.of(context)!.memberDeactivated,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  static const double _labelWidth = 100;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _labelWidth,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }
}
