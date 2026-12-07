import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/meeting.dart';

final meetingRepositoryProvider = Provider<MeetingRepository>((ref) {
  return MeetingRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

class MeetingRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;

  MeetingRepository(this._api, this._localDb);

  Future<List<Meeting>> getMyMeetings() async {
    final res = await _api.get('/api/meetings/my') as List<dynamic>;
    final meetings = res
        .map((e) => Meeting.fromJson(e as Map<String, dynamic>))
        .toList();
    await _localDb.saveMeetings(meetings);
    return meetings;
  }

  Future<List<Meeting>> getCachedMeetings() => _localDb.getMeetings();

  List<Meeting>? getCachedMeetingsSync() => _localDb.getMeetingsSync();

  Future<Meeting> createMeeting({
    required String title,
    String? description,
    required DateTime startTime,
    required DateTime endTime,
    String? location,
    String? conversationId,
    List<String>? participantUserIds,
  }) async {
    final res =
        await _api.post(
              '/api/meetings',
              auth: true,
              body: {
                'title': title,
                'description': description,
                'startTime': startTime.toIso8601String(),
                'endTime': endTime.toIso8601String(),
                'location': location,
                'conversationId': conversationId,
                'participantUserIds': participantUserIds,
              },
            )
            as Map<String, dynamic>;
    return Meeting.fromJson(res);
  }

  Future<Meeting> respondMeeting(String meetingId, String status) async {
    final res =
        await _api.put(
              '/api/meetings/$meetingId/status?status=$status',
              auth: true,
            )
            as Map<String, dynamic>;
    return Meeting.fromJson(res);
  }
}
