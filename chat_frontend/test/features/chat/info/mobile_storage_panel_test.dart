import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/models/shared_item.dart' hide Page;
import 'package:chat_frontend/data/models/shared_item.dart' as shared show Page;
import 'package:chat_frontend/features/chat/info/storage_screen.dart'
    show StorageTab;
import 'package:chat_frontend/features/chat/info/widgets/mobile_storage_panel.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake AuthStorage: chỉ cần trả userId để `myUserIdProvider` resolve.
class _FakeAuthStorage implements AuthStorage {
  @override
  Future<String?> readUserId() async => 'u_me';
  @override
  String? get currentUserId => 'u_me';

  @override
  bool get isSessionLoaded => true;

  @override
  String? get currentToken => 'tok_test';

  @override
  Future<void> ensureSessionLoaded() async {}
  @override
  Future<String?> readUsername() async => 'me';
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Fake MediaRepository: tab Files trả [files] và tab Texts trả [texts] (cấu
/// hình được), các tab còn lại rỗng — đủ để kiểm chứng đường load chung
/// `_StorageTab` mà không cần mạng.
class _FakeMediaRepository implements MediaRepository {
  _FakeMediaRepository({this.files = const [], this.texts = const []});

  final List<FileItem> files;
  final List<TextItem> texts;

  @override
  List<MediaItem> getCachedConversationMediaSync(String conversationId) =>
      const [];
  @override
  List<FileItem> getCachedConversationFilesSync(String conversationId) =>
      const [];
  @override
  List<LinkItem> getCachedConversationLinksSync(String conversationId) =>
      const [];

  @override
  Future<shared.Page<MediaItem>> listConversationMedia(
    String conversationId, {
    String type = 'both',
    int limit = 8,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const shared.Page<MediaItem>(items: [], nextBefore: null);

  /// Giá trị `fileType` của lần gọi gần nhất — bộ lọc chạy ở server nên thứ
  /// đáng kiểm chứng là client có gửi đúng nhãn nhóm lên không.
  String? lastRequestedFileType;
  int fileRequestCount = 0;

  @override
  Future<shared.Page<FileItem>> listConversationFiles(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String? fileType,
  }) async {
    lastRequestedFileType = fileType;
    fileRequestCount++;
    return shared.Page<FileItem>(items: files, nextBefore: null);
  }

  @override
  Future<shared.Page<LinkItem>> listConversationLinks(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const shared.Page<LinkItem>(items: [], nextBefore: null);

  @override
  Future<shared.Page<TextItem>> listConversationTexts(
    String conversationId, {
    int limit = 20,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => shared.Page<TextItem>(items: texts, nextBefore: null);

  @override
  Future<shared.Page<VoiceItem>> listConversationVoices(
    String conversationId, {
    int limit = 10,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const shared.Page<VoiceItem>(items: [], nextBefore: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Widget _wrap({
  required StorageTab tab,
  _FakeMediaRepository? repo,
  bool embedded = false,
  bool showSenderFilter = true,
}) {
  return _wrapChild(
    repo: repo,
    child: MobileStoragePanel(
      conversationId: 'c_room1',
      peerId: 'c_room1',
      initialTab: tab,
      embedded: embedded,
      showSenderFilter: showSenderFilter,
      onBack: () {},
    ),
  );
}

Widget _wrapChild({required Widget child, _FakeMediaRepository? repo}) {
  return ProviderScope(
    overrides: [
      authStorageProvider.overrideWithValue(_FakeAuthStorage()),
      mediaRepositoryProvider.overrideWithValue(repo ?? _FakeMediaRepository()),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: child),
    ),
  );
}

/// Cho phép test đổi `initialTab` từ bên ngoài như màn My Documents vẫn làm.
class _TabSwitcher extends StatefulWidget {
  const _TabSwitcher({required this.first, required this.second});

  final StorageTab first;
  final StorageTab second;

  @override
  State<_TabSwitcher> createState() => _TabSwitcherState();
}

class _TabSwitcherState extends State<_TabSwitcher> {
  late StorageTab _tab = widget.first;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextButton(
          onPressed: () => setState(() => _tab = widget.second),
          child: const Text('đổi tab'),
        ),
        Expanded(
          child: MobileStoragePanel(
            conversationId: 'c_store',
            peerId: 'c_store',
            initialTab: _tab,
            embedded: true,
            showSenderFilter: false,
          ),
        ),
      ],
    );
  }
}

void main() {
  group('MobileStoragePanel — smoke (dữ liệu rỗng)', () {
    testWidgets('Dựng panel với dữ liệu rỗng → không ném lỗi, hiện TabBar', (
      tester,
    ) async {
      // given / when
      await tester.pumpWidget(_wrap(tab: StorageTab.media));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // then — panel dựng được và có thanh tab
      expect(find.byType(MobileStoragePanel), findsOneWidget);
      expect(find.byType(TabBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Chuyển qua lại giữa các tab không ném lỗi', (tester) async {
      await tester.pumpWidget(_wrap(tab: StorageTab.media));
      await tester.pump(const Duration(milliseconds: 100));

      final tabs = find.descendant(
        of: find.byType(TabBar),
        matching: find.byType(Tab),
      );
      expect(tabs, findsWidgets);

      // Tap sang tab thứ 2, thứ 3 → verify không exception khi rebuild
      await tester.tap(tabs.at(1));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(tabs.at(2));
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Tab Files có dữ liệu → controller generic load & render tên file',
      (tester) async {
        // given — repo trả 1 file cho tab Files
        final repo = _FakeMediaRepository(
          files: [
            FileItem(
              messageId: 'm_1',
              senderId: 'u_me',
              name: 'baocao_quy3.pdf',
              url: 'https://example.com/baocao_quy3.pdf',
              createdAt: DateTime(2026, 7, 1, 9),
            ),
          ],
        );

        // when — mở thẳng tab Files, chờ _loadMore hoàn tất
        await tester.pumpWidget(_wrap(tab: StorageTab.files, repo: repo));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // then — tên file được render (đường load qua _StorageTab generic OK)
        expect(find.text('baocao_quy3.pdf'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    // FR-018: bản mobile trước đây không có tab Văn bản, mở /info/texts từ điện
    // thoại rơi về tab Ảnh mà không báo gì.
    testWidgets('Tab Texts có dữ liệu → render nội dung tin nhắn chữ', (
      tester,
    ) async {
      final repo = _FakeMediaRepository(
        texts: [
          TextItem(
            messageId: 'm_2',
            senderId: 'u_me',
            text: 'Mã số thuế công ty 0101234567',
            createdAt: DateTime(2026, 7, 2, 10),
          ),
        ],
      );

      await tester.pumpWidget(_wrap(tab: StorageTab.texts, repo: repo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Mã số thuế công ty 0101234567'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // Feature 030 — Chế độ nhúng vào màn My Documents: panel chỉ còn phần nội
  // dung, tiêu đề và thanh tab do màn cha vẽ.
  group('MobileStoragePanel — chế độ nhúng', () {
    testWidgets('embedded=true → không vẽ TabBar và header của riêng nó', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(tab: StorageTab.media, embedded: true));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(MobileStoragePanel), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showSenderFilter=false → ẩn chip lọc theo người gửi', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(tab: StorageTab.media, embedded: true, showSenderFilter: false),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('By sender'), findsNothing);
      // Lọc theo thời gian vẫn còn — kho nhiều nội dung thì đây là cách duy
      // nhất để thu hẹp.
      expect(find.text('By time'), findsOneWidget);
    });

    testWidgets('Cha đổi initialTab → panel chuyển tab theo', (tester) async {
      final repo = _FakeMediaRepository(
        files: [
          FileItem(
            messageId: 'm_1',
            senderId: 'u_me',
            name: 'hopdong.pdf',
            url: 'https://example.com/hopdong.pdf',
            createdAt: DateTime(2026, 7, 1, 9),
          ),
        ],
      );

      // given — đang ở tab Ảnh (rỗng), chưa thấy tệp nào
      await tester.pumpWidget(
        _wrapChild(
          repo: repo,
          child: const _TabSwitcher(
            first: StorageTab.media,
            second: StorageTab.files,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('hopdong.pdf'), findsNothing);

      // when — màn cha chuyển sang tab Tệp
      await tester.tap(find.text('đổi tab'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // then — nội dung tab Tệp thế chỗ, không cần dựng lại panel
      expect(find.text('hopdong.pdf'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  // Feature 030 — Bộ lọc "Loại tệp" trên tab Tệp. Việc lọc do server làm, nên
  // phần của client là: hiện chip đúng chỗ và gửi đúng nhãn nhóm.
  group('MobileStoragePanel — lọc theo loại tệp', () {
    testWidgets('Chip "Loại tệp" chỉ hiện ở tab Tệp', (tester) async {
      await tester.pumpWidget(_wrap(tab: StorageTab.media));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Loại tệp'), findsNothing);

      await tester.tap(find.widgetWithText(Tab, 'Files'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Loại tệp'), findsOneWidget);
    });

    testWidgets('Chọn một nhóm → gửi đúng nhãn nhóm lên server', (
      tester,
    ) async {
      final repo = _FakeMediaRepository();
      await tester.pumpWidget(_wrap(tab: StorageTab.files, repo: repo));
      await tester.pump(const Duration(milliseconds: 200));

      // given — lần tải đầu không kèm bộ lọc nào
      expect(repo.lastRequestedFileType, isNull);

      // when — mở bảng chọn và chọn "Bảng tính"
      await tester.tap(find.text('Loại tệp'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bảng tính'));
      await tester.pumpAndSettle();

      // then — nhãn gửi lên khớp hằng của backend, chip đổi chữ theo
      expect(repo.lastRequestedFileType, 'SPREADSHEET');
      expect(find.text('Bảng tính'), findsOneWidget);
    });

    testWidgets('Chọn "Tất cả" → bỏ tham số lọc thay vì gửi chuỗi rỗng', (
      tester,
    ) async {
      final repo = _FakeMediaRepository();
      await tester.pumpWidget(_wrap(tab: StorageTab.files, repo: repo));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Loại tệp'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PDF').last);
      await tester.pumpAndSettle();
      expect(repo.lastRequestedFileType, 'PDF');

      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tất cả'));
      await tester.pumpAndSettle();

      expect(repo.lastRequestedFileType, isNull);
    });

    // Đổi loại tệp chỉ ảnh hưởng tab Tệp; nạp lại cả bốn tab là bốn lượt gọi
    // mạng không đổi kết quả.
    testWidgets('Đổi loại tệp chỉ nạp lại tab Tệp', (tester) async {
      final repo = _FakeMediaRepository();
      await tester.pumpWidget(_wrap(tab: StorageTab.files, repo: repo));
      await tester.pump(const Duration(milliseconds: 200));
      final requestsBefore = repo.fileRequestCount;

      await tester.tap(find.text('Loại tệp'));
      await tester.pumpAndSettle();
      // "Nén" là nhóm áp chót — phải chắc chắn nó nằm trong vùng chạm được,
      // nếu không cú chạm rơi vào nền và chỉ đóng bảng chọn.
      await tester.ensureVisible(find.text('Nén'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nén'));
      await tester.pumpAndSettle();

      expect(repo.fileRequestCount, requestsBefore + 1);
    });

    testWidgets('Lọc ra rỗng → báo rõ là do bộ lọc, không phải kho trống', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(tab: StorageTab.files));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Chưa có tệp nào'), findsOneWidget);

      await tester.tap(find.text('Loại tệp'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trình chiếu'));
      await tester.pumpAndSettle();

      expect(find.text('Chưa có tệp nào'), findsNothing);
      expect(
        find.text('Không có tệp nào thuộc nhóm "Trình chiếu"'),
        findsOneWidget,
      );
    });
  });
}
