import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/features/chat/state/conversation_ui_state.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeChatRepository implements ConversationRepository {
  String? assignedConversationId;
  String? assignedTag;
  int tagCallsCount = 0;

  @override
  Future<void> tagConversation(String conversationId, String? tag) async {
    assignedConversationId = conversationId;
    assignedTag = tag;
    tagCallsCount++;
  }

  @override
  Future<void> updateNickname(
    String conversationId,
    String targetUserId,
    String? nickname,
  ) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConversationUiNotifier Tests', () {
    late ProviderContainer container;
    late _FakeChatRepository fakeChatRepo;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      fakeChatRepo = _FakeChatRepository();
      container = ProviderContainer(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(fakeChatRepo),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    test('initial state is empty', () {
      final state = container.read(conversationUiProvider);
      expect(state.unreadOverride, isEmpty);
      expect(state.activeTab, ConversationTab.uuTien);
    });

    test('incrementUnread works correctly', () {
      final notifier = container.read(conversationUiProvider.notifier);

      notifier.incrementUnread('user_1', initialCount: 0);
      expect(
        container.read(conversationUiProvider).unreadOverride['user_1'],
        1,
      );

      notifier.incrementUnread('user_1', initialCount: 0);
      expect(
        container.read(conversationUiProvider).unreadOverride['user_1'],
        2,
      );
    });

    test('setTab changes the tab correctly', () {
      final notifier = container.read(conversationUiProvider.notifier);

      notifier.setTab(ConversationTab.khac);
      expect(
        container.read(conversationUiProvider).activeTab,
        ConversationTab.khac,
      );
    });

    test(
      'assignTag calls ChatRepository.tagConversation and invalidates provider',
      () async {
        final notifier = container.read(conversationUiProvider.notifier);

        await notifier.assignTag('chat_123', 'Gia đình');
        expect(fakeChatRepo.assignedConversationId, 'chat_123');
        expect(fakeChatRepo.assignedTag, 'Gia đình');
        expect(fakeChatRepo.tagCallsCount, 1);

        await notifier.assignTag('chat_123', null);
        expect(fakeChatRepo.assignedConversationId, 'chat_123');
        expect(fakeChatRepo.assignedTag, isNull);
        expect(fakeChatRepo.tagCallsCount, 2);
      },
    );

    test('filterByTag updates state correctly', () {
      final notifier = container.read(conversationUiProvider.notifier);

      notifier.filterByTag('Công việc');
      expect(
        container.read(conversationUiProvider).selectedFilterTag,
        'Công việc',
      );
      expect(
        container.read(conversationUiProvider).selectedFilterTags,
        contains('Công việc'),
      );

      notifier.filterByTag(null);
      expect(container.read(conversationUiProvider).selectedFilterTag, isNull);
      expect(
        container.read(conversationUiProvider).selectedFilterTags,
        isEmpty,
      );
    });

    test('new filtering methods work correctly', () {
      final notifier = container.read(conversationUiProvider.notifier);

      notifier.setFilterUnread(true);
      expect(container.read(conversationUiProvider).filterUnread, isTrue);

      notifier.toggleFilterTag('Bạn bè');
      expect(
        container.read(conversationUiProvider).selectedFilterTags,
        contains('Bạn bè'),
      );

      notifier.toggleFilterTag('Bạn bè');
      expect(
        container.read(conversationUiProvider).selectedFilterTags,
        isEmpty,
      );

      notifier.toggleFilterTag('Gia đình');
      notifier.clearAllFilters();
      expect(container.read(conversationUiProvider).filterUnread, isFalse);
      expect(
        container.read(conversationUiProvider).selectedFilterTags,
        isEmpty,
      );
    });
  });
}
