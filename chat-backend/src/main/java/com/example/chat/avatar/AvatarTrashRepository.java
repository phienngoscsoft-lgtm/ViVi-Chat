package com.example.chat.avatar;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface AvatarTrashRepository extends JpaRepository<AvatarTrashEntity, String> {

    /** Tìm các version đã trash đủ lâu, sẵn sàng cho GC. */
    @Query("SELECT t FROM AvatarTrashEntity t WHERE t.trashedAt < :before ORDER BY t.trashedAt ASC")
    List<AvatarTrashEntity> findOlderThan(@Param("before") Instant before);
}
