package com.example.chat.work;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
@RequestMapping("/api/meetings")
public class MeetingController {

    private final MeetingService meetingService;

    public MeetingController(MeetingService meetingService) {
        this.meetingService = meetingService;
    }

    @PostMapping
    public WorkDtos.MeetingResponse createMeeting(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody WorkDtos.CreateMeetingRequest req) {
        if (userId == null) {
            throw ApiException.unauthorized("Chưa đăng nhập");
        }
        return meetingService.createMeeting(userId, req);
    }

    @GetMapping("/my")
    public List<WorkDtos.MeetingResponse> getMyMeetings(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Chưa đăng nhập");
        }
        return meetingService.findMyMeetings(userId);
    }

    @PutMapping("/{id}/status")
    public WorkDtos.MeetingResponse respondMeeting(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @PathVariable("id") String meetingId,
            @RequestParam("status") String status) {
        if (userId == null) {
            throw ApiException.unauthorized("Chưa đăng nhập");
        }
        return meetingService.respondMeeting(userId, meetingId, status);
    }
}
