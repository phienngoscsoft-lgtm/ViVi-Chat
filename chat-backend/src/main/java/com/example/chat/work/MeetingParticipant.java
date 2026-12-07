package com.example.chat.work;

public record MeetingParticipant(
        String meetingId,
        String userId,
        String status
) {}
