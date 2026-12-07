package com.example.chat.work;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface TaskJpaRepository extends JpaRepository<TaskEntity, String> {

    @Query("select t from TaskEntity t where t.assigneeId = :userId order by t.createdAt desc")
    List<TaskEntity> findByAssigneeId(@Param("userId") String userId);

    @Query("select t from TaskEntity t where t.assigneeId = :userId and t.status = :status order by t.createdAt desc")
    List<TaskEntity> findByAssigneeIdAndStatus(@Param("userId") String userId, @Param("status") String status);
}
