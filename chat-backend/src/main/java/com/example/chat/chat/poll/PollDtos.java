package com.example.chat.chat.poll;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;
import java.util.List;

public final class PollDtos {
    private PollDtos() {}

    /**
     * Tạo bình chọn. Resolve hội thoại theo {@code conversationId} (nhóm) hoặc
     * {@code peerId} (DM). {@code options} 2..10 phương án; {@code allowMultiple}
     * cho phép chọn nhiều đáp án.
     */
    public record CreatePollRequest(
            String conversationId,
            String peerId,

            @NotBlank
            @Size(max = 500)
            String question,

            @NotEmpty
            @Size(min = 2, max = 10)
            List<@NotBlank @Size(max = 200) String> options,

            Boolean allowMultiple
    ) {}

    /**
     * Bỏ phiếu — thay toàn bộ lựa chọn hiện tại của user bằng {@code optionIds}.
     * Rỗng = bỏ hết phiếu (huỷ vote). Poll single-choice: tối đa 1 phần tử.
     */
    public record VoteRequest(
            @Size(max = 10) List<@Size(max = 64) String> optionIds
    ) {}

    /**
     * Snapshot trạng thái bình chọn dùng cho cả message payload và realtime
     * {@code poll.updated}. KHÔNG chứa "votedByMe" — client tự suy từ
     * {@code voterIds} vs id của mình, nên 1 payload dùng chung mọi người xem.
     */
    public record PollRef(
            String id,
            String conversationId,
            String creatorId,
            String question,
            boolean allowMultiple,
            boolean closed,
            int totalVoters,
            List<PollOptionRef> options
    ) {
        /**
         * Bản dùng cho tin bình chọn ĐÃ CHUYỂN TIẾP: giữ số phiếu và tổng người
         * tham gia, bỏ danh sách người bình chọn — thành viên hội thoại gốc
         * không bị lộ sang hội thoại đích.
         */
        public PollRef withVotersHidden() {
            List<PollOptionRef> hidden = options.stream()
                    .map(o -> new PollOptionRef(o.id(), o.text(), o.voteCount(), List.of()))
                    .toList();
            return new PollRef(id, conversationId, creatorId, question,
                    allowMultiple, closed, totalVoters, hidden);
        }
    }

    public record PollOptionRef(
            String id,
            String text,
            int voteCount,
            List<String> voterIds
    ) {}
}
