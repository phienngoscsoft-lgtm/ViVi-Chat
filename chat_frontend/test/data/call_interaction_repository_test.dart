import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/call_interaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

/// Feature 022 — REST client poll/Q&A. Kiểm path/body đúng contract và parse DTO.
/// Contract: specs/022-call-polls-qa/contracts/rest-api.md.
void main() {
  late _MockApiClient api;
  late CallInteractionRepository repo;

  const callId = 'call_1';

  setUp(() {
    api = _MockApiClient();
    repo = CallInteractionRepository(api);
  });

  group('Poll', () {
    test('createPoll POST đúng path + body và parse PollView', () async {
      // given
      when(() => api.post(any(), body: any(named: 'body'))).thenAnswer(
        (_) async => {
          'id': 'cpoll_1',
          'question': 'Khung giờ?',
          'type': 'single',
          'closed': false,
          'options': [
            {'optionId': 'cpopt_1', 'text': '9h', 'voteCount': 0},
            {'optionId': 'cpopt_2', 'text': '14h', 'voteCount': 0},
          ],
          'myVote': null,
        },
      );

      // when
      final poll = await repo.createPoll(
        callId,
        question: 'Khung giờ?',
        type: 'single',
        options: ['9h', '14h'],
      );

      // then
      final captured = verify(
        () => api.post(captureAny(), body: captureAny(named: 'body')),
      ).captured;
      expect(captured[0], '/api/calls/call_1/polls');
      expect(captured[1], {
        'question': 'Khung giờ?',
        'type': 'single',
        'options': ['9h', '14h'],
      });
      expect(poll.id, 'cpoll_1');
      expect(poll.options, hasLength(2));
      expect(poll.hasVoted, isFalse);
    });

    test('vote POST đúng path + optionIds, response mang myVote', () async {
      when(() => api.post(any(), body: any(named: 'body'))).thenAnswer(
        (_) async => {
          'id': 'cpoll_1',
          'question': 'Khung giờ?',
          'type': 'single',
          'closed': false,
          'options': [
            {'optionId': 'cpopt_1', 'text': '9h', 'voteCount': 1},
          ],
          'myVote': ['cpopt_1'],
        },
      );

      final poll = await repo.vote(callId, 'cpoll_1', ['cpopt_1']);

      final captured = verify(
        () => api.post(captureAny(), body: captureAny(named: 'body')),
      ).captured;
      expect(captured[0], '/api/calls/call_1/polls/cpoll_1/vote');
      expect(captured[1], {
        'optionIds': ['cpopt_1'],
      });
      expect(poll.myVote, ['cpopt_1']);
      expect(poll.hasVoted, isTrue);
    });

    test('getPolls parse activePoll + history', () async {
      when(() => api.get(any())).thenAnswer(
        (_) async => {
          'activePoll': {
            'id': 'cpoll_2',
            'question': 'Q',
            'type': 'multiple',
            'closed': false,
            'options': [],
            'myVote': null,
          },
          'history': [
            {
              'id': 'cpoll_1',
              'question': 'Q0',
              'type': 'single',
              'closed': true,
              'options': [],
            },
          ],
        },
      );

      final snapshot = await repo.getPolls(callId);

      verify(() => api.get('/api/calls/call_1/polls')).called(1);
      expect(snapshot.activePoll?.id, 'cpoll_2');
      expect(snapshot.activePoll?.isMultiple, isTrue);
      expect(snapshot.history, hasLength(1));
      expect(snapshot.history.first.closed, isTrue);
    });
  });

  group('Q&A', () {
    test('askQuestion POST đúng path + text và parse QuestionView', () async {
      when(() => api.post(any(), body: any(named: 'body'))).thenAnswer(
        (_) async => {
          'id': 'cq_1',
          'text': 'Slide 3?',
          'askerId': 'u_1',
          'answered': false,
          'upvoteCount': 0,
          'upvotedByMe': false,
          'createdAt': 1700000000,
        },
      );

      final question = await repo.askQuestion(callId, 'Slide 3?');

      final captured = verify(
        () => api.post(captureAny(), body: captureAny(named: 'body')),
      ).captured;
      expect(captured[0], '/api/calls/call_1/questions');
      expect(captured[1], {'text': 'Slide 3?'});
      expect(question.id, 'cq_1');
      expect(question.answered, isFalse);
    });

    test('upvoteQuestion gửi up flag và parse upvotedByMe', () async {
      when(() => api.post(any(), body: any(named: 'body'))).thenAnswer(
        (_) async => {
          'id': 'cq_1',
          'text': 'Slide 3?',
          'askerId': 'u_1',
          'answered': false,
          'upvoteCount': 1,
          'upvotedByMe': true,
          'createdAt': 1700000000,
        },
      );

      final question = await repo.upvoteQuestion(callId, 'cq_1', up: true);

      final captured = verify(
        () => api.post(captureAny(), body: captureAny(named: 'body')),
      ).captured;
      expect(captured[0], '/api/calls/call_1/questions/cq_1/upvote');
      expect(captured[1], {'up': true});
      expect(question.upvoteCount, 1);
      expect(question.upvotedByMe, isTrue);
    });

    test('getQuestions parse danh sách câu hỏi', () async {
      when(() => api.get(any())).thenAnswer(
        (_) async => {
          'questions': [
            {
              'id': 'cq_1',
              'text': 'A',
              'askerId': 'u_1',
              'answered': true,
              'upvoteCount': 3,
              'upvotedByMe': false,
              'createdAt': 1700000000,
            },
          ],
        },
      );

      final questions = await repo.getQuestions(callId);

      verify(() => api.get('/api/calls/call_1/questions')).called(1);
      expect(questions, hasLength(1));
      expect(questions.first.answered, isTrue);
      expect(questions.first.upvoteCount, 3);
    });
  });
}
