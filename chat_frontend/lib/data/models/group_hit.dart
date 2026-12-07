import 'avatar.dart';

class GroupHit {
  final String id;
  final String name;
  final Avatar? avatar;
  final int memberCount;

  const GroupHit({
    required this.id,
    required this.name,
    this.avatar,
    required this.memberCount,
  });

  factory GroupHit.fromJson(Map<String, dynamic> json) => GroupHit(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    avatar: json['avatar'] != null
        ? Avatar.fromJson(json['avatar'] as Map<String, dynamic>)
        : null,
    memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'avatar': avatar?.toJson(),
    'memberCount': memberCount,
  };
}
