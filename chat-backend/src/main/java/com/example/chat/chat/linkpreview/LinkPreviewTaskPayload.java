package com.example.chat.chat.linkpreview;

public record LinkPreviewTaskPayload(
        String messageId,
        String firstUrl,
        String channel
) {
}
