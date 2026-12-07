import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/contact_ref.dart';
import 'package:chat_frontend/data/models/location_ref.dart';
import 'package:chat_frontend/data/models/sticker.dart';
import 'package:chat_frontend/data/outbox/outbox_entry.dart';
import 'package:chat_frontend/data/outbox/outbox_store.dart';
import 'package:flutter_test/flutter_test.dart';

OutboxEntry _entry({
  String clientMessageId = 'c_1',
  OutboxEntryState state = OutboxEntryState.queued,
  OutboxPayload payload = const OutboxPayload(text: 'xin chào'),
}) => OutboxEntry(
  clientMessageId: clientMessageId,
  accountId: 'u_me',
  target: const OutboxTarget(OutboxTargetKind.room, 'r_1'),
  chatId: 'r_1',
  sequence: 7,
  createdAt: 1000,
  windowStartedAt: 2000,
  state: state,
  payload: payload,
);

void main() {
  group('OutboxEntry JSON', () {
    test('Giữ đủ nội dung khi lưu rồi đọc lại (FR-015)', () {
      // FR-015: Gửi lại phải có đủ trích dẫn, vị trí, nhắc tên, tệp.
      const fullPayload = OutboxPayload(
        text: 'caption',
        replyToMessageId: 'm_parent',
        sticker: Sticker(
          id: 's_1',
          url: 'https://x/s.png',
          mime: 'image/png',
          width: 100,
          height: 80,
        ),
        contact: ContactRef(userId: 'u_2', username: 'bob', displayName: 'Bob'),
        location: LocationRef(latitude: 21.02, longitude: 105.8, label: 'HN'),
        mentionedUserIds: ['u_2', 'u_3'],
        mentionsAll: true,
        attachment: Attachment(
          id: 'a_1',
          url: 'u',
          mime: 'image/jpeg',
          size: 9,
        ),
        pendingFile: PendingFile(
          blobKey: 'c_1',
          name: 'a.jpg',
          mime: 'image/jpeg',
          size: 9,
          width: 4,
          height: 3,
        ),
        gifSlug: 'cat',
      );
      final original = _entry(
        payload: fullPayload,
      ).copyWith(attempts: 3, failureCode: () => 'FORBIDDEN');

      final restored = OutboxEntry.fromJson(original.toJson());

      expect(restored.toJson(), original.toJson());
      expect(restored.payload.location!.latitude, 21.02);
      expect(restored.payload.mentionedUserIds, ['u_2', 'u_3']);
      expect(restored.payload.mentionsAll, isTrue);
      expect(restored.payload.replyToMessageId, 'm_parent');
      expect(restored.target.conversationKey, 'room:r_1');
    });

    test(
      'Mục lưu ở trạng thái đang gửi được đọc lên thành chờ gửi (FR-004)',
      () {
        final stuck = _entry(state: OutboxEntryState.sending);

        final restored = OutboxEntry.fromJson(stuck.toJson());

        expect(restored.state, OutboxEntryState.queued);
      },
    );

    test('Mục lỗi giữ nguyên trạng thái lỗi sau khi đọc lại', () {
      final failed = _entry(state: OutboxEntryState.failed);

      expect(
        OutboxEntry.fromJson(failed.toJson()).state,
        OutboxEntryState.failed,
      );
    });
  });

  group('InMemoryOutboxStore', () {
    test('Lưu, đọc, xoá mục theo clientMessageId', () async {
      final store = InMemoryOutboxStore();
      await store.put(_entry(clientMessageId: 'c_1'));
      await store.put(_entry(clientMessageId: 'c_2'));
      await store.delete('c_1');

      final all = await store.loadAll();

      expect(all.map((e) => e.clientMessageId), ['c_2']);
    });

    test('Số thứ tự tăng đơn điệu', () async {
      final store = InMemoryOutboxStore();

      final first = await store.nextSequence();
      final second = await store.nextSequence();

      expect(second, greaterThan(first));
    });
  });
}
