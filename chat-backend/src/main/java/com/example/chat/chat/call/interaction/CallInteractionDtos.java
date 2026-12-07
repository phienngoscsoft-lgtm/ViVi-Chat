package com.example.chat.chat.call.interaction;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.util.List;

/**
 * Feature 022 — DTO request/response cho bình chọn & Hỏi–Đáp trong cuộc gọi.
 * Không lộ entity ra controller (Constitution II). Giới hạn số/độ dài chi tiết
 * kiểm ở service theo {@link CallInteractionProperties}; {@code @Size} ở đây chỉ
 * là lưới an toàn khớp cột DB.
 */
public final class CallInteractionDtos {
    private CallInteractionDtos() {}

    // ---- Poll ----

    public record CreatePollRequest(
            @NotBlank @Size(max = 500) String question,
            @NotBlank @Pattern(regexp = "single|multiple",
                    message = "type phải là 'single' hoặc 'multiple'") String type,
            @NotEmpty @Size(max = 10) List<@NotBlank @Size(max = 200) String> options
    ) {}

    public record VoteRequest(
            @NotEmpty @Size(max = 10) List<@NotBlank @Size(max = 64) String> optionIds
    ) {}

    public record OptionResult(String optionId, String text, int voteCount) {}

    /** {@code myVote}: các optionId người gọi đã chọn (null nếu chưa bỏ phiếu). */
    public record PollView(
            String id,
            String question,
            String type,
            boolean closed,
            List<OptionResult> options,
            List<String> myVote
    ) {}

    public record PollsSnapshot(PollView activePoll, List<PollView> history) {}

    // ---- Q&A ----

    public record AskQuestionRequest(
            @NotBlank @Size(max = 1000) String text
    ) {}

    public record UpvoteRequest(@NotNull Boolean up) {}

    public record AnswerRequest(@NotNull Boolean answered) {}

    public record QuestionView(
            String id,
            String text,
            String askerId,
            boolean answered,
            int upvoteCount,
            boolean upvotedByMe,
            long createdAt
    ) {}

    public record QuestionsSnapshot(List<QuestionView> questions) {}
}
