package com.example.chat.chat.forward;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ForwardController {

    private final ForwardService forwardService;

    public ForwardController(ForwardService forwardService) {
        this.forwardService = forwardService;
    }

    @PostMapping("/api/chat/messages/forward")
    public ForwardDtos.ForwardResponse forward(
            @Valid @RequestBody ForwardDtos.ForwardRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return forwardService.forward(userId, body);
    }
}
