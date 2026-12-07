import 'dart:io';

import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/outbox/outbox_blob_store.dart';
import 'package:chat_frontend/data/outbox/outbox_entry.dart';
import 'package:chat_frontend/features/chat/outbox/outbox_dispatcher.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_native_video_compressor.dart';

const _mb = 1024 * 1024;

/// Ghi lại bytes + tên mỗi lần tải lên.
class _RecordingAttachmentRepo implements AttachmentRepository {
  final List<({int sizeBytes, String filename})> uploads = [];

  @override
  Future<Attachment> upload(
    List<int> bytes, {
    required String filename,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) async {
    uploads.add((sizeBytes: bytes.length, filename: filename));
    return Attachment(
      id: 'att_1',
      url: 'https://cdn.test/$filename',
      mime: AttachmentRepository.mimeTypeFor(filename),
      size: bytes.length,
      name: filename,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _AcceptingMessageRepo implements MessageRepository {
  @override
  Future<ChatMessage> sendDm(
    String peerId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    MessageTextFormat? format,
  }) async => ChatMessage(
    id: 'm_1',
    from: 'u_me',
    to: peerId,
    text: text,
    ts: 0,
    clientMessageId: clientId,
    attachment: attachment,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late FakeNativeVideoCompressor native;
  late _RecordingAttachmentRepo attachments;
  late ProviderContainer container;
  late OutboxBlobStore blobs;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('outbox_dispatcher_test');
    native = FakeNativeVideoCompressor(tempDir)..install();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    attachments = _RecordingAttachmentRepo();
    container = ProviderContainer(
      overrides: [
        attachmentRepositoryProvider.overrideWithValue(attachments),
        messageRepositoryProvider.overrideWithValue(_AcceptingMessageRepo()),
      ],
    );
    blobs = OutboxBlobStore.inMemory();
  });

  tearDown(() async {
    container.dispose();
    debugDefaultTargetPlatformOverride = null;
    native.uninstall();
    await tempDir.delete(recursive: true);
  });

  /// Tin DM kèm một tệp đang chờ tải lên, bytes đã nằm trong kho tệp chờ.
  Future<OutboxEntry> entryWithFile(
    String name, {
    required String mime,
    required int sizeBytes,
  }) async {
    await blobs.put('blob_1', Uint8List(sizeBytes));
    return OutboxEntry(
      clientMessageId: 'c_1',
      accountId: 'u_me',
      target: const OutboxTarget(OutboxTargetKind.dm, 'u_peer'),
      chatId: 'u_peer',
      sequence: 1,
      createdAt: 0,
      windowStartedAt: 0,
      payload: OutboxPayload(
        pendingFile: PendingFile(
          blobKey: 'blob_1',
          name: name,
          mime: mime,
          size: sizeBytes,
        ),
      ),
    );
  }

  Future<void> send(OutboxEntry entry) => container
      .read(outboxDispatcherProvider)
      .send(
        entry,
        blobs: blobs,
        onAttachmentReady: (_) async {},
        onUploadProgress: (_) {},
      );

  group('Chuẩn bị tệp trước khi tải lên', () {
    test(
      'Tin kèm video lớn → tải lên bản nén .mp4, không phải bản gốc',
      () async {
        // given — video 9MB trong 10 giây, bộ nén cho ra 2MB
        final entry = await entryWithFile(
          'IMG_0002.MOV',
          mime: 'video/quicktime',
          sizeBytes: 9 * _mb,
        );
        native.compressedBytes = 2 * _mb;

        // when
        await send(entry);

        // then
        expect(attachments.uploads.single.sizeBytes, 2 * _mb);
        expect(attachments.uploads.single.filename, 'IMG_0002.mp4');
      },
    );

    test(
      'Tin kèm tệp thường → tải lên nguyên bytes, không gọi bộ nén',
      () async {
        final entry = await entryWithFile(
          'report.pdf',
          mime: 'application/pdf',
          sizeBytes: 9 * _mb,
        );

        await send(entry);

        expect(attachments.uploads.single.sizeBytes, 9 * _mb);
        expect(attachments.uploads.single.filename, 'report.pdf');
        expect(native.calls, isEmpty);
      },
    );
  });
}
