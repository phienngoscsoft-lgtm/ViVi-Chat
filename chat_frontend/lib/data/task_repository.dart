import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/task.dart';

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return TaskRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

class TaskRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;

  TaskRepository(this._api, this._localDb);

  Future<List<Task>> getMyTasks({String? status}) async {
    final path = status != null
        ? '/api/tasks/my?status=$status'
        : '/api/tasks/my';
    final res = await _api.get(path) as List<dynamic>;
    final tasks = res
        .map((e) => Task.fromJson(e as Map<String, dynamic>))
        .toList();
    if (status == null) {
      await _localDb.saveTasks(tasks);
    }
    return tasks;
  }

  Future<List<Task>> getCachedTasks() => _localDb.getTasks();

  List<Task>? getCachedTasksSync() => _localDb.getTasksSync();

  Future<Task> createTask({
    required String title,
    String? description,
    DateTime? dueDate,
    String? conversationId,
    required String assigneeId,
  }) async {
    final res =
        await _api.post(
              '/api/tasks',
              auth: true,
              body: {
                'title': title,
                'description': description,
                'dueDate': dueDate?.toIso8601String(),
                'conversationId': conversationId,
                'assigneeId': assigneeId,
              },
            )
            as Map<String, dynamic>;
    return Task.fromJson(res);
  }

  Future<Task> updateTaskStatus(String taskId, String status) async {
    final res =
        await _api.put(
              '/api/tasks/$taskId/status',
              auth: true,
              body: {'status': status},
            )
            as Map<String, dynamic>;
    return Task.fromJson(res);
  }
}
