package com.example.chat.license;

/** Trạng thái bản quyền của máy chủ tại một thời điểm. */
public enum LicenseStatus {

    /** Không thực thi bản quyền — đang chạy từ mã nguồn (dev/test), không phải bản đóng gói. */
    NOT_ENFORCED,

    /** License còn hạn và chưa tới ngưỡng cảnh báo. */
    ACTIVE,

    /** Còn hạn nhưng sắp hết — cần nhắc khách hàng gia hạn. */
    EXPIRING_SOON,

    /** Đã quá hạn nhưng còn trong thời gian ân hạn: hệ thống vẫn chạy bình thường. */
    GRACE,

    /** Không dùng được: sai chữ ký, sai máy chủ, lùi giờ, hoặc hết cả ân hạn. */
    REJECTED
}
