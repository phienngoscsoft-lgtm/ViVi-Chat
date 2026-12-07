package com.example.chat.work;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.time.Instant;
import java.util.List;

public final class WorkDtos {

    private WorkDtos() {}

    public record CreateMeetingRequest(
            @NotBlank(message = "Tiêu đề cuộc họp không được để trống")
            @Size(max = 255, message = "Tiêu đề cuộc họp tối đa 255 ký tự")
            String title,

            @Size(max = 2000, message = "Mô tả tối đa 2000 ký tự")
            String description,

            @NotNull(message = "Thời gian bắt đầu không được để trống")
            Instant startTime,

            @NotNull(message = "Thời gian kết thúc không được để trống")
            Instant endTime,

            @Size(max = 255, message = "Địa điểm tối đa 255 ký tự")
            String location,

            @Size(max = 64) String conversationId,

            @Size(max = 100, message = "Mỗi cuộc họp mời tối đa 100 người")
            List<@Size(max = 64) String> participantUserIds
    ) {}

    public record MeetingParticipantResponse(
            String userId,
            String status
    ) {
        public static MeetingParticipantResponse from(MeetingParticipant participant) {
            return new MeetingParticipantResponse(participant.userId(), participant.status());
        }
    }

    public record MeetingResponse(
            String id,
            String title,
            String description,
            Instant startTime,
            Instant endTime,
            String location,
            String conversationId,
            String creatorId,
            Instant createdAt,
            List<MeetingParticipantResponse> participants
    ) {
        public static MeetingResponse from(Meeting meeting, List<MeetingParticipant> participants) {
            var participantResponses = participants.stream()
                    .map(MeetingParticipantResponse::from)
                    .toList();
            return new MeetingResponse(
                    meeting.id(),
                    meeting.title(),
                    meeting.description(),
                    meeting.startTime(),
                    meeting.endTime(),
                    meeting.location(),
                    meeting.conversationId(),
                    meeting.creatorId(),
                    meeting.createdAt(),
                    participantResponses
            );
        }
    }

    public record CreateTaskRequest(
            @NotBlank(message = "Tiêu đề nhiệm vụ không được để trống")
            @Size(max = 255, message = "Tiêu đề nhiệm vụ tối đa 255 ký tự")
            String title,

            @Size(max = 2000, message = "Mô tả tối đa 2000 ký tự")
            String description,

            Instant dueDate,

            @Size(max = 64) String conversationId,

            @NotBlank(message = "Người thực hiện không được để trống")
            @Size(max = 64) String assigneeId
    ) {}

    public record UpdateTaskStatusRequest(
            @NotBlank(message = "Trạng thái nhiệm vụ không được để trống")
            String status
    ) {}

    public record TaskResponse(
            String id,
            String title,
            String description,
            Instant dueDate,
            String status,
            String conversationId,
            String assigneeId,
            String creatorId,
            Instant createdAt,
            Instant completedAt
    ) {
        public static TaskResponse from(Task task) {
            return new TaskResponse(
                    task.id(),
                    task.title(),
                    task.description(),
                    task.dueDate(),
                    task.status(),
                    task.conversationId(),
                    task.assigneeId(),
                    task.creatorId(),
                    task.createdAt(),
                    task.completedAt()
            );
        }
    }
}
