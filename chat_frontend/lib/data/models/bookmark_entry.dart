import 'avatar.dart';
import 'message.dart';

/// Kết quả PUT bookmark — server trả state sau update. `bookmarkedAt = null`
/// khi `bookmarked = false`.
class BookmarkState {
  final String messageId;
  final bool bookmarked;
  final int? bookmarkedAt;
  const BookmarkState({
    required this.messageId,
    required this.bookmarked,
    this.bookmarkedAt,
  });
}

/// Một entry trong màn "Tin nhắn quan trọng" — gắn tin gốc với DM nó thuộc về.
class BookmarkEntry {
  final ChatMessage message;
  final OriginDmInfo originDm;
  final int bookmarkedAt;
  final BookmarkPeer sender;

  const BookmarkEntry({
    required this.message,
    required this.originDm,
    required this.bookmarkedAt,
    required this.sender,
  });

  factory BookmarkEntry.fromJson(Map<String, dynamic> json) => BookmarkEntry(
    message: ChatMessage.fromJson(json['message'] as Map<String, dynamic>),
    originDm: OriginDmInfo.fromJson(json['originDm'] as Map<String, dynamic>),
    bookmarkedAt: (json['bookmarkedAt'] as num).toInt(),
    sender: BookmarkPeer.fromJson(json['sender'] as Map<String, dynamic>),
  );

  Map<String, dynamic> toJson() => {
    'message': message.toJson(),
    'originDm': originDm.toJson(),
    'bookmarkedAt': bookmarkedAt,
    'sender': sender.toJson(),
  };

  DateTime get bookmarkedDateTime =>
      DateTime.fromMillisecondsSinceEpoch(bookmarkedAt);
}

class OriginDmInfo {
  final String conversationId;
  final BookmarkPeer peer;

  const OriginDmInfo({required this.conversationId, required this.peer});

  factory OriginDmInfo.fromJson(Map<String, dynamic> json) => OriginDmInfo(
    conversationId: json['conversationId'] as String,
    peer: BookmarkPeer.fromJson(json['peer'] as Map<String, dynamic>),
  );

  Map<String, dynamic> toJson() => {
    'conversationId': conversationId,
    'peer': peer.toJson(),
  };
}

class BookmarkPeer {
  final String id;
  final String username;
  final String displayName;
  final Avatar? avatar;

  const BookmarkPeer({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatar,
  });

  factory BookmarkPeer.fromJson(Map<String, dynamic> json) => BookmarkPeer(
    id: json['id'] as String,
    username: json['username'] as String,
    displayName: json['displayName'] as String,
    avatar: Avatar.fromJsonOrNull(json['avatar']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    if (avatar != null) 'avatar': avatar!.toJson(),
  };
}

/// Trang kết quả bookmark từ `GET /api/me/bookmarks`.
class BookmarkListPage {
  final List<BookmarkEntry> items;
  final int? nextBefore;
  final bool hasMore;

  const BookmarkListPage({
    required this.items,
    this.nextBefore,
    required this.hasMore,
  });

  factory BookmarkListPage.fromJson(Map<String, dynamic> json) =>
      BookmarkListPage(
        items: (json['items'] as List)
            .cast<Map<String, dynamic>>()
            .map(BookmarkEntry.fromJson)
            .toList(growable: false),
        nextBefore: (json['nextBefore'] as num?)?.toInt(),
        hasMore: json['hasMore'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
    'items': items.map((i) => i.toJson()).toList(),
    if (nextBefore != null) 'nextBefore': nextBefore,
    'hasMore': hasMore,
  };
}
