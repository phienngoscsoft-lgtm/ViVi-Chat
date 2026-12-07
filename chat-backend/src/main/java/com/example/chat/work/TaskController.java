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
@RequestMapping("/api/tasks")
public class TaskController {

    private final TaskService taskService;

    public TaskController(TaskService taskService) {
        this.taskService = taskService;
    }

    @PostMapping
    public WorkDtos.TaskResponse createTask(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody WorkDtos.CreateTaskRequest req) {
        if (userId == null) {
            throw ApiException.unauthorized("Chưa đăng nhập");
        }
        return taskService.createTask(userId, req);
    }

    @GetMapping("/my")
    public List<WorkDtos.TaskResponse> getMyTasks(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @RequestParam(name = "status", required = false) String status) {
        if (userId == null) {
            throw ApiException.unauthorized("Chưa đăng nhập");
        }
        return taskService.findMyTasks(userId, status);
    }

    @PutMapping("/{id}/status")
    public WorkDtos.TaskResponse updateTaskStatus(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @PathVariable("id") String taskId,
            @Valid @RequestBody WorkDtos.UpdateTaskStatusRequest req) {
        if (userId == null) {
            throw ApiException.unauthorized("Chưa đăng nhập");
        }
        return taskService.updateTaskStatus(userId, taskId, req.status());
    }
}
