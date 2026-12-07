import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/note.dart';

/// Ghi chú bảng tin mang theo avatar tác giả (backend `NoteView.creatorAvatar`)
/// để thẻ ghi chú vẽ ảnh thật thay vì chữ cái đầu — kể cả khi tác giả đã rời
/// nhóm nên không còn trong danh sách thành viên.
void main() {
  group('Note.fromJson — avatar tác giả', () {
    test('có creatorAvatar → parse đủ 4 size URL', () {
      final note = Note.fromJson({
        'id': 'note_1',
        'conversationId': 'c_1',
        'creatorId': 'u_1',
        'creatorDisplayName': 'Ngô Văn Phiên',
        'creatorAvatar': {
          'smallUrl': 'http://cdn.test/user/k/64.jpg',
          'mediumUrl': 'http://cdn.test/user/k/128.jpg',
          'largeUrl': 'http://cdn.test/user/k/256.jpg',
          'xlargeUrl': 'http://cdn.test/user/k/512.jpg',
        },
        'content': 'Nhớ mang laptop',
        'createdAt': 1,
        'updatedAt': 1,
        'edited': false,
        'pinned': false,
      });

      expect(note.creatorAvatar, isNotNull);
      expect(note.creatorAvatar!.mediumUrl, 'http://cdn.test/user/k/128.jpg');
    });

    test('thiếu creatorAvatar → null (client tự vẽ chữ cái đầu)', () {
      final note = Note.fromJson({
        'id': 'note_2',
        'conversationId': 'c_1',
        'creatorId': 'u_2',
        'creatorDisplayName': 'Người chưa đặt ảnh',
        'content': 'Ghi chú',
        'createdAt': 1,
        'updatedAt': 1,
        'edited': false,
        'pinned': false,
      });

      expect(note.creatorAvatar, isNull);
    });
  });
}
