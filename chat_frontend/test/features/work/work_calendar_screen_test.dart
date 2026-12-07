import 'package:chat_frontend/data/meeting_repository.dart';
import 'package:chat_frontend/data/task_repository.dart';
import 'package:chat_frontend/data/models/meeting.dart';
import 'package:chat_frontend/data/models/task.dart';
import 'package:chat_frontend/features/work/work_calendar_screen.dart';
import 'package:chat_frontend/features/work/widgets/meeting_card_widget.dart';
import 'package:chat_frontend/features/work/widgets/task_tile_widget.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeMeetingRepository implements MeetingRepository {
  final List<Meeting> meetings;
  _FakeMeetingRepository(this.meetings);

  @override
  Future<List<Meeting>> getMyMeetings() async => meetings;

  @override
  Future<List<Meeting>> getCachedMeetings() async => meetings;

  @override
  List<Meeting> getCachedMeetingsSync() => meetings;

  @override
  Future<Meeting> createMeeting({
    required String title,
    String? description,
    required DateTime startTime,
    required DateTime endTime,
    String? location,
    String? conversationId,
    List<String>? participantUserIds,
  }) async => throw UnimplementedError();

  @override
  Future<Meeting> respondMeeting(String meetingId, String status) async =>
      throw UnimplementedError();
}

class _FakeTaskRepository implements TaskRepository {
  final List<Task> tasks;
  _FakeTaskRepository(this.tasks);

  @override
  Future<List<Task>> getMyTasks({String? status}) async => tasks;

  @override
  Future<List<Task>> getCachedTasks() async => tasks;

  @override
  List<Task> getCachedTasksSync() => tasks;

  @override
  Future<Task> createTask({
    required String title,
    String? description,
    DateTime? dueDate,
    String? conversationId,
    required String assigneeId,
  }) async => throw UnimplementedError();

  @override
  Future<Task> updateTaskStatus(String taskId, String status) async =>
      throw UnimplementedError();
}

Widget _wrap({
  required MeetingRepository meetingRepo,
  required TaskRepository taskRepo,
  String? userId = 'u_1',
}) {
  return ProviderScope(
    overrides: [
      meetingRepositoryProvider.overrideWithValue(meetingRepo),
      taskRepositoryProvider.overrideWithValue(taskRepo),
      myUserIdProvider.overrideWith((ref) => userId),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: const WorkCalendarScreen(),
    ),
  );
}

void main() {
  testWidgets(
    'Hiển thị tab Lịch họp và Nhiệm vụ, render Empty State khi không có dữ liệu',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final meetingRepo = _FakeMeetingRepository([]);
      final taskRepo = _FakeTaskRepository([]);

      await tester.pumpWidget(
        _wrap(meetingRepo: meetingRepo, taskRepo: taskRepo),
      );
      await tester.pumpAndSettle();

      // Kiểm tra Tabs
      expect(find.text('Lịch họp'), findsOneWidget);
      expect(find.text('Nhiệm vụ'), findsOneWidget);

      // Mặc định ở tab Lịch họp -> Hiển thị empty state của cuộc họp
      expect(find.text('Không có cuộc họp nào sắp diễn ra'), findsOneWidget);

      // Chuyển sang tab Nhiệm vụ
      await tester.tap(find.text('Nhiệm vụ'));
      await tester.pumpAndSettle();

      // Hiển thị empty state của nhiệm vụ
      expect(find.text('Không có nhiệm vụ nào cần làm'), findsOneWidget);
    },
  );

  testWidgets('Render danh sách cuộc họp khi có dữ liệu', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final startTime = DateTime.now().add(const Duration(hours: 1));
    final endTime = startTime.add(const Duration(hours: 1));

    final meetings = [
      Meeting(
        id: 'meet_1',
        title: 'Họp giao ban tuần',
        description: 'Báo cáo tiến độ và kế hoạch tuần tới',
        startTime: startTime,
        endTime: endTime,
        location: 'Phòng họp lớn',
        creatorId: 'u_2',
        createdAt: DateTime.now(),
        participants: [
          MeetingParticipant(userId: 'u_1', status: 'pending'),
          MeetingParticipant(userId: 'u_2', status: 'accepted'),
        ],
      ),
    ];

    final meetingRepo = _FakeMeetingRepository(meetings);
    final taskRepo = _FakeTaskRepository([]);

    await tester.pumpWidget(
      _wrap(meetingRepo: meetingRepo, taskRepo: taskRepo),
    );
    await tester.pumpAndSettle();

    // Hiển thị tiêu đề cuộc họp
    expect(find.text('Họp giao ban tuần'), findsOneWidget);
    expect(find.text('Báo cáo tiến độ và kế hoạch tuần tới'), findsOneWidget);
    expect(find.text('Phòng họp lớn'), findsOneWidget);
    expect(find.byType(MeetingCardWidget), findsOneWidget);

    // Vì trạng thái của tôi (u_1) là pending, hiển thị nút đồng ý/từ chối
    expect(find.text('Từ chối'), findsOneWidget);
    expect(find.text('Tham gia'), findsOneWidget);
  });

  testWidgets('Render danh sách nhiệm vụ khi có dữ liệu', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final tasks = [
      Task(
        id: 'task_1',
        title: 'Thiết kế Database',
        description: 'Tạo các bảng cho tính năng lịch',
        dueDate: DateTime.now().add(const Duration(days: 1)),
        status: 'todo',
        assigneeId: 'u_1',
        creatorId: 'u_2',
        createdAt: DateTime.now(),
      ),
    ];

    final meetingRepo = _FakeMeetingRepository([]);
    final taskRepo = _FakeTaskRepository(tasks);

    await tester.pumpWidget(
      _wrap(meetingRepo: meetingRepo, taskRepo: taskRepo),
    );
    await tester.pumpAndSettle();

    // Chuyển sang tab Nhiệm vụ
    await tester.tap(find.text('Nhiệm vụ'));
    await tester.pumpAndSettle();

    // Hiển thị tiêu đề nhiệm vụ
    expect(find.text('Thiết kế Database'), findsOneWidget);
    expect(find.text('Tạo các bảng cho tính năng lịch'), findsOneWidget);
    expect(find.byType(TaskTileWidget), findsOneWidget);
  });
}
