import 'dart:typed_data';

import '../../../data/models/avatar.dart';
import '../../../data/models/message.dart';
import '../widgets/media_gallery_models.dart';
import '../widgets/media_viewer_actions.dart';
import '../widgets/reaction_users_sheet.dart';
import 'media_viewer_session.dart';

/// Chuyển model của trình xem ↔ Map để gửi qua `WindowMethodChannel`.
///
/// Chỉ dùng kiểu mà `StandardMessageCodec` hiểu. Map nhận về từ kênh có kiểu
/// `Map<Object?, Object?>` nên mọi hàm đọc đều đi qua [_stringMap] trước khi
/// giao cho `fromJson` của model.
abstract final class MediaWindowCodec {
  static Map<String, Object?> encodeSession(MediaViewerSession session) => {
    'sessionId': session.sessionId,
    'items': session.items.map(encodeItem).toList(),
    'initialIndex': session.initialIndex,
    'headerTitle': session.headerTitle,
    'capabilities': _encodeCapabilities(session.capabilities),
    'reactions': encodeReactions(session.reactions),
  };

  static MediaViewerSession decodeSession(Object? raw) {
    final map = _stringMap(raw);
    return MediaViewerSession(
      sessionId: map['sessionId'] as String,
      items: decodeItems(map['items']),
      initialIndex: (map['initialIndex'] as num?)?.toInt() ?? 0,
      headerTitle: map['headerTitle'] as String?,
      capabilities: _decodeCapabilities(map['capabilities']),
      reactions: decodeReactions(map['reactions']),
    );
  }

  static Map<String, Object?> encodeDocument(DocumentViewerSession session) => {
    'sessionId': session.sessionId,
    'attachment': session.attachment.toJson(),
  };

  static DocumentViewerSession decodeDocument(Object? raw) {
    final map = _stringMap(raw);
    return DocumentViewerSession(
      sessionId: map['sessionId'] as String,
      attachment: Attachment.fromJson(_stringMap(map['attachment'])),
    );
  }

  static Map<String, Object?> encodeItem(MediaGalleryItem item) => {
    'messageId': item.messageId,
    'senderId': item.senderId,
    'senderName': item.senderName,
    'senderAvatar': item.senderAvatar?.toJson(),
    'attachment': item.attachment.toJson(),
    'tsMillis': item.ts.toUtc().millisecondsSinceEpoch,
    'unsentBytes': item.unsentBytes,
  };

  static MediaGalleryItem decodeItem(Object? raw) {
    final map = _stringMap(raw);
    return MediaGalleryItem(
      messageId: map['messageId'] as String,
      senderId: map['senderId'] as String,
      senderName: map['senderName'] as String,
      senderAvatar: Avatar.fromJsonOrNull(
        _stringMapOrNull(map['senderAvatar']),
      ),
      attachment: Attachment.fromJson(_stringMap(map['attachment'])),
      ts: DateTime.fromMillisecondsSinceEpoch(
        (map['tsMillis'] as num).toInt(),
        isUtc: true,
      ).toLocal(),
      unsentBytes: map['unsentBytes'] as Uint8List?,
    );
  }

  static List<MediaGalleryItem> decodeItems(Object? raw) =>
      (raw as List<Object?>? ?? const []).map(decodeItem).toList();

  static Map<String, Object?> encodePage(MediaGalleryPage page) => {
    'items': page.items.map(encodeItem).toList(),
    'nextBeforeMillis': page.nextBefore?.toUtc().millisecondsSinceEpoch,
  };

  static MediaGalleryPage decodePage(Object? raw) {
    final map = _stringMap(raw);
    final nextBefore = (map['nextBeforeMillis'] as num?)?.toInt();
    return MediaGalleryPage(
      items: decodeItems(map['items']),
      nextBefore: nextBefore == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(nextBefore, isUtc: true),
    );
  }

  static Map<String, Object?> encodeReactions(
    MediaViewerReactionSnapshot snapshot,
  ) => {
    'messageReactions': snapshot.messageReactions,
    'usersByMessage': {
      for (final entry in snapshot.usersByMessage.entries)
        entry.key: entry.value.map(_encodeReactionUser).toList(),
    },
  };

  static MediaViewerReactionSnapshot decodeReactions(Object? raw) {
    final map = _stringMapOrNull(raw);
    if (map == null) return MediaViewerReactionSnapshot.empty;
    final reactions = _stringMap(map['messageReactions']);
    final users = _stringMap(map['usersByMessage']);
    return MediaViewerReactionSnapshot(
      messageReactions: {
        for (final entry in reactions.entries)
          entry.key: _stringMap(
            entry.value,
          ).map((userId, emoji) => MapEntry(userId, emoji as String)),
      },
      usersByMessage: {
        for (final entry in users.entries)
          entry.key: (entry.value as List<Object?>)
              .map(_decodeReactionUser)
              .toList(),
      },
    );
  }

  static Map<String, Object?> _encodeCapabilities(
    MediaViewerCapabilities capabilities,
  ) => {
    'myUserId': capabilities.myUserId,
    'canReact': capabilities.canReact,
    'canViewOriginalMessage': capabilities.canViewOriginalMessage,
    'canLoadMore': capabilities.canLoadMore,
  };

  static MediaViewerCapabilities _decodeCapabilities(Object? raw) {
    final map = _stringMapOrNull(raw);
    if (map == null) return MediaViewerCapabilities.viewOnly;
    return MediaViewerCapabilities(
      myUserId: map['myUserId'] as String?,
      canReact: map['canReact'] == true,
      canViewOriginalMessage: map['canViewOriginalMessage'] == true,
      canLoadMore: map['canLoadMore'] == true,
    );
  }

  static Map<String, Object?> _encodeReactionUser(ReactionUser user) => {
    'userId': user.userId,
    'displayName': user.displayName,
    'emoji': user.emoji,
    'avatar': user.avatar?.toJson(),
    'isMe': user.isMe,
  };

  static ReactionUser _decodeReactionUser(Object? raw) {
    final map = _stringMap(raw);
    return ReactionUser(
      userId: map['userId'] as String,
      displayName: map['displayName'] as String,
      emoji: map['emoji'] as String,
      avatar: Avatar.fromJsonOrNull(_stringMapOrNull(map['avatar'])),
      isMe: map['isMe'] == true,
    );
  }

  static Map<String, dynamic> _stringMap(Object? raw) =>
      _stringMapOrNull(raw) ?? <String, dynamic>{};

  /// Map từ kênh IPC có khoá kiểu `Object?` — ép về `Map<String, dynamic>`,
  /// kể cả các map lồng bên trong, để `fromJson` của model đọc được.
  static Map<String, dynamic>? _stringMapOrNull(Object? raw) {
    if (raw is! Map) return null;
    return raw.map((key, value) => MapEntry(key as String, _normalize(value)));
  }

  static Object? _normalize(Object? value) => switch (value) {
    Map() => _stringMapOrNull(value),
    // Cũng là List nhưng phải giữ nguyên kiểu, không tách ra từng số.
    Uint8List() => value,
    List() => value.map(_normalize).toList(),
    _ => value,
  };
}
