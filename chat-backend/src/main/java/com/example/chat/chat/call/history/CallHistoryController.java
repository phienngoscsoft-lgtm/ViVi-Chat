package com.example.chat.chat.call.history;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Feature 046 — lịch sử cuộc gọi của người đang đăng nhập, mới nhất lên đầu. */
@RestController
public class CallHistoryController {

    private final CallHistoryService historyService;

    public CallHistoryController(CallHistoryService historyService) {
        this.historyService = historyService;
    }

    @GetMapping("/api/calls/history")
    public CallHistoryService.CallHistoryPage history(
            @RequestParam(required = false) Integer limit,
            @RequestParam(required = false) String cursor,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return historyService.listForUser(userId, limit, cursor);
    }
}
