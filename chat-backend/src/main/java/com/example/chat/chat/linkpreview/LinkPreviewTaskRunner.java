package com.example.chat.chat.linkpreview;

import com.example.chat.common.task.BackgroundTaskRunner;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Component;

@Component
public class LinkPreviewTaskRunner implements BackgroundTaskRunner {

    private final LinkPreviewService linkPreviewService;
    private final ObjectMapper objectMapper;

    public LinkPreviewTaskRunner(LinkPreviewService linkPreviewService, ObjectMapper objectMapper) {
        this.linkPreviewService = linkPreviewService;
        this.objectMapper = objectMapper;
    }

    @Override
    public String getTaskType() {
        return "LINK_PREVIEW";
    }

    @Override
    public void run(String payloadJson) throws Exception {
        LinkPreviewTaskPayload payload = objectMapper.readValue(payloadJson, LinkPreviewTaskPayload.class);
        linkPreviewService.fetchAndPersist(payload.messageId(), payload.firstUrl(), payload.channel());
    }
}
