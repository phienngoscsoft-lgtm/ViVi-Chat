import 'package:chat_frontend/services/android_document_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.chat/document_picker');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void mockChannel(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, handler);
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('pick', () {
    test('Trả tên + dung lượng provider báo, chưa sao chép nội dung', () async {
      mockChannel((call) async {
        expect(call.method, 'pick');
        return [
          {'uri': 'content://a', 'name': 'big.run', 'size': 580000000},
          {'uri': 'content://b', 'name': 'unknown.bin', 'size': null},
        ];
      });

      final documents = await AndroidDocumentPicker().pick();

      expect(documents, hasLength(2));
      expect(documents![0].name, 'big.run');
      expect(documents[0].size, 580000000);
      expect(
        documents[1].size,
        isNull,
        reason: 'provider không biết dung lượng',
      );
    });

    test('Người dùng đóng trình chọn → null', () async {
      mockChannel((_) async => null);

      expect(await AndroidDocumentPicker().pick(), isNull);
    });
  });

  group('readBytes', () {
    test(
      'Native báo too_large khi sao chép → DocumentTooLargeException',
      () async {
        mockChannel((call) async {
          expect(call.arguments['maxBytes'], 200);
          throw PlatformException(code: 'too_large');
        });

        final future = AndroidDocumentPicker().readBytes(
          const PickedDocument(uri: 'content://b', name: 'unknown.bin'),
          maxBytes: 200,
        );

        await expectLater(future, throwsA(isA<DocumentTooLargeException>()));
      },
    );

    test('Lỗi sao chép khác được ném lại nguyên vẹn', () async {
      mockChannel((_) async => throw PlatformException(code: 'copy_failed'));

      final future = AndroidDocumentPicker().readBytes(
        const PickedDocument(uri: 'content://b', name: 'x.pdf'),
        maxBytes: 200,
      );

      await expectLater(future, throwsA(isA<PlatformException>()));
    });
  });
}
