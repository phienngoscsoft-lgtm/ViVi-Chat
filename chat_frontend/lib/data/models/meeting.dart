class MeetingParticipant {
  final String userId;
  final String status;

  MeetingParticipant({required this.userId, required this.status});

  factory MeetingParticipant.fromJson(Map<String, dynamic> json) =>
      MeetingParticipant(
        userId: json['userId'] as String,
        status: json['status'] as String? ?? 'pending',
      );

  Map<String, dynamic> toJson() => {'userId': userId, 'status': status};
}

class Meeting {
  final String id;
  final String title;
  final String? description;
  final DateTime startTime;
  final DateTime endTime;
  final String? location;
  final String? conversationId;
  final String creatorId;
  final DateTime createdAt;
  final List<MeetingParticipant> participants;

  Meeting({
    required this.id,
    required this.title,
    this.description,
    required this.startTime,
    required this.endTime,
    this.location,
    this.conversationId,
    required this.creatorId,
    required this.createdAt,
    required this.participants,
  });

  factory Meeting.fromJson(Map<String, dynamic> json) => Meeting(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    startTime: DateTime.parse(json['startTime'] as String),
    endTime: DateTime.parse(json['endTime'] as String),
    location: json['location'] as String?,
    conversationId: json['conversationId'] as String?,
    creatorId: json['creatorId'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    participants:
        (json['participants'] as List?)
            ?.map((e) => MeetingParticipant.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime.toIso8601String(),
    'location': location,
    'conversationId': conversationId,
    'creatorId': creatorId,
    'createdAt': createdAt.toIso8601String(),
    'participants': participants.map((e) => e.toJson()).toList(),
  };
}
