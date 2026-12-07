package com.example.chat.chat.tag;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface UserTagRepository extends JpaRepository<UserTagEntity, String> {

    List<UserTagEntity> findByUserIdOrderByOrderIndexAsc(String userId);

    Optional<UserTagEntity> findByIdAndUserId(String id, String userId);

    long countByUserId(String userId);

    /** Kiểm tra trùng tên trong cùng user, không phân biệt hoa thường (khớp unique index của V47). */
    boolean existsByUserIdAndNameIgnoreCase(String userId, String name);
}
