import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/meeting_repository.dart';
import '../../data/task_repository.dart';
import '../../data/models/meeting.dart';
import '../../data/models/task.dart';

final myMeetingsProvider =
    AsyncNotifierProvider.autoDispose<MyMeetingsNotifier, List<Meeting>>(() {
      return MyMeetingsNotifier();
    });

class MyMeetingsNotifier extends AutoDisposeAsyncNotifier<List<Meeting>> {
  @override
  FutureOr<List<Meeting>> build() {
    final repo = ref.watch(meetingRepositoryProvider);
    final cached = repo.getCachedMeetingsSync();
    _fetchFresh();
    if (cached != null) {
      return cached;
    }
    return repo.getMyMeetings();
  }

  Future<void> _fetchFresh() async {
    try {
      final repo = ref.read(meetingRepositoryProvider);
      final fresh = await repo.getMyMeetings();
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}

final myTasksProvider =
    AsyncNotifierProvider.autoDispose<MyTasksNotifier, List<Task>>(() {
      return MyTasksNotifier();
    });

class MyTasksNotifier extends AutoDisposeAsyncNotifier<List<Task>> {
  @override
  FutureOr<List<Task>> build() {
    final repo = ref.watch(taskRepositoryProvider);
    final cached = repo.getCachedTasksSync();
    _fetchFresh();
    if (cached != null) {
      return cached;
    }
    return repo.getMyTasks();
  }

  Future<void> _fetchFresh() async {
    try {
      final repo = ref.read(taskRepositoryProvider);
      final fresh = await repo.getMyTasks();
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}
