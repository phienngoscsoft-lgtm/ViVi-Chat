import 'dart:async';

import 'package:chat_frontend/data/models/avatar.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/profile_cover.dart';
import 'package:chat_frontend/data/models/shared_item.dart' as shared;
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/presence_repository.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_state.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/features/chat/state/user_presence_state.dart';
import 'package:chat_frontend/features/chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/features/profile/peer_profile_dialog.dart';
import 'package:chat_frontend/features/profile/widgets/profile_cover_band.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _peerId = 'u_hue';
const _dmConversationId = 'c_dm_hue';

const _fullProfile = AppUser(
  id: _peerId,
  username: 'huevu',
  displayName: 'Vũ Thị Huệ',
  department: 'Phòng Kế toán',
  jobTitle: 'Kế toán trưởng',
  workEmail: 'hue@vivichat.vn',
);

const _emptyProfile = AppUser(
  id: _peerId,
  username: 'huevu',
  displayName: 'Vũ Thị Huệ',
);

ConversationSummary _dmWith({required String nickname}) => ConversationSummary(
  conversationId: _dmConversationId,
  peer: UserSummary(id: _peerId, username: 'huevu', displayName: nickname),
  lastMessage: const LastMessagePreview(
    id: 'm_1',
    text: 'vâng',
    ts: 1751932800000,
    senderIsMe: true,
  ),
);

Future<void> _openProfile(
  WidgetTester tester, {
  required AppUser profile,
  List<ConversationSummary> conversations = const [],
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => PeerProfileDialog.show(context, peerId: _peerId),
              child: const Text('Mở hồ sơ'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/chat/:peerId',
        builder: (_, state) =>
            Text('Màn chat với ${state.pathParameters['peerId']}'),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        peerProfileProvider.overrideWith((ref, userId) async => profile),
        myUserIdProvider.overrideWith((ref) async => 'u_me'),
        conversationsProvider.overrideWith(
          () => _StubConversationsNotifier(conversations),
        ),
        userPresenceProvider.overrideWith(
          (ref) => UserPresenceNotifier(
            repository: _StubPresenceRepository(),
            listenToAppLifecycle: false,
          ),
        ),
        conversationMediaProvider.overrideWith(_NoMediaNotifier.new),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
      ),
    ),
  );
  await tester.tap(find.text('Mở hồ sơ'));
  await tester.pumpAndSettle();
}

