import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/note.dart';

final noteRepositoryProvider = Provider<NoteRepository>((ref) {
  return NoteRepository(ref.watch(apiClientProvider));
});

/// Feature 027 — ghi chú của hội thoại (Bảng tin hội thoại).
///
/// Quyền do backend áp: mọi thành viên tạo được, chỉ tác giả sửa, tác giả hoặc
/// quản trị viên xoá.
class NoteRepository {
  final ApiClient _api;
  NoteRepository(this._api);

  Future<List<Note>> list({String? conversationId, String? peerId}) async {
    final query = <String, String>{
      'conversationId': ?conversationId,
      'peerId': ?peerId,
    };
    final qs = query.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final res = await _api.get('/api/notes?$qs') as List<dynamic>;
    return res
        .cast<Map<String, dynamic>>()
        .map(Note.fromJson)
        .toList(growable: false);
  }

  Future<Note> create({
    String? conversationId,
    String? peerId,
    required String content,
    bool pinned = false,
  }) async {
    final res =
        await _api.post(
              '/api/notes',
              body: {
                'conversationId': ?conversationId,
                'peerId': ?peerId,
                'content': content,
                'pinned': pinned,
              },
            )
            as Map<String, dynamic>;
    return Note.fromJson(res);
  }

  /// Áp bản nháp vừa soạn lên một ghi chú đã có.
  ///
  /// Nội dung và cờ ghim là hai endpoint riêng với hai mức quyền khác nhau, nên
  /// chỉ gọi cái nào thực sự đổi — tránh 403 vô cớ khi quản trị viên chỉ đổi
  /// ghim của ghi chú người khác.
  Future<void> applyDraft(
    Note note, {
    required String content,
    required bool pinned,
  }) async {
    if (content != note.content) await update(note.id, content);
    if (pinned != note.pinned) await setPinned(note.id, pinned);
  }

  /// Ghim / bỏ ghim ghi chú lên đầu bảng tin — tác giả hoặc quản trị viên nhóm.
  Future<Note> setPinned(String noteId, bool pinned) async {
    final res =
        await _api.put('/api/notes/$noteId/pin', body: {'pinned': pinned})
            as Map<String, dynamic>;
    return Note.fromJson(res);
  }

  Future<Note> update(String noteId, String content) async {
    final res =
        await _api.put('/api/notes/$noteId', body: {'content': content})
            as Map<String, dynamic>;
    return Note.fromJson(res);
  }

  Future<void> delete(String noteId) async {
    await _api.delete('/api/notes/$noteId');
  }
}
