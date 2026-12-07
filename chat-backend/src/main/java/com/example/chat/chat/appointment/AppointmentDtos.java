package com.example.chat.chat.appointment;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;

public final class AppointmentDtos {
    private AppointmentDtos() {}

    public record CreateAppointmentRequest(
            String conversationId,
            String peerId,

            @NotBlank
            @Size(max = 255)
            String title,

            @NotNull
            Long appointmentTime,

            String repeatType,
            Boolean remindAll,
            List<String> assigneeIds
    ) {}

    public record UpdateAppointmentRequest(
            @NotBlank
            @Size(max = 255)
            String title,

            @NotNull
            Long appointmentTime,

            String repeatType,
            Boolean remindAll,
            List<String> assigneeIds
    ) {}

    public record AppointmentRef(
            String id,
            String conversationId,
            String creatorId,
            String title,
            long appointmentTime,
            String repeatType,
            String status,
            boolean remindAll,
            List<String> assigneeIds
    ) {}
}