void main() {
  group('PeerProfileDialog — popup hồ sơ kiểu Zalo', () {
    group('Thông tin cá nhân', () {
      testWidgets(
        'Hồ sơ đủ trường → hiện phòng ban, chức danh, email đúng giá trị thật',
        (tester) async {
          await _openProfile(tester, profile: _fullProfile);

          expect(find.text('Thông tin cá nhân'), findsOneWidget);
          expect(find.text('Phòng Kế toán'), findsOneWidget);
          expect(find.text('Kế toán trưởng'), findsOneWidget);
          expect(find.text('hue@vivichat.vn'), findsOneWidget);
          expect(
            find.textContaining('NV-'),
            findsNothing,
            reason: 'Không được hiện mã nhân viên tự bịa từ hashCode',
          );
        },
      );

      testWidgets(
        'Hồ sơ chưa nhập trường nào → báo "Chưa cập nhật thông tin", không bịa giá trị mặc định',
        (tester) async {
          await _openProfile(tester, profile: _emptyProfile);

          expect(find.text('Chưa cập nhật thông tin'), findsOneWidget);
          expect(find.text('Phòng ban'), findsNothing);
          expect(find.textContaining('@company.com'), findsNothing);
        },
      );

      testWidgets(
        'Tài khoản đã khoá → ẩn nút "Gọi điện", hiện nhãn "Đã khoá"',
        (tester) async {
          await _openProfile(
            tester,
            profile: _fullProfile.copyWith(active: false),
          );

          expect(find.text('Gọi điện'), findsNothing);
          expect(find.text('Nhắn tin'), findsOneWidget);
          expect(find.text('Đã khoá'), findsOneWidget);
        },
      );
    });

    group('Tên hiển thị và tên gợi nhớ', () {
      testWidgets(
        'Đã có hội thoại 1-1 → hiện tên gợi nhớ người xem đã đặt thay vì tên gốc',
        (tester) async {
          await _openProfile(
            tester,
            profile: _fullProfile,
            conversations: [_dmWith(nickname: 'Cô Huệ')],
          );

          expect(find.text('Cô Huệ'), findsOneWidget);
          expect(find.text('Vũ Thị Huệ'), findsNothing);
        },
      );

      testWidgets(
        'Chưa từng nhắn tin → bấm bút chì báo cần gửi tin đầu tiên, không mở hộp đổi tên',
        (tester) async {
          await _openProfile(tester, profile: _fullProfile);

          await tester.tap(find.byIcon(Icons.edit_outlined));
          await tester.pump();

          expect(
            find.text('Hãy gửi tin nhắn đầu tiên để dùng tính năng này'),
            findsWidgets,
          );
          expect(find.text('Nhập tên gợi nhớ'), findsNothing);
          // Toast tự ẩn sau vài giây — chạy hết timer để test không treo.
          await tester.pumpAndSettle(const Duration(seconds: 5));
        },
      );
    });

    group('Nút hành động', () {
      testWidgets('Bấm "Nhắn tin" → đóng popup và mở khung chat với người đó', (
        tester,
      ) async {
        await _openProfile(tester, profile: _fullProfile);

        await tester.tap(find.text('Nhắn tin'));
        await tester.pumpAndSettle();

        expect(find.text('Thông tin tài khoản'), findsNothing);
        expect(find.text('Màn chat với $_peerId'), findsOneWidget);
      });
    });

    group('Bấm ảnh đại diện / ảnh bìa → mở trình xem ảnh', () {
      final withImages = _fullProfile.copyWith(
        avatar: Avatar.singleUrl(
          'http://localhost:9000/avatars/user/k/512.png',
        ),
        cover: const ProfileCover(
          regularUrl: 'http://localhost:9000/avatars/cover/k/720.jpg',
          largeUrl: 'http://localhost:9000/avatars/cover/k/1500.jpg',
        ),
      );
      final avatarInPopup = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(AvatarWithPresence),
      );

      testWidgets('Bấm giữa ảnh đại diện → mở trình xem ảnh', (tester) async {
        await _openProfile(tester, profile: withImages);

        await tester.tap(avatarInPopup);
        await tester.pump();

        expect(find.byType(MediaViewer), findsOneWidget);
      });

      testWidgets(
        'Bấm nửa dưới ảnh đại diện (phần trồi ra ngoài ảnh bìa) → vẫn mở trình xem',
        (tester) async {
          await _openProfile(tester, profile: withImages);

          // Điểm cách tâm 30px về phía dưới — nằm ngoài khung ảnh bìa.
          await tester.tapAt(
            tester.getCenter(avatarInPopup) + const Offset(0, 30),
          );
          await tester.pump();

          expect(find.byType(MediaViewer), findsOneWidget);
        },
      );

      testWidgets('Bấm ảnh bìa → mở trình xem ảnh', (tester) async {
        await _openProfile(tester, profile: withImages);

        await tester.tap(find.byType(ProfileCoverBand));
        await tester.pump();

        expect(find.byType(MediaViewer), findsOneWidget);
      });

      testWidgets('Chưa đặt ảnh đại diện / ảnh bìa → bấm vào không mở gì', (
        tester,
      ) async {
        await _openProfile(tester, profile: _fullProfile);

        await tester.tap(avatarInPopup);
        await tester.tap(find.byType(ProfileCoverBand));
        await tester.pump();

        expect(find.byType(MediaViewer), findsNothing);
      });
    });

    testWidgets(
      'Chưa có hội thoại 1-1 → không hiện mục "Hình ảnh" (không gọi API tạo hội thoại)',
      (tester) async {
        await _openProfile(tester, profile: _fullProfile);

        expect(find.text('Hình ảnh'), findsNothing);
      },
    );
  });
}

/// Danh sách hội thoại cố định cho từng test.
class _StubConversationsNotifier extends ConversationsNotifier {
  _StubConversationsNotifier(this._items);

  final List<ConversationSummary> _items;

  @override
  Future<List<ConversationSummary>> build() async => _items;
}

class _NoMediaNotifier extends ConversationMediaNotifier {
  @override
  FutureOr<shared.Page<shared.MediaItem>> build(String arg) =>
      const shared.Page<shared.MediaItem>(items: []);
}

class _StubPresenceRepository implements PresenceRepository {
  @override
  Future<PresenceSnapshot> fetchPresence(List<String> userIds) async =>
      PresenceSnapshot(
        presenceByUserId: const <String, UserPresence>{},
        serverTime: DateTime.now().toUtc(),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
