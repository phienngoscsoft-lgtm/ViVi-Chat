import 'package:chat_frontend/data/models/poll.dart';
import 'package:chat_frontend/features/chat/widgets/poll_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 026 — trang "Chi tiết bình chọn".
///
/// Quy tắc nghiệp vụ nằm trong hàm thuần [buildPollDetailGroups] nên test
/// không cần dựng widget; phần hiển thị kiểm bằng widget test.
void main() {
  /// Dựng poll với các phương án theo cặp `text → danh sách người bỏ phiếu`,
  /// giữ đúng thứ tự khai báo làm thứ tự gốc (`position`).
  Poll pollWith(
    Map<String, List<String>> optionsByVoters, {
    bool allowMultiple = false,
  }) {
    final options = <PollOption>[];
    var index = 0;
    for (final entry in optionsByVoters.entries) {
      options.add(
        PollOption(
          id: 'opt$index',
          text: entry.key,
          voteCount: entry.value.length,
          voterIds: entry.value,
        ),
      );
      index++;
    }
    final distinctVoters = <String>{
      for (final voters in optionsByVoters.values) ...voters,
    };
    return Poll(
      id: 'poll1',
      conversationId: 'conv1',
      creatorId: 'alice',
      question: 'Đi đâu ăn trưa?',
      allowMultiple: allowMultiple,
      closed: false,
      totalVoters: distinctVoters.length,
      options: options,
    );
  }

  List<PollVoter> resolverFor(
    List<String> userIds, {
    String myUserId = 'me',
    Set<String> leftUserIds = const {},
  }) {
    return [
      for (final id in userIds)
        PollVoter(
          userId: id,
          displayName: leftUserIds.contains(id) ? id : 'Tên $id',
          isMe: id == myUserId,
          hasLeft: leftUserIds.contains(id),
        ),
    ];
  }

  group('buildPollDetailGroups — sắp xếp nhóm phương án', () {
    // FR-003: nhóm sắp giảm dần theo số phiếu.
    test('Nhiều phiếu nhất đứng đầu, ít nhất đứng cuối', () {
      final poll = pollWith({
        'Ít': ['u1'],
        'Nhiều': ['u1', 'u2', 'u3'],
        'Vừa': ['u1', 'u2'],
      });

      final groups = buildPollDetailGroups(
        poll: poll,
        resolveVoters: resolverFor,
      );

      expect(
        groups.map((g) => g.title).toList(),
        ['Nhiều', 'Vừa', 'Ít'],
        reason: 'thứ tự nhóm phải theo số phiếu giảm dần',
      );
    });

    // FR-003 + SC-005: List.sort của Dart không ổn định nên khoá phụ phải nằm
    // trong hàm so sánh — bằng phiếu thì giữ nguyên thứ tự gốc của phương án.
    test('Bằng phiếu → giữ thứ tự gốc, ổn định qua nhiều lần dựng', () {
      final poll = pollWith({
        'A': ['u1'],
        'B': ['u2'],
        'C': ['u3'],
        'D': ['u4'],
      });

      for (var attempt = 0; attempt < 5; attempt++) {
        final groups = buildPollDetailGroups(
          poll: poll,
          resolveVoters: resolverFor,
        );
        expect(
          groups.map((g) => g.title).toList(),
          ['A', 'B', 'C', 'D'],
          reason: 'lần dựng thứ $attempt phải cho cùng thứ tự',
        );
      }
    });

    // FR-005: phương án chưa ai chọn không xuất hiện trong màn chi tiết.
    test('Phương án 0 phiếu bị ẩn khỏi màn chi tiết', () {
      final poll = pollWith({
        'Có phiếu': ['u1'],
        'Không ai chọn': <String>[],
      });

      final groups = buildPollDetailGroups(
        poll: poll,
        resolveVoters: resolverFor,
      );

      expect(groups.map((g) => g.title), ['Có phiếu']);
    });

    // FR-015a: số người liệt kê phải khớp số ghi ở tiêu đề nhóm.
    test('Số người trong nhóm khớp số phiếu của phương án', () {
      final poll = pollWith({
        'X': ['u1', 'u2', 'u3'],
      });

      final groups = buildPollDetailGroups(
        poll: poll,
        resolveVoters: resolverFor,
      );

      expect(groups.single.voters.length, poll.options.first.voteCount);
    });
  });

  group('buildPollDetailGroups — thứ tự người trong nhóm', () {
    // FR-007a: giữ nguyên thứ tự máy chủ trả về (thời gian bỏ phiếu tăng dần).
    test('Giữ nguyên thứ tự người bỏ phiếu do máy chủ trả về', () {
      final poll = pollWith({
        'X': ['u3', 'u1', 'u2'],
      });

      final groups = buildPollDetailGroups(
        poll: poll,
        resolveVoters: resolverFor,
      );

      expect(groups.single.voters.map((v) => v.userId), ['u3', 'u1', 'u2']);
    });

    // FR-007b: bản thân người xem luôn đứng đầu nhóm mình có mặt.
    test('Người đang xem được đưa lên đầu, phần còn lại giữ nguyên thứ tự', () {
      final poll = pollWith({
        'X': ['u1', 'u2', 'me', 'u3'],
      });

      final groups = buildPollDetailGroups(
        poll: poll,
        resolveVoters: resolverFor,
      );

      expect(groups.single.voters.map((v) => v.userId), [
        'me',
        'u1',
        'u2',
        'u3',
      ]);
      expect(groups.single.voters.first.label, 'Bạn');
    });

    // FR-015: người đã rời nhóm vẫn giữ phiếu, hiện với nhãn riêng.
    test('Người đã rời nhóm vẫn nằm trong nhóm phương án, có nhãn riêng', () {
      final poll = pollWith({
        'A': ['gone'],
      });

      final groups = buildPollDetailGroups(
        poll: poll,
        resolveVoters: (ids) => resolverFor(ids, leftUserIds: {'gone'}),
      );

      expect(groups.single.voters.single.hasLeft, isTrue);
      expect(groups.single.voters.single.label, 'Người dùng đã rời nhóm');
    });
  });

  group('totalPollSelections — số lượt chọn (FR-011)', () {
    test('Chọn nhiều: tổng lượt lớn hơn số người tham gia', () {
      final poll = pollWith({
        'A': ['u1', 'u2'],
        'B': ['u1'],
        'C': ['u2'],
      }, allowMultiple: true);

      expect(poll.totalVoters, 2);
      expect(totalPollSelections(poll), 4);
    });
  });

  group('PollDetailList — hiển thị', () {
    Widget host(Poll poll) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: PollDetailList(poll: poll, resolveVoters: resolverFor),
      ),
    );

    testWidgets('Tiêu đề nhóm gồm tên phương án và số phiếu', (tester) async {
      await tester.pumpWidget(
        host(
          pollWith({
            'Quán A': ['u1', 'u2'],
          }),
        ),
      );

      expect(find.text('Quán A (2)'), findsOneWidget);
      expect(find.text('Tên u1'), findsOneWidget);
      expect(find.text('Tên u2'), findsOneWidget);
    });

    // FR-012 — trạng thái rỗng khi chưa ai bỏ phiếu.
    testWidgets('Chưa ai bỏ phiếu → hiện thông báo rỗng', (tester) async {
      await tester.pumpWidget(host(pollWith({'A': <String>[]})));

      expect(find.text('Chưa có ai bình chọn'), findsOneWidget);
    });

    // FR-021 — trang chi tiết chỉ để xem.
    testWidgets('Không có phần tử bỏ phiếu nào (chỉ đọc)', (tester) async {
      await tester.pumpWidget(
        host(
          pollWith({
            'A': ['u1'],
          }),
        ),
      );

      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Radio<String>), findsNothing);
      expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
    });

    // SC-006 — chịu được quy mô 200 người bỏ phiếu.
    testWidgets('Dựng 200 người bỏ phiếu không lỗi tràn bố cục', (
      tester,
    ) async {
      final manyVoters = [for (var i = 0; i < 200; i++) 'u$i'];

      await tester.pumpWidget(host(pollWith({'Đông người': manyVoters})));

      expect(tester.takeException(), isNull);
      expect(find.text('Đông người (200)'), findsOneWidget);
    });
  });
}
