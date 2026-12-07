package com.example.chat.chat.call;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Pattern;

import java.time.Instant;
import java.util.List;

public final class CallDtos {
    private CallDtos() {}

    /**
     * Bắt đầu cuộc gọi — FR-001. Resolve hội thoại theo {@code conversationId}
     * (nhóm) hoặc {@code peerId} (DM) — cùng khuôn {@code CreatePollRequest}.
     */
    public record CreateCallRequest(
            String conversationId,
            String peerId,
            @NotBlank @Pattern(regexp = "audio|video") String mediaType
    ) {}

    /**
     * Mời thêm người vào cuộc gọi đang diễn ra (mô hình Zalo): người được mời
     * chỉ tham gia phiên gọi, không trở thành thành viên hội thoại.
     */
    public record InviteRequest(
            @NotEmpty List<@NotBlank String> userIds
    ) {}

    /** Trạng thái cuộc gọi trả về REST (schema `Call` trong contracts/call-api.yaml). */
    public record CallResponse(
            String id,
            String conversationId,
            String initiatorId,
            String mediaType,
            String status,
            String outcome,
            int participantCount,
            Instant ringStartedAt,
            Instant answeredAt
    ) {
        public static CallResponse of(CallEntity call, int participantCount) {
            return new CallResponse(call.getId(), call.getConversationId(),
                    call.getInitiatorId(), call.getMediaType(), call.getStatus(),
                    call.getOutcome(), participantCount,
                    call.getRingStartedAt(), call.getAnsweredAt());
        }
    }

    /** Thông tin để client kết nối LiveKit — token TTL ngắn (~120s, research R5). */
    public record JoinInfo(
            CallResponse call,
            String livekitUrl,
            String livekitToken
    ) {}

    /**
     * Tham chiếu cuộc gọi gắn vào tin nhắn `content_type=call` (field `call`
     * trong MessagePayload — tiền lệ `poll`). Client render bubble lịch sử
     * cuộc gọi theo outcome (FR-007).
     */
    public record CallRef(
            String callId,
            String mediaType,
            String outcome,
            Integer durationSeconds,
            String initiatorId
    ) {}
}
