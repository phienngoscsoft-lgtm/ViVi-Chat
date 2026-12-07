class Task {
  final String id;
  final String title;
  final String? description;
  final DateTime? dueDate;
  final String status;
  final String? conversationId;
  final String assigneeId;
  final String creatorId;
  final DateTime createdAt;
  final DateTime? completedAt;

  Task({
    required this.id,
    required this.title,
    this.description,
    this.dueDate,
    required this.status,
    this.conversationId,
    required this.assigneeId,
    required this.creatorId,
    required this.createdAt,
    this.completedAt,
  });

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    dueDate: json['dueDate'] != null
        ? DateTime.parse(json['dueDate'] as String)
        : null,
    status: json['status'] as String? ?? 'todo',
    conversationId: json['conversationId'] as String?,
    assigneeId: json['assigneeId'] as String,
    creatorId: json['creatorId'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    completedAt: json['completedAt'] != null
        ? DateTime.parse(json['completedAt'] as String)
        : null,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'dueDate': dueDate?.toIso8601String(),
    'status': status,
    'conversationId': conversationId,
    'assigneeId': assigneeId,
    'creatorId': creatorId,
    'createdAt': createdAt.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
  };
}
