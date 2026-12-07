package com.example.chat.chat.userstate;

import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;

import java.util.List;

public final class HiddenDtos {
    private HiddenDtos() {}

    /**
     * Body cho POST batch hide. `messageIds` 1..max (service tự throw
     * BATCH_TOO_LARGE để giữ error code thống nhất, không dùng @Size cứng vì
     * giới hạn có thể đổi qua config).
     */
    public record HideBatchRequest(
            @NotEmpty
            List<@Size(max = 40) String> messageIds
    ) {}

    public record HideBatchResponse(int hiddenCount) {}

    /**
     * Body cho POST batch unhide (hoàn tác). Cùng ràng buộc với
     * {@link HideBatchRequest}.
     */
    public record UnhideBatchRequest(
            @NotEmpty
            List<@Size(max = 40) String> messageIds
    ) {}

    public record UnhideBatchResponse(int restoredCount) {}
}
