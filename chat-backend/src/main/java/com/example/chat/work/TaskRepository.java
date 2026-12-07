package com.example.chat.work;

import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Optional;

@Repository
public class TaskRepository {

    private final TaskJpaRepository jpa;

    public TaskRepository(TaskJpaRepository jpa) {
        this.jpa = jpa;
    }

    @Transactional
    public Task save(TaskEntity entity) {
        return jpa.save(entity).toDomain();
    }

    public Optional<Task> findById(String id) {
        return jpa.findById(id).map(TaskEntity::toDomain);
    }

    public Optional<TaskEntity> findEntityById(String id) {
        return jpa.findById(id);
    }

    public List<Task> findByAssigneeId(String userId) {
        return jpa.findByAssigneeId(userId).stream().map(TaskEntity::toDomain).toList();
    }

    public List<Task> findByAssigneeIdAndStatus(String userId, String status) {
        return jpa.findByAssigneeIdAndStatus(userId, status).stream()
                .map(TaskEntity::toDomain)
                .toList();
    }
}
