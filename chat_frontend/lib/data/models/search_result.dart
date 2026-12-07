import 'group_hit.dart';
import 'message_hit.dart';
import 'user_summary.dart';

/// Aggregate response cho global search Zalo-style. Một response chứa cả
/// contacts, groups và messages — UI quyết định render gì theo tab hiện tại.
class SearchResult {
  final String query;
  final List<UserSummary> contacts;
  final List<GroupHit> groups;
  final List<MessageHit> messages;

  const SearchResult({
    required this.query,
    required this.contacts,
    this.groups = const [],
    required this.messages,
  });

  static const empty = SearchResult(
    query: '',
    contacts: [],
    groups: [],
    messages: [],
  );

  bool get isEmpty => contacts.isEmpty && groups.isEmpty && messages.isEmpty;

  factory SearchResult.fromJson(Map<String, dynamic> json) => SearchResult(
    query: json['query'] as String? ?? '',
    contacts: (json['contacts'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(UserSummary.fromJson)
        .toList(),
    groups: (json['groups'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(GroupHit.fromJson)
        .toList(),
    messages: (json['messages'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(MessageHit.fromJson)
        .toList(),
  );
}
