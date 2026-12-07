package com.example.chat.chat.call.interaction;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

/**
 * Feature 022 — REST Hỏi–Đáp trong cuộc gọi. Chỉ nhận HTTP + uỷ cho service.
 */
@RestController
@RequestMapping("/api/calls/{callId}/questions")
public class CallQuestionController {

    private final CallQuestionService questionService;

    public CallQuestionController(CallQuestionService questionService) {
        this.questionService = questionService;
    }

    /** Participant đặt câu hỏi. */
    @PostMapping
    public CallInteractionDtos.QuestionView ask(
            @PathVariable String callId,
            @Valid @RequestBody CallInteractionDtos.AskQuestionRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return questionService.ask(requireUser(userId), callId, body.text());
    }

    /** Participant upvote / rút lại. */
    @PostMapping("/{questionId}/upvote")
    public CallInteractionDtos.QuestionView upvote(
            @PathVariable String callId,
            @PathVariable String questionId,
            @Valid @RequestBody CallInteractionDtos.UpvoteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return questionService.upvote(requireUser(userId), callId, questionId, body.up());
    }

    /** Host đánh dấu đã trả lời. */
    @PostMapping("/{questionId}/answer")
    public CallInteractionDtos.QuestionView answer(
            @PathVariable String callId,
            @PathVariable String questionId,
            @Valid @RequestBody CallInteractionDtos.AnswerRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return questionService.answer(requireUser(userId), callId, questionId, body.answered());
    }

    /** Danh sách câu hỏi (ưu tiên theo upvote). */
    @GetMapping
    public CallInteractionDtos.QuestionsSnapshot list(
            @PathVariable String callId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return questionService.getQuestions(requireUser(userId), callId);
    }

    private String requireUser(String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return userId;
    }
}
