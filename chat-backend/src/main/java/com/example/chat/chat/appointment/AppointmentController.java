package com.example.chat.chat.appointment;

import com.example.chat.auth.AuthFilter;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;
import reactor.core.publisher.Mono;

import java.util.List;

@RestController
@RequestMapping("/api/appointments")
public class AppointmentController {

    private final AppointmentService appointmentService;

    public AppointmentController(AppointmentService appointmentService) {
        this.appointmentService = appointmentService;
    }

    /** Danh sách nhắc hẹn của 1 hội thoại (màn "Nhắc hẹn"). */
    @GetMapping
    public List<AppointmentDtos.AppointmentRef> list(
            @RequestParam(required = false) String conversationId,
            @RequestParam(required = false) String peerId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return appointmentService.listAppointments(userId, conversationId, peerId);
    }

    @PostMapping
    public Mono<DmDtos.MessagePayload> create(
            @Valid @RequestBody AppointmentDtos.CreateAppointmentRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return appointmentService.createAppointment(userId, body);
    }

    @PutMapping("/{id}")
    public Mono<Void> update(
            @PathVariable String id,
            @Valid @RequestBody AppointmentDtos.UpdateAppointmentRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return appointmentService.updateAppointment(userId, id, body);
    }

    @DeleteMapping("/{id}")
    public Mono<Void> cancel(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return appointmentService.cancelAppointment(userId, id);
    }
}
