class Appointment {
  final String id;
  final String title;
  final int appointmentTime;
  final String repeatType;
  final String status;
  final String creatorId;
  final bool remindAll;
  final List<String> assigneeIds;

  Appointment({
    required this.id,
    required this.title,
    required this.appointmentTime,
    required this.repeatType,
    required this.status,
    required this.creatorId,
    required this.remindAll,
    required this.assigneeIds,
  });

  factory Appointment.fromJson(Map<String, dynamic> json) => Appointment(
    id: json['id'] as String,
    title: json['title'] as String,
    appointmentTime: (json['appointmentTime'] as num).toInt(),
    repeatType: json['repeatType'] as String? ?? 'none',
    status: json['status'] as String? ?? 'active',
    creatorId: json['creatorId'] as String,
    remindAll: json['remindAll'] as bool? ?? true,
    assigneeIds: (json['assigneeIds'] as List?)?.cast<String>() ?? const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'appointmentTime': appointmentTime,
    'repeatType': repeatType,
    'status': status,
    'creatorId': creatorId,
    'remindAll': remindAll,
    'assigneeIds': assigneeIds,
  };
}
