/// Feature Bình chọn — mirror `PollDtos.PollRef` backend. `votedByMe` được suy
/// client-side từ `voterIds` vs id của mình, nên payload realtime dùng chung
/// cho mọi người xem.
class PollOption {
  final String id;
  final String text;
  final int voteCount;
  final List<String> voterIds;

  const PollOption({
    required this.id,
    required this.text,
    this.voteCount = 0,
    this.voterIds = const [],
  });

  factory PollOption.fromJson(Map<String, dynamic> json) => PollOption(
    id: json['id'] as String,
    text: json['text'] as String,
    voteCount: (json['voteCount'] as num?)?.toInt() ?? 0,
    voterIds:
        (json['voterIds'] as List?)?.map((e) => e as String).toList() ??
        const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'voteCount': voteCount,
    'voterIds': voterIds,
  };
}

class Poll {
  final String id;
  final String conversationId;
  final String creatorId;
  final String question;
  final bool allowMultiple;
  final bool closed;
  final int totalVoters;
  final List<PollOption> options;

  const Poll({
    required this.id,
    required this.conversationId,
    required this.creatorId,
    required this.question,
    required this.allowMultiple,
    required this.closed,
    required this.totalVoters,
    required this.options,
  });

  factory Poll.fromJson(Map<String, dynamic> json) => Poll(
    id: json['id'] as String,
    conversationId: (json['conversationId'] as String?) ?? '',
    creatorId: (json['creatorId'] as String?) ?? '',
    question: json['question'] as String,
    allowMultiple: json['allowMultiple'] as bool? ?? false,
    closed: json['closed'] as bool? ?? false,
    totalVoters: (json['totalVoters'] as num?)?.toInt() ?? 0,
    options:
        (json['options'] as List?)
            ?.cast<Map<String, dynamic>>()
            .map(PollOption.fromJson)
            .toList() ??
        const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'conversationId': conversationId,
    'creatorId': creatorId,
    'question': question,
    'allowMultiple': allowMultiple,
    'closed': closed,
    'totalVoters': totalVoters,
    'options': options.map((o) => o.toJson()).toList(),
  };

  /// Các optionId mà [userId] đã chọn.
  List<String> selectedOptionIds(String userId) => options
      .where((o) => o.voterIds.contains(userId))
      .map((o) => o.id)
      .toList();

  bool votedByMe(String userId) =>
      options.any((o) => o.voterIds.contains(userId));
}
