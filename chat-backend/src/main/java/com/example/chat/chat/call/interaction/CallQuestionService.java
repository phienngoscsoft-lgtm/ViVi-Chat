package com.example.chat.chat.call.interaction;

import com.example.chat.chat.call.CallEntity;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Feature 022 — Hỏi–Đáp trong cuộc gọi. Participant đặt câu hỏi + upvote
 * (idempotent, R3); host đánh dấu đã trả lời. Danh sách ưu tiên theo upvote
 * (FR-013b). Realtime qua {@link CallInteractionRealtimePublisher}.
 */
@Service
public class CallQuestionService {

    public static final String EVENT_CREATED = "call.qa.created";
    public static final String EVENT_UPDATED = "call.qa.updated";

    private final CallQuestionRepository questionRepo;
    private final CallQuestionUpvoteRepository upvoteRepo;
    private final CallInteractionAccess access;
    private final CallInteractionRealtimePublisher publisher;
    private final CallInteractionProperties props;

    public CallQuestionService(CallQuestionRepository questionRepo,
                               CallQuestionUpvoteRepository upvoteRepo,
                               CallInteractionAccess access,
                               CallInteractionRealtimePublisher publisher,
                               CallInteractionProperties props) {
        this.questionRepo = questionRepo;
        this.upvoteRepo = upvoteRepo;
        this.access = access;
        this.publisher = publisher;
        this.props = props;
    }

    @Transactional
    public CallInteractionDtos.QuestionView ask(String userId, String callId, String text) {
        access.requireLiveCall(callId);
        access.requireParticipant(callId, userId);

        String trimmed = text == null ? "" : text.trim();
        if (trimmed.isEmpty()) {
            throw ApiException.badRequest("EMPTY_QUESTION", "Câu hỏi không được để trống");
        }
        if (trimmed.length() > props.questionTextMaxLength()) {
            throw ApiException.badRequest("QUESTION_TOO_LONG", "Câu hỏi quá dài");
        }

        Instant now = Instant.now();
        String id = "cq_" + UlidCreator.nextUlid();
        questionRepo.save(new CallQuestionEntity(id, callId, userId, trimmed, false, null, 0, now));

        CallQuestionEntity question = questionRepo.findById(id).orElseThrow();
        publisher.broadcast(callId, EVENT_CREATED, buildView(question, false));
        return buildView(question, false);
    }

    @Transactional
    public CallInteractionDtos.QuestionView answer(String userId, String callId,
                                                   String questionId, boolean answered) {
        CallEntity call = access.requireLiveCall(callId);
        access.requireHost(call, userId);
        CallQuestionEntity question = requireQuestionInCall(questionId, callId);

        question.setAnswered(answered);
        question.setAnsweredAt(answered ? Instant.now() : null);
        questionRepo.save(question);

        boolean upvotedByHost = upvoteRepo.existsByQuestionIdAndUserId(questionId, userId);
        publisher.broadcast(callId, EVENT_UPDATED, buildView(question, false));
        return buildView(question, upvotedByHost);
    }

    @Transactional
    public CallInteractionDtos.QuestionView upvote(String userId, String callId,
                                                   String questionId, boolean up) {
        access.requireLiveCall(callId);
        access.requireParticipant(callId, userId);
        CallQuestionEntity question = requireQuestionInCall(questionId, callId);

        boolean exists = upvoteRepo.existsByQuestionIdAndUserId(questionId, userId);
        if (up && !exists) {
            upvoteRepo.save(new CallQuestionUpvoteEntity(questionId, userId, Instant.now()));
            question.setUpvoteCount(question.getUpvoteCount() + 1);
            questionRepo.save(question);
        } else if (!up && exists) {
            upvoteRepo.deleteById(new CallQuestionUpvoteEntity.Key(questionId, userId));
            question.setUpvoteCount(Math.max(0, question.getUpvoteCount() - 1));
            questionRepo.save(question);
        }

        publisher.broadcast(callId, EVENT_UPDATED, buildView(question, false));
        return buildView(question, up);
    }

    @Transactional(readOnly = true)
    public CallInteractionDtos.QuestionsSnapshot getQuestions(String userId, String callId) {
        access.requireLiveCall(callId);
        access.requireParticipant(callId, userId);

        List<CallQuestionEntity> questions =
                questionRepo.findByCallIdOrderByUpvoteCountDescCreatedAtAsc(callId);
        Set<String> upvotedByMe = questions.isEmpty() ? Set.of()
                : upvoteRepo.findByUserIdAndQuestionIdIn(userId,
                        questions.stream().map(CallQuestionEntity::getId).toList()).stream()
                    .map(CallQuestionUpvoteEntity::getQuestionId)
                    .collect(Collectors.toSet());

        List<CallInteractionDtos.QuestionView> views = questions.stream()
                .map(q -> buildView(q, upvotedByMe.contains(q.getId())))
                .toList();
        return new CallInteractionDtos.QuestionsSnapshot(views);
    }

    /** Khoá dòng câu hỏi — mọi lối gọi hàm này đều sắp ghi lại nó. */
    private CallQuestionEntity requireQuestionInCall(String questionId, String callId) {
        CallQuestionEntity question = questionRepo.findByIdForUpdate(questionId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy câu hỏi"));
        if (!question.getCallId().equals(callId)) {
            throw ApiException.notFound("Không tìm thấy câu hỏi");
        }
        return question;
    }

    private CallInteractionDtos.QuestionView buildView(CallQuestionEntity q, boolean upvotedByMe) {
        return new CallInteractionDtos.QuestionView(
                q.getId(), q.getText(), q.getAskerId(), q.isAnswered(),
                q.getUpvoteCount(), upvotedByMe, q.getCreatedAt().toEpochMilli());
    }
}
