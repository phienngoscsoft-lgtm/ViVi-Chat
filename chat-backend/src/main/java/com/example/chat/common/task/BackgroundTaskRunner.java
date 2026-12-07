package com.example.chat.common.task;

public interface BackgroundTaskRunner {

    /**
     * Tên loại tác vụ mà runner này xử lý. Ví dụ: "LINK_PREVIEW".
     */
    String getTaskType();

    /**
     * Thực thi tác vụ. Ném ngoại lệ nếu xử lý thất bại để hệ thống ghi nhận lỗi và retry.
     */
    void run(String payloadJson) throws Exception;
}
