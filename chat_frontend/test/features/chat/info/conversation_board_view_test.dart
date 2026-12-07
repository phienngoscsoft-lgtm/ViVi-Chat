import 'dart:async';

import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/note.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/note_repository.dart';
import 'package:chat_frontend/data/poll_repository.dart';
import 'package:chat_frontend/features/chat/info/conversation_board_view.dart';
import 'package:chat_frontend/features/chat/search/chat_search_state.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 027 — Bảng tin hội thoại.
void main() {
  group('BoardTab', () {
    test('Đủ bốn tab, thứ tự Tất cả → Tin đã ghim → Ghi chú → Bình chọn', () {
      expect(BoardTab.values, [
        BoardTab.all,
        BoardTab.pinned,
        BoardTab.note,
        BoardTab.poll,
      ]);
    });
  });

  group('Thẻ tin đã ghim', () {
    testWidgets(
      'Hiện tên người ghim, nhãn loại, người gửi, nội dung và liên kết xem tin',
      (tester) async {
        // given — một tin đã ghim do chính mình ghim
        final harness = _BoardHarness(pins: [_pin(text: 'Thông tin của gói')]);

        // when
        await harness.pump(tester);

        // then — tên xuất hiện hai lần: người ghim và người gửi
        expect(find.text('Ngô Văn Phiên'), findsNWidgets(2));
        expect(find.text('Tin đã ghim'), findsWidgets);
        expect(find.text('Thông tin của gói'), findsOneWidget);
        expect(find.text('Xem tin nhắn'), findsOneWidget);
      },
    );

    testWidgets('Chạm "Xem tin nhắn" → phát tín hiệu nhảy tới tin gốc', (
      tester,
    ) async {
      // given
      final harness = _BoardHarness(pins: [_pin(messageId: 'm_42')]);
      await harness.pump(tester);

      // when
      await tester.tap(find.text('Xem tin nhắn'));
      await tester.pump();

      // then — ChatScreen lắng nghe provider này để cuộn + highlight tin gốc
      final highlight = harness.container.read(highlightedMessageIdProvider);
      expect(highlight, isNotNull);
      expect(highlight!.messageId, 'm_42');
      expect(highlight.peerId, 'u_peer');
    });

    testWidgets('Tin không có chữ → hiện nhãn loại nội dung', (tester) async {
      final harness = _BoardHarness(
        pins: [_pin(text: '', contentType: 'image')],
      );
      await harness.pump(tester);

      expect(find.text('[Hình ảnh]'), findsOneWidget);
    });
  });

  group('Nút "+" ở header', () {
    testWidgets('Mở menu thả xuống gồm Tạo bình chọn và Tạo ghi chú', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      await harness.pump(tester);

      // Hai nút cuối danh sách trùng nhãn với menu → đếm trước để so sánh.
      final pollBefore = tester.widgetList(find.text('Tạo bình chọn')).length;
      final noteBefore = tester.widgetList(find.text('Tạo ghi chú')).length;

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();

      expect(find.text('Tạo bình chọn'), findsNWidgets(pollBefore + 1));
      expect(find.text('Tạo ghi chú'), findsNWidgets(noteBefore + 1));
    });
  });

  group('Thẻ ghi chú', () {
    testWidgets('Ghi chú đã ghim → hiện nhãn "Đã ghim"', (tester) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.noteRepo.notes = [_note(pinned: true)];
      await harness.pump(tester);

      expect(find.text('Đã ghim'), findsOneWidget);
    });

    testWidgets('Menu ghi chú của mình → có Sửa, Ghim ghi chú, Xoá', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.noteRepo.notes = [_note()];
      await harness.pump(tester);

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      expect(find.text('Sửa'), findsOneWidget);
      expect(find.text('Ghim ghi chú'), findsOneWidget);
      expect(find.text('Xoá'), findsOneWidget);
    });

    testWidgets('Ghi chú đang ghim → menu đổi thành "Bỏ ghim"', (tester) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.noteRepo.notes = [_note(pinned: true)];
      await harness.pump(tester);

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      expect(find.text('Bỏ ghim'), findsOneWidget);
      expect(find.text('Ghim ghi chú'), findsNothing);
    });
  });

  group('Nút tạo ở cuối danh sách', () {
    testWidgets('Tab "Tất cả" → có cả nút tạo bình chọn lẫn tạo ghi chú', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      await harness.pump(tester);

      expect(find.text('Tạo bình chọn'), findsOneWidget);
      expect(find.text('Tạo ghi chú'), findsOneWidget);
    });

    testWidgets('Tab "Bình chọn" → chỉ còn nút tạo bình chọn', (tester) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.pollRepo.polls = const [_samplePoll];
      await harness.pump(tester);

      // `.first` — nhãn tab, phân biệt với nút "Bình chọn" trên thẻ poll.
      await tester.tap(find.text('Bình chọn').first);
      await tester.pumpAndSettle();

      expect(find.text('Tạo bình chọn'), findsOneWidget);
      expect(find.text('Tạo ghi chú'), findsNothing);
    });

    testWidgets('Tab "Ghi chú" → chỉ còn nút tạo ghi chú', (tester) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.noteRepo.notes = [_note()];
      await harness.pump(tester);

      await tester.tap(find.text('Ghi chú').first);
      await tester.pumpAndSettle();

      expect(find.text('Tạo ghi chú'), findsOneWidget);
      expect(find.text('Tạo bình chọn'), findsNothing);
    });

    testWidgets('Tab "Tin đã ghim" → không có nút tạo nào', (tester) async {
      final harness = _BoardHarness(pins: [_pin()]);
      await harness.pump(tester);

      await tester.tap(find.text('Tin đã ghim').first);
      await tester.pumpAndSettle();

      expect(find.text('Tạo bình chọn'), findsNothing);
      expect(find.text('Tạo ghi chú'), findsNothing);
    });
  });

  group('Menu ngữ cảnh (chuột phải / nhấn giữ)', () {
    testWidgets('Chuột phải thẻ tin đã ghim → có "Xem tin nhắn" và "Gỡ ghim"', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin(text: 'Thông tin của gói')]);
      await harness.pump(tester);

      await tester.tap(
        find.text('Thông tin của gói'),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();

      // "Xem tin nhắn" có sẵn trên thẻ → thêm một mục nữa trong menu.
      expect(find.text('Xem tin nhắn'), findsNWidgets(2));
      expect(find.text('Gỡ ghim'), findsOneWidget);
    });

    testWidgets('Chọn "Gỡ ghim" → gọi setPin(false) và thẻ rời danh sách', (
      tester,
    ) async {
      // given
      final harness = _BoardHarness(pins: [_pin(messageId: 'm_42')]);
      await harness.pump(tester);

      // when — chuột phải rồi chọn Gỡ ghim
      await tester.tap(
        find.text('Nội dung tin ghim'),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gỡ ghim'));
      await tester.pumpAndSettle();

      // then
      expect(harness.messageRepo.setPinCalls, [
        (messageId: 'm_42', pinned: false),
      ]);
      expect(find.text('Nội dung tin ghim'), findsNothing);
    });

    testWidgets('Nhấn giữ thẻ tin đã ghim → mở cùng menu (luồng mobile)', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      await harness.pump(tester);

      await tester.longPress(find.text('Nội dung tin ghim'));
      await tester.pumpAndSettle();

      expect(find.text('Gỡ ghim'), findsOneWidget);
    });

    testWidgets(
      'Chuột phải ghi chú của mình → Xem ghi chú, Sửa, Ghim ghi chú, Xoá',
      (tester) async {
        final harness = _BoardHarness(pins: [_pin()]);
        harness.noteRepo.notes = [_note()];
        await harness.pump(tester);

        await tester.tap(find.text('Ghi chú thử'), buttons: kSecondaryButton);
        await tester.pumpAndSettle();

        expect(find.text('Xem ghi chú'), findsOneWidget);
        expect(find.text('Sửa'), findsOneWidget);
        expect(find.text('Ghim ghi chú'), findsOneWidget);
        expect(find.text('Xoá'), findsOneWidget);
      },
    );

    testWidgets('Chuột phải ghi chú đang ghim → mục ghim đổi thành "Gỡ ghim"', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.noteRepo.notes = [_note(pinned: true)];
      await harness.pump(tester);

      await tester.tap(find.text('Ghi chú thử'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('Gỡ ghim'), findsOneWidget);
      expect(find.text('Ghim ghi chú'), findsNothing);
    });

    testWidgets(
      'Chuột phải bình chọn CHƯA ghim → không có mục ghim, không có chia sẻ',
      (tester) async {
        final harness = _BoardHarness(pins: [_pin()]);
        harness.pollRepo.polls = const [_samplePoll];
        await harness.pump(tester);

        await tester.tap(
          find.text('Trưa nay ăn gì'),
          buttons: kSecondaryButton,
        );
        await tester.pumpAndSettle();

        expect(find.text('Xem chi tiết'), findsOneWidget);
        expect(find.text('Ghim bình chọn'), findsNothing);
        expect(find.text('Bỏ ghim bình chọn'), findsNothing);
        expect(find.text('Chia sẻ vào nhóm'), findsNothing);
      },
    );

    testWidgets(
      'Chuột phải bình chọn ĐANG ghim → "Bỏ ghim bình chọn" gỡ tin gốc',
      (tester) async {
        // given — bình chọn nằm trong danh sách ghim qua tin nhắn m_poll
        final harness = _BoardHarness(pins: [_pinnedPoll(messageId: 'm_poll')]);
        harness.pollRepo.polls = const [_samplePoll];
        await harness.pump(tester);

        // when
        await tester.tap(
          find.text('Trưa nay ăn gì'),
          buttons: kSecondaryButton,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bỏ ghim bình chọn'));
        await tester.pumpAndSettle();

        // then — gỡ ghim tác động lên tin nhắn chứa bình chọn
        expect(harness.messageRepo.setPinCalls, [
          (messageId: 'm_poll', pinned: false),
        ]);
      },
    );

    testWidgets(
      'Bình chọn của mình chưa đóng → có "Kết thúc bình chọn", gọi close()',
      (tester) async {
        final harness = _BoardHarness(pins: [_pin()]);
        harness.pollRepo.polls = const [_samplePoll];
        await harness.pump(tester);

        await tester.tap(
          find.text('Trưa nay ăn gì'),
          buttons: kSecondaryButton,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kết thúc bình chọn'));
        await tester.pumpAndSettle();

        expect(harness.pollRepo.closedPollIds, ['p_1']);
      },
    );

    testWidgets('Bình chọn của người khác → không có "Kết thúc bình chọn"', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      harness.pollRepo.polls = const [_pollByPeer];
      await harness.pump(tester);

      await tester.tap(find.text('Tối nay đi đâu'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text('Xem chi tiết'), findsOneWidget);
      expect(find.text('Kết thúc bình chọn'), findsNothing);
    });
  });

  group('Cập nhật realtime', () {
    testWidgets('Sự kiện ghim mới → danh sách tự nạp lại, không cần mở lại', (
      tester,
    ) async {
      // given — bảng tin đang mở với 1 tin ghim
      final harness = _BoardHarness(pins: [_pin(text: 'Tin cũ')]);
      await harness.pump(tester);
      expect(find.text('Tin mới ghim'), findsNothing);

      // when — có người ghim thêm một tin
      harness.messageRepo.pins = [
        _pin(text: 'Tin cũ'),
        _pin(messageId: 'm_2', text: 'Tin mới ghim'),
      ];
      harness.centrifugo.emit(
        const ChatPinEvent(
          messageId: 'm_2',
          pinned: true,
          pinnedBy: 'u_me',
          pinnedAt: 1,
          eventId: 'e_1',
          action: 'pin',
          actorId: 'u_me',
          messagePreview: 'Tin mới ghim',
          ts: 1,
        ),
      );
      // Vượt qua debounce gộp sự kiện.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // then
      expect(find.text('Tin mới ghim'), findsOneWidget);
    });

    testWidgets('Sự kiện bình chọn mới → bình chọn xuất hiện trong bảng tin', (
      tester,
    ) async {
      final harness = _BoardHarness(pins: [_pin()]);
      await harness.pump(tester);
      expect(find.text('Trưa nay ăn gì'), findsNothing);

      harness.pollRepo.polls = const [_samplePoll];
      harness.centrifugo.emit(
        ChatMessageEvent(
          ChatMessage(
            id: 'm_poll',
            from: 'u_me',
            to: 'u_peer',
            text: '',
            ts: 1,
            poll: harness.pollRepo.polls.first,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('Trưa nay ăn gì'), findsOneWidget);
    });
  });
}

// -----------------------------------------------------------------------------
// Harness & fixtures
// -----------------------------------------------------------------------------

/// Một bình chọn tối thiểu — chỉ cần câu hỏi và hai phương án để nhận ra thẻ
/// trên màn hình.
const _samplePoll = Poll(
  id: 'p_1',
  conversationId: 'c_1',
  creatorId: 'u_me',
  question: 'Trưa nay ăn gì',
  allowMultiple: false,
  closed: false,
  totalVoters: 0,
  options: [
    PollOption(id: 'o_1', text: 'Cơm'),
    PollOption(id: 'o_2', text: 'Phở'),
  ],
);

/// Bình chọn do người khác tạo — chỉ người tạo (hoặc quản trị viên) mới kết
/// thúc được, nên menu của bình chọn này không có mục đó.
const _pollByPeer = Poll(
  id: 'p_2',
  conversationId: 'c_1',
  creatorId: 'u_peer',
  question: 'Tối nay đi đâu',
  allowMultiple: false,
  closed: false,
  totalVoters: 0,
  options: [
    PollOption(id: 'o_1', text: 'Quán cũ'),
    PollOption(id: 'o_2', text: 'Ở nhà'),
  ],
);

/// Ghi chú do chính người đang xem tạo — để menu hiện đủ Sửa / Ghim / Xoá.
Note _note({String content = 'Ghi chú thử', bool pinned = false}) {
  return Note(
    id: 'n_1',
    conversationId: 'c_1',
    creatorId: 'u_me',
    creatorDisplayName: 'Ngô Văn Phiên',
    content: content,
    createdAt: 1700000000000,
    updatedAt: 1700000000000,
    edited: false,
    pinned: pinned,
  );
}

PinnedMessage _pin({
  String messageId = 'm_1',
  String text = 'Nội dung tin ghim',
  String contentType = 'text',
}) {
  return PinnedMessage(
    pinnedBy: 'u_me',
    pinnedAt: 1700000000000,
    message: ChatMessage(
      id: messageId,
      from: 'u_me',
      to: 'u_peer',
      text: text,
      ts: 1700000000000,
      contentType: contentType,
    ),
  );
}

/// Tin nhắn ghim mang theo bình chọn [_samplePoll] — trạng thái "bình chọn
/// đang được ghim", nguồn duy nhất để bảng tin biết tin gốc của bình chọn.
PinnedMessage _pinnedPoll({String messageId = 'm_poll'}) {
  return PinnedMessage(
    pinnedBy: 'u_me',
    pinnedAt: 1700000000000,
    message: ChatMessage(
      id: messageId,
      from: 'u_me',
      to: 'u_peer',
      text: '',
      ts: 1700000000000,
      poll: _samplePoll,
    ),
  );
}

/// Dựng `ConversationBoardView` cho DM `u_me` ⇄ `u_peer` với ba repository giả
/// và một kênh realtime giả — đủ để kiểm chứng UI và luồng cập nhật mà không
/// chạm mạng.
class _BoardHarness {
  _BoardHarness({List<PinnedMessage> pins = const []})
    : messageRepo = _FakeMessageRepository(pins);

  final _FakeMessageRepository messageRepo;
  final _FakePollRepository pollRepo = _FakePollRepository();
  final _FakeNoteRepository noteRepo = _FakeNoteRepository();
  final _FakeCentrifugoService centrifugo = _FakeCentrifugoService();
  late final ProviderContainer container;

  Future<void> pump(WidgetTester tester) async {
    container = ProviderContainer(
      overrides: [
        messageRepositoryProvider.overrideWithValue(messageRepo),
        pollRepositoryProvider.overrideWithValue(pollRepo),
        noteRepositoryProvider.overrideWithValue(noteRepo),
        centrifugoServiceProvider.overrideWith((ref) => centrifugo),
        meProvider.overrideWith(_FakeMeNotifier.new),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(centrifugo.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: ConversationBoardView(
              conversationId: 'c_1',
              peerId: 'u_peer',
              isRoom: false,
              myUserId: 'u_me',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

class _FakeMeNotifier extends MeNotifier {
  @override
  Future<AppUser> build() async =>
      const AppUser(id: 'u_me', username: 'me', displayName: 'Ngô Văn Phiên');
}

class _FakePollRepository implements PollRepository {
  List<Poll> polls = const [];
  final List<String> closedPollIds = [];

  @override
  Future<List<Poll>> listForBoard({
    String? conversationId,
    String? peerId,
  }) async => polls;

  @override
  Future<Poll> close(String pollId) async {
    closedPollIds.add(pollId);
    final closed = _closedCopyOf(polls.firstWhere((p) => p.id == pollId));
    polls = [for (final poll in polls) poll.id == pollId ? closed : poll];
    return closed;
  }

  Poll _closedCopyOf(Poll poll) => Poll(
    id: poll.id,
    conversationId: poll.conversationId,
    creatorId: poll.creatorId,
    question: poll.question,
    allowMultiple: poll.allowMultiple,
    closed: true,
    totalVoters: poll.totalVoters,
    options: poll.options,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeNoteRepository implements NoteRepository {
  List<Note> notes = const [];

  @override
  Future<List<Note>> list({String? conversationId, String? peerId}) async =>
      notes;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeMessageRepository implements MessageRepository {
  _FakeMessageRepository(this.pins);

  List<PinnedMessage> pins;

  /// Ghi lại lời gọi gỡ/đặt ghim để test đối chiếu đúng tin nào bị tác động.
  final List<({String messageId, bool pinned})> setPinCalls = [];

  @override
  Future<List<PinnedMessage>> listPinsDm(String peerId) async => pins;

  @override
  Future<PinState> setPin(String messageId, bool pinned) async {
    setPinCalls.add((messageId: messageId, pinned: pinned));
    if (!pinned) {
      pins = pins
          .where((pin) => pin.message.id != messageId)
          .toList(growable: false);
    }
    return PinState(messageId: messageId, pinned: pinned);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeCentrifugoService implements CentrifugoService {
  final StreamController<ChatEvent> _controller =
      StreamController<ChatEvent>.broadcast();

  void emit(ChatEvent event) => _controller.add(event);

  @override
  Future<void> dispose() => _controller.close();

  @override
  Stream<ChatEvent> subscribeChannel(String channel) => _controller.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
