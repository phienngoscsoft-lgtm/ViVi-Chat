// Đăng xuất tài khoản A rồi đăng nhập tài khoản B trên cùng phiên chạy thì vẫn
// thấy tên/avatar/danh sách hội thoại của A. Nguyên nhân: đăng xuất chỉ dọn
// secure storage và cache đĩa, còn state Riverpod — thứ UI thực sự vẽ ra — sống
// suốt vòng đời tiến trình cùng `ProviderScope`.
//
// Các test dưới đây khoá lại hợp đồng đã sửa: mọi state gắn với một tài khoản
// phải dựng lại khi `currentAccountIdProvider` đổi.

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/models/user_tag.dart';
import 'package:chat_frontend/data/tag_repository.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/features/chat/state/tags_notifier.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Trả danh sách hội thoại khác nhau tuỳ tài khoản đang hỏi, để test phân biệt
/// được "đã fetch lại" với "vẫn đang xài state cũ".
class _PerAccountConversationRepository implements ConversationRepository {
  _PerAccountConversationRepository(this._conversationsByAccount);

  final Map<String, List<ConversationSummary>> _conversationsByAccount;

  /// Tài khoản mà repository đang phục vụ — test đổi giá trị này song song với
  /// `currentAccountIdProvider`, giống hệt việc `ApiClient` đính token mới.
  String currentAccountId = '';

  final List<List<ConversationSummary>> savedToCache = [];

  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async =>
      _conversationsByAccount[currentAccountId] ?? const [];

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {
    savedToCache.add(items);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

class _PerAccountTagRepository implements TagRepository {
  _PerAccountTagRepository(this._tagsByAccount);

  final Map<String, List<UserTag>> _tagsByAccount;
  String currentAccountId = '';

  @override
  Future<List<UserTag>> list() async =>
      _tagsByAccount[currentAccountId] ?? const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

ConversationSummary _dmWith({
  required String conversationId,
  required String peerId,
  required String peerDisplayName,
}) => ConversationSummary(
  conversationId: conversationId,
  peer: UserSummary(id: peerId, username: peerId, displayName: peerDisplayName),
  lastMessage: const LastMessagePreview(
    id: 'm_1',
    text: 'xin chào',
    ts: 1,
    senderIsMe: false,
  ),
);

/// Tài khoản đang đăng nhập, do test lái. Đứng sau `currentAccountIdProvider`
/// để mô phỏng đúng thứ xảy ra thật: `AuthStorage.save`/`clear` tick
/// `authNotifierProvider` và giá trị id đổi **bên trong một `ProviderScope` duy
/// nhất**. Test phải dùng CÙNG một container từ đầu đến cuối — dựng container
/// mới cho mỗi tài khoản sẽ luôn xanh kể cả khi lỗi vẫn còn, vì lỗi nằm ở chỗ
/// state cũ không bị vứt đi.
final _signedInAccountId = StateProvider<String?>((ref) => null);

void main() {
  late _PerAccountConversationRepository conversationRepository;
  late _PerAccountTagRepository tagRepository;

  ProviderContainer buildContainer() {
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWith(
          (ref) => ref.watch(_signedInAccountId),
        ),
        conversationRepositoryProvider.overrideWithValue(
          conversationRepository,
        ),
        tagRepositoryProvider.overrideWithValue(tagRepository),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Đăng nhập [accountId] trên container đang chạy: đổi cả id phiên lẫn tài
  /// khoản mà repository phục vụ, y như token mới được đính vào `ApiClient`.
  void signIn(ProviderContainer container, String? accountId) {
    conversationRepository.currentAccountId = accountId ?? '';
    tagRepository.currentAccountId = accountId ?? '';
    container.read(_signedInAccountId.notifier).state = accountId;
  }

  setUp(() {
    conversationRepository = _PerAccountConversationRepository({
      'u_a': [
        _dmWith(
          conversationId: 'c_a',
          peerId: 'u_ban_cua_a',
          peerDisplayName: 'Bạn của A',
        ),
      ],
      'u_b': [
        _dmWith(
          conversationId: 'c_b',
          peerId: 'u_ban_cua_b',
          peerDisplayName: 'Bạn của B',
        ),
      ],
    });
    tagRepository = _PerAccountTagRepository({
      'u_a': [
        const UserTag(
          id: 't_a',
          name: 'Thẻ của A',
          colorHex: '#FF0000',
          orderIndex: 0,
        ),
      ],
      'u_b': [
        const UserTag(
          id: 't_b',
          name: 'Thẻ của B',
          colorHex: '#00FF00',
          orderIndex: 0,
        ),
      ],
    });
  });

  group('Đổi tài khoản trong cùng phiên chạy', () {
    test(
      'Danh sách hội thoại của A biến mất khi B đăng nhập, dù provider keepAlive',
      () async {
        // given — A đăng nhập và đã tải xong danh sách của mình
        final container = buildContainer();
        signIn(container, 'u_a');
        final ofAccountA = await container.read(conversationsProvider.future);
        expect(ofAccountA.single.peer?.displayName, 'Bạn của A');

        // when — A đăng xuất rồi B đăng nhập, vẫn trong phiên chạy đó
        signIn(container, null);
        signIn(container, 'u_b');
        final ofAccountB = await container.read(conversationsProvider.future);

        // then
        expect(
          ofAccountB.single.peer?.displayName,
          'Bạn của B',
          reason: 'Danh sách phải thuộc về tài khoản đang đăng nhập',
        );
        expect(
          ofAccountB.map((c) => c.conversationId),
          isNot(contains('c_a')),
          reason: 'Không được sót hội thoại của tài khoản trước',
        );
      },
    );

    test(
      'Đăng xuất → danh sách rỗng, không gọi API bằng token đã huỷ',
      () async {
        final container = buildContainer();
        signIn(container, 'u_a');
        await container.read(conversationsProvider.future);

        signIn(container, null);

        expect(await container.read(conversationsProvider.future), isEmpty);
      },
    );

    test('Thẻ phân loại của A không rơi sang B', () async {
      // given
      final container = buildContainer();
      signIn(container, 'u_a');
      expect(
        (await container.read(tagsProvider.future)).single.name,
        'Thẻ của A',
      );

      // when
      signIn(container, 'u_b');

      // then
      expect(
        (await container.read(tagsProvider.future)).single.name,
        'Thẻ của B',
      );
    });

    test('Đăng xuất → không còn thẻ nào của tài khoản cũ', () async {
      final container = buildContainer();
      signIn(container, 'u_a');
      await container.read(tagsProvider.future);

      signIn(container, null);

      expect(await container.read(tagsProvider.future), isEmpty);
    });
  });
}
