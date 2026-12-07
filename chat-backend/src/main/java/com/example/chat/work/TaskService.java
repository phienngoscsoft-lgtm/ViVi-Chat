package com.example.chat.work;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;

@Service
public class TaskService {

    private final TaskRepository taskRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;

    public TaskService(TaskRepository taskRepo,
                       ConversationMemberRepository memberRepo,
                       UserRepository userRepo) {
        this.taskRepo = taskRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
    }

    @Transactional
    public WorkDtos.TaskResponse createTask(String creatorId, WorkDtos.CreateTaskRequest req) {
        // Cùng lý do với MeetingService.createMeeting (SEC-25).
        verifyMemberIfPresent(creatorId, req.conversationId());
        if (userRepo.findById(req.assigneeId()).isEmpty()) {
            throw ApiException.badRequest("INVALID_ASSIGNEE", "Người thực hiện không tồn tại");
        }
        String taskId = "task_" + UlidCreator.nextUlid();
        var entity = new TaskEntity(
                taskId,
                req.title(),
                req.description(),
                req.dueDate(),
                "todo",
                req.conversationId(),
                req.assigneeId(),
                creatorId,
                Instant.now()
        );

        var savedTask = taskRepo.save(entity);
        return WorkDtos.TaskResponse.from(savedTask);
    }

    public List<WorkDtos.TaskResponse> findMyTasks(String userId, String status) {
        List<Task> tasks;
        if (status != null && !status.isBlank()) {
            tasks = taskRepo.findByAssigneeIdAndStatus(userId, status);
        } else {
            tasks = taskRepo.findByAssigneeId(userId);
        }
        return tasks.stream().map(WorkDtos.TaskResponse::from).toList();
    }

    @Transactional
    public WorkDtos.TaskResponse updateTaskStatus(String userId, String taskId, String status) {
        var entity = taskRepo.findEntityById(taskId)
                .orElseThrow(() -> ApiException.notFound("Nhiệm vụ không tồn tại"));

        // Phân quyền: Chỉ Assignee hoặc Creator được sửa đổi
        if (!entity.getAssigneeId().equals(userId) && !entity.getCreatorId().equals(userId)) {
            throw ApiException.forbidden("FORBIDDEN", "Bạn không có quyền cập nhật nhiệm vụ này");
        }

        if (!"todo".equals(status) && !"in_progress".equals(status) && !"done".equals(status)) {
            throw ApiException.badRequest("INVALID_STATUS", "Trạng thái nhiệm vụ không hợp lệ");
        }

        entity.setStatus(status);
        var savedTask = taskRepo.save(entity);
        return WorkDtos.TaskResponse.from(savedTask);
    }

    /** Gắn vào một hội thoại thì người tạo phải là thành viên của hội thoại đó. */
    private void verifyMemberIfPresent(String userId, String conversationId) {
        if (conversationId == null || conversationId.isBlank()) {
            return;
        }
        if (!memberRepo.existsById(new ConversationMemberEntity.Key(conversationId, userId))) {
            throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không phải thành viên của cuộc trò chuyện này");
        }
    }
}
