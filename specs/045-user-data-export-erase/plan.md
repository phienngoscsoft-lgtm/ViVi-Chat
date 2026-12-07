# Implementation Plan: Xuất / xoá dữ liệu người dùng

**Branch**: `045-user-data-export-erase` | **Spec**: [spec.md](spec.md)

Package `userdata/`: `UserDataExportService` (ZipOutputStream ghi theo luồng; lịch sử phân trang con trỏ
`MessageRepository.findConversationPageAfter`; tệp chép từ `StorageClient.open` mới), `UserDataExportLinks` (JWT khoá riêng,
5 phút), `UserDataEraseService` (AvatarService, CoverService, UserProfileService để lan tên, `UserRepository.renameUsername`,
`TwoFactorService.forgetUser`, xoá device token, `MessageRepository.findSentByAfter` + purge), `UserDataController`.
`AuthEnforcementFilter` cho `/api/data-exports/` đi qua. Cấu hình `app.user-data.time-zone`, `export-link-ttl`.
Frontend: `user_data_repository.dart`, hai thao tác ở màn quản trị (tải qua `downloadFile` sẵn có).
Test: `UserDataIT` (xuất ZIP qua asyncDispatch, 403, link giả, xoá giữ/xoá tin, tài khoản chưa khoá).
