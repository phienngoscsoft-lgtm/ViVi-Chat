import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/models/user_tag.dart';
import 'package:chat_frontend/data/tag_repository.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/features/chat/tags/manage_tags_dialog.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/services/auth_storage.dart';

/// Feature 028 — widget test cho hộp thoại "Quản lý thẻ phân loại".
///
/// Cover: hiện danh sách thẻ · mở trang thêm thẻ · nút lưu chỉ bật khi có tên ·
/// xoá thẻ phải xác nhận và báo đúng số hội thoại bị ảnh hưởng.
void main() {
  late _FakeTagRepository tagRepo;

  setUp(() {
    tagRepo = _FakeTagRepository([
      const UserTag(
        id: 'tag_1',
        name: 'Khách hàng',
        colorHex: '#FF424E',
        orderIndex: 0,
      ),
      const UserTag(
        id: 'tag_2',
        name: 'Công việc',
        colorHex: '#FF9800',
        orderIndex: 1,
      ),
    ]);
  });

  Widget wrap({List<ConversationSummary> conversations = const []}) {
    return ProviderScope(
      overrides: [
        // Có người dùng đang đăng nhập — state gắn theo tài khoản (danh sách
        // hội thoại, thẻ) chỉ dựng khi biết chủ phiên.
        currentAccountIdProvider.overrideWithValue('u_me'),
        tagRepositoryProvider.overrideWithValue(tagRepo),
        conversationsProvider.overrideWith(
          () => _StubConversationsNotifier(conversations),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: const Scaffold(body: ManageTagsDialog()),
      ),
    );
  }

  testWidgets('Mở hộp thoại → liệt kê thẻ theo thứ tự đã lưu', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('Quản lý thẻ phân loại'), findsOneWidget);
    expect(find.text('Khách hàng'), findsOneWidget);
    expect(find.text('Công việc'), findsOneWidget);
  });

  testWidgets('Bấm "Thêm thẻ" → mở form, nút lưu tắt tới khi nhập tên', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Thêm thẻ'));
    await tester.pumpAndSettle();

    expect(find.text('Thêm thẻ mới'), findsOneWidget);
    final addButton = find.widgetWithText(FilledButton, 'Thêm thẻ');
    expect(
      tester.widget<FilledButton>(addButton).onPressed,
      isNull,
      reason: 'tên thẻ còn trống thì chưa lưu được',
    );

    await tester.enterText(find.byType(TextField), 'Đối tác');
    await tester.pump();

    expect(tester.widget<FilledButton>(addButton).onPressed, isNotNull);
  });

  testWidgets('Nhập tên rồi lưu → gọi repo tạo thẻ và quay lại danh sách', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Thêm thẻ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Đối tác');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Thêm thẻ'));
    await tester.pumpAndSettle();

    expect(tagRepo.createdNames, ['Đối tác']);
    expect(find.text('Quản lý thẻ phân loại'), findsOneWidget);
    expect(find.text('Đối tác'), findsOneWidget);
  });

  testWidgets('Xoá thẻ → hỏi xác nhận kèm số hội thoại sẽ bị bỏ phân loại', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(conversations: [_conversationWithTag('c_1', 'tag_1')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();

    expect(find.text('Xoá thẻ phân loại?'), findsOneWidget);
    expect(find.textContaining('1 hội thoại'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Xóa'));
    await tester.pumpAndSettle();
    // Chờ hết hai timer nền: debounce ghi cache danh sách hội thoại và toast
    // "Đã xoá thẻ" tự tắt — để test không kết thúc khi timer còn treo.
    await tester.pump(const Duration(seconds: 3));

    expect(tagRepo.deletedIds, ['tag_1']);
    expect(find.text('Khách hàng'), findsNothing);
  });

  testWidgets('Huỷ hộp thoại xác nhận → không xoá thẻ', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Hủy'));
    await tester.pumpAndSettle();

    expect(tagRepo.deletedIds, isEmpty);
    expect(find.text('Khách hàng'), findsOneWidget);
  });
}

ConversationSummary _conversationWithTag(String id, String tagId) {
  return ConversationSummary(
    conversationId: id,
    peer: const UserSummary(
      id: 'u_1',
      username: 'bob',
      displayName: 'Bob',
      avatar: null,
    ),
    lastMessage: const LastMessagePreview(
      id: 'm_1',
      text: 'hi',
      ts: 0,
      senderIsMe: false,
    ),
    assignedTagId: tagId,
  );
}

class _FakeTagRepository implements TagRepository {
  _FakeTagRepository(this._tags);

  final List<UserTag> _tags;
  final List<String> createdNames = [];
  final List<String> deletedIds = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<List<UserTag>> list() async => List.of(_tags);

  @override
  Future<UserTag> create({
    required String name,
    required String colorHex,
    List<String> conversationIds = const [],
  }) async {
    createdNames.add(name);
    final created = UserTag(
      id: 'tag_new',
      name: name,
      colorHex: colorHex,
      orderIndex: _tags.length,
    );
    _tags.add(created);
    return created;
  }

  @override
  Future<int> delete(String tagId) async {
    deletedIds.add(tagId);
    _tags.removeWhere((tag) => tag.id == tagId);
    return 1;
  }
}

/// Danh sách hội thoại cố định — test chỉ cần số hội thoại mang thẻ.
class _StubConversationsNotifier extends ConversationsNotifier {
  _StubConversationsNotifier(this._items);

  final List<ConversationSummary> _items;

  @override
  Future<List<ConversationSummary>> build() async => _items;
}
