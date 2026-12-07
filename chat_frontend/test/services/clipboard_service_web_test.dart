// Chạy trên sự kiện `paste` thật của trình duyệt:
//   flutter test --platform chrome test/services/clipboard_service_web_test.dart
// `flutter test` thường (VM) tự bỏ qua file này.
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:chat_frontend/services/clipboard_service.dart';
import 'package:flutter_test/flutter_test.dart';

@JS('DataTransfer')
extension type _DataTransfer._(JSObject _) implements JSObject {
  external factory _DataTransfer();
  external _DataTransferItemList get items;
}

extension type _DataTransferItemList._(JSObject _) implements JSObject {
  external JSAny? add(_File file);
}

@JS('File')
extension type _File._(JSObject _) implements JSObject {
  external factory _File(
    JSArray<JSAny> parts,
    String name,
    _FileOptions options,
  );
}

extension type _FileOptions._(JSObject _) implements JSObject {
  external factory _FileOptions({String type});
}

@JS('ClipboardEvent')
extension type _ClipboardEvent._(JSObject _) implements JSObject {
  external factory _ClipboardEvent(String type, _ClipboardEventInit init);
  external bool get defaultPrevented;
}

extension type _ClipboardEventInit._(JSObject _) implements JSObject {
  external factory _ClipboardEventInit({
    _DataTransfer clipboardData,
    bool bubbles,
    bool cancelable,
  });
}

extension type _EventTarget._(JSObject _) implements JSObject {
  external bool dispatchEvent(_ClipboardEvent event);
}

@JS('document.body')
external _EventTarget get _documentBody;

/// Đóng vai khung soạn tin: đăng ký lúc dựng, huỷ đăng ký lúc bị huỷ, bằng
/// tear-off của cùng một method lấy ở hai hàm khác nhau — đúng cách khung soạn
/// thật làm ở `initState` và `dispose`.
class _FakeComposer {
  final List<ClipboardFile> receivedFiles = [];
  Completer<void> _received = Completer<void>();

  Future<void> _onPaste(List<ClipboardFile> files) async {
    receivedFiles.addAll(files);
    if (!_received.isCompleted) _received.complete();
  }

  void mount() => ClipboardService.registerPasteHandler(_onPaste);

  void unmount() => ClipboardService.unregisterPasteHandler(_onPaste);

  /// Đọc tệp trong sự kiện paste là bất đồng bộ (FileReader) nên phải chờ.
  Future<void> waitForFiles() =>
      _received.future.timeout(const Duration(seconds: 5));

  void expectNothingReceived() {
    expect(receivedFiles, isEmpty);
    _received = Completer<void>();
  }
}

/// Sự kiện `paste` mang một tệp ảnh, như khi người dùng Ctrl+V ảnh chụp màn
/// hình trong trình duyệt.
_ClipboardEvent _dispatchImagePaste() {
  final clipboardData = _DataTransfer();
  clipboardData.items.add(
    _File(
      [
        Uint8List.fromList([1, 2, 3]).toJS,
      ].toJS,
      'anh-chup.png',
      _FileOptions(type: 'image/png'),
    ),
  );
  final event = _ClipboardEvent(
    'paste',
    _ClipboardEventInit(
      clipboardData: clipboardData,
      bubbles: true,
      cancelable: true,
    ),
  );
  _documentBody.dispatchEvent(event);
  return event;
}

void main() {
  group('Sự kiện paste của trình duyệt tới khung soạn tin', () {
    late _FakeComposer baseComposer;
    late _FakeComposer pushedComposer;

    setUp(() {
      baseComposer = _FakeComposer();
      pushedComposer = _FakeComposer();
    });

    tearDown(() {
      // Huỷ đăng ký hai lần là vô hại; đảm bảo test sau bắt đầu sạch.
      baseComposer.unmount();
      pushedComposer.unmount();
    });

    test('Một khung soạn đang mở → nhận tệp dán', () async {
      baseComposer.mount();

      _dispatchImagePaste();
      await baseComposer.waitForFiles();

      expect(baseComposer.receivedFiles.single.name, 'anh-chup.png');
    });

    test('Hội thoại khác mở chồng lên → khung soạn dựng sau cùng nhận tệp, '
        'khung bên dưới không nhận', () async {
      baseComposer.mount();
      pushedComposer.mount();

      _dispatchImagePaste();
      await pushedComposer.waitForFiles();

      expect(pushedComposer.receivedFiles.single.name, 'anh-chup.png');
      baseComposer.expectNothingReceived();
    });

    test('Hội thoại mở chồng lên đã đóng → khung soạn bên dưới nhận lại tệp '
        'dán dù không đăng ký lại', () async {
      // given — bấm thông báo mở hội thoại B chồng lên A, rồi B đóng
      baseComposer.mount();
      pushedComposer.mount();
      pushedComposer.unmount();

      // when
      final event = _dispatchImagePaste();
      await baseComposer.waitForFiles();

      // then
      expect(baseComposer.receivedFiles.single.name, 'anh-chup.png');
      expect(pushedComposer.receivedFiles, isEmpty);
      expect(
        event.defaultPrevented,
        isTrue,
        reason: 'Không chặn thì trình duyệt dán tên tệp vào ô soạn',
      );
    });

    test('Không còn khung soạn nào → không chặn sự kiện paste', () async {
      baseComposer.mount();
      baseComposer.unmount();

      final event = _dispatchImagePaste();

      expect(event.defaultPrevented, isFalse);
      baseComposer.expectNothingReceived();
    });
  });
}
