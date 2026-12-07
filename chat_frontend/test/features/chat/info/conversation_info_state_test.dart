import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_state.dart';
import 'package:flutter_test/flutter_test.dart';

const _conversationId = 'c_1';

ChatMessage _message({String contentType = 'text', String text = ''}) =>
    ChatMessage(
      id: 'm_1',
      from: 'u_peer',
      to: 'u_me',
      text: text,
      ts: 1000,
      contentType: contentType,
    );

/// Spec 013 FR-033 — tin mới tới thì panel thông tin nạp lại đúng phần bị ảnh
/// hưởng, và chỉ phần đó: panel mở cạnh một nhóm đông mà nạp lại cả 4 nguồn
/// cho mỗi tin chữ là phí request vô ích.
void main() {
  group('infoPanelProvidersAffectedBy', () {
    test('Tin ảnh → nạp lại số đếm + kho ảnh', () {
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(contentType: 'image'),
      );

      expect(affected, [
        conversationInfoProvider(_conversationId),
        conversationMediaProvider(_conversationId),
      ]);
    });

    test('Tin video → nạp lại số đếm + kho ảnh', () {
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(contentType: 'video'),
      );

      expect(affected, [
        conversationInfoProvider(_conversationId),
        conversationMediaProvider(_conversationId),
      ]);
    });

    test('Tin tệp → nạp lại số đếm + kho tệp', () {
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(contentType: 'file'),
      );

      expect(affected, [
        conversationInfoProvider(_conversationId),
        conversationFilesProvider(_conversationId),
      ]);
    });

    test('Tin chữ có link → nạp lại số đếm + kho link', () {
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(text: 'Xem https://flutter.dev nhé'),
      );

      expect(affected, [
        conversationInfoProvider(_conversationId),
        conversationLinksProvider(_conversationId),
      ]);
    });

    test('Ảnh kèm chú thích có link → nạp lại cả kho ảnh lẫn kho link', () {
      // spec 013 C10: tin này nằm ở cả hai kho
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(contentType: 'image', text: 'ảnh từ http://example.com'),
      );

      expect(
        affected,
        containsAll([
          conversationMediaProvider(_conversationId),
          conversationLinksProvider(_conversationId),
        ]),
      );
    });

    test('Tin chữ thường → không nạp lại gì', () {
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(text: 'chào buổi sáng'),
      );

      expect(affected, isEmpty);
    });

    test('Tin sticker → không nạp lại gì (sticker không vào kho nào)', () {
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(contentType: 'sticker'),
      );

      expect(affected, isEmpty);
    });

    test('Chữ "www.example.com" không có http(s) → không coi là link', () {
      // Cùng quy tắc với UrlExtractor phía backend — lệch nhau thì panel nạp
      // lại mà kho link vẫn không có gì mới.
      final affected = infoPanelProvidersAffectedBy(
        _conversationId,
        _message(text: 'vào www.example.com'),
      );

      expect(affected, isEmpty);
    });
  });
}
