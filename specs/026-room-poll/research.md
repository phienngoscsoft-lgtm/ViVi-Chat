# Research: Màn chi tiết bình chọn

**Feature**: 026-room-poll | **Ngày**: 2026-07-29 | **Spec**: [spec.md](spec.md)

Khảo sát code hiện có để trả lời: cái gì tái dùng được, cái gì phải sửa, và chỗ nào có bẫy.

---

## R1 — Thứ tự người bỏ phiếu không được đảm bảo (BẮT BUỘC SỬA)

**Quyết định**: Đổi `PollVoteRepository.findByPollId` thành `findByPollIdOrderByCreatedAtAscUserIdAsc`, dùng trong `PollQueryService.buildRef`.

**Lý do**: FR-007a và SC-005 yêu cầu thứ tự ổn định. Hiện `findByPollId` không có `ORDER BY` — Postgres tự do trả bất kỳ thứ tự nào, và thực tế thứ tự **đổi sau mỗi lần UPDATE** hàng liên quan. Không sửa thì màn chi tiết sẽ nhảy thứ tự người một cách ngẫu nhiên giữa hai lần mở, vi phạm SC-005.

Sắp phụ theo `userId` vì hai phiếu có thể trùng `created_at` tới mili giây (một người chọn nhiều phương án trong cùng một request ghi cùng lúc) — thiếu khoá phụ thì vẫn còn nhiễu.

**Đây là thay đổi backend duy nhất của feature.** Không migration, không cột mới, không endpoint mới.

**Phương án loại bỏ**:
- *Sắp ở frontend*: không làm được — client chỉ nhận `voterIds`, không có thời điểm bỏ phiếu.
- *Thêm `votedAt` vào payload*: phình hợp đồng API để phục vụ một phép sắp xếp mà server làm được rẻ hơn.

---

## R2 — Không cần endpoint mới: dữ liệu đã nằm sẵn trong payload

**Quyết định**: Màn chi tiết đọc thẳng từ đối tượng `Poll` đang có trên tin nhắn. Không gọi API khi mở.

**Lý do**: `PollDtos.PollRef` đã trả `voterIds` đầy đủ cho từng phương án (không cắt bớt), và payload này đi kèm cả message payload lẫn sự kiện realtime `poll.updated`. Mở màn chi tiết là thao tác thuần dựng UI từ dữ liệu có sẵn trong bộ nhớ → SC-002 (hiện nội dung < 1s) đạt được một cách hiển nhiên, không phụ thuộc mạng.

**Hệ quả**: FR-009 (cập nhật realtime) cũng miễn phí — chỉ cần màn chi tiết đọc cùng nguồn với bubble (xem R4).

---

## R3 — Danh tính người bỏ phiếu: tái dùng nguyên pattern của reactions

**Quyết định**: Dựng view-model `PollVoter` (userId · displayName · avatar · isMe · hasLeft) trong `chat_screen`, bằng đúng cách `_reactionUsersOf` đang làm — tra `_roomMembers` cho nhóm, dùng `_displayName` / `_peerAvatar` cho DM.

**Lý do**: Đây là chốt chặn cho FR-014 và cho lo ngại đã được ghi thẳng trong code hiện tại:

> `/// Hàng avatar mini (màu suy từ userId)... Không phân giải profile để tránh N+1`
> — [message_bubble_poll.dart:218](../../chat_frontend/lib/features/chat/widgets/message_bubble_poll.dart#L218)

Lo ngại đó **đúng ở thời điểm viết** nhưng nay đã lỗi thời: từ feature 014, `chat_screen` giữ sẵn `Map<String, RoomMember> _roomMembers` (có `displayName` + `avatar`) được nạp một lần khi mở nhóm. Tra tên/ảnh là một phép tra map trong bộ nhớ — **không có truy vấn nào phát sinh**, N+1 không tồn tại.

`_reactionUsersOf` ([chat_screen.dart:995](../../chat_frontend/lib/features/chat/chat_screen.dart#L995)) đã giải đúng bài toán này cho reactions, kể cả nhánh DM và nhánh người đã rời nhóm. Feature này đi theo cùng khuôn.

**Điểm khác biệt duy nhất so với `ReactionUser`**: cần thêm cờ `hasLeft` để phục vụ FR-015 (nhãn "Người dùng đã rời nhóm"). `ReactionUser` hiện fallback thẳng về `userId` — hiển thị id thô cho người dùng cuối, không đạt yêu cầu của màn này.

**Phương án loại bỏ**:
- *Server trả kèm tên/ảnh trong `voterIds`*: đổi hợp đồng API đang chạy, làm payload realtime phình lên với dữ liệu client đã có.
- *Gọi API profile khi mở màn chi tiết*: chính là N+1 mà comment cũ lo ngại.

---

## R4 — Realtime cho lớp phủ đang mở

**Quyết định**: `chat_screen` giữ một `ValueNotifier<Poll>` cho bình chọn đang mở chi tiết. `_applyPollUpdate` cập nhật notifier khi id trùng; lớp phủ dựng bằng `ValueListenableBuilder`.

**Lý do**: `_applyPollUpdate` hiện thay `_messages[i]` → chỉ rebuild cây widget của danh sách tin. Lớp phủ nằm trên `Navigator` riêng, **không** nằm trong cây đó, nên không tự cập nhật. `ValueNotifier` là cách rẻ nhất nối hai cây, không kéo thêm state management và xoá đi được trong một lần sửa.

**Phương án loại bỏ**:
- *Provider Riverpod mới cho poll đang mở*: thừa cho một giá trị sống đúng bằng vòng đời một lớp phủ (Nguyên tắc IV).
- *Đóng rồi mở lại lớp phủ khi có cập nhật*: mất vị trí cuộn, nhấp nháy — hỏng trải nghiệm ngay ở kịch bản chính (nhiều người vote cùng lúc).

---

## R5 — Nhóm "Chưa bình chọn" tính ở client

**Quyết định**: `chưaBìnhChọn = thành viên hiện tại − người đã bỏ phiếu`, tính trong `chat_screen` từ `_roomMembers`. DM: tập thành viên là {mình, peer}.

**Lý do**: Không cần dữ liệu mới — cả hai vế đều đã nằm trong bộ nhớ. Cách tính này còn thoả FR-015b **miễn phí**: người đã rời nhóm không còn trong `_roomMembers` nên không thể lọt vào nhóm "Chưa bình chọn", trong khi vẫn hiện ở nhóm phương án của họ (vì phiếu vẫn còn trong `voterIds`).

**Bẫy đã lường**: `_roomMembers` được nạp khi mở nhóm và làm mới qua sự kiện quản lý nhóm. Nếu nhóm chưa nạp xong thành viên, nhóm "Chưa bình chọn" sẽ thiếu người — chấp nhận được vì đây là thông tin phụ trợ, và bảng thành viên nạp xong trước khi người dùng kịp mở màn chi tiết trong thực tế.

---

## R6 — Sắp xếp nhóm phương án: `List.sort` của Dart KHÔNG ổn định

**Quyết định**: So sánh theo `(-voteCount, position)` — nghĩa là đưa thứ tự gốc vào **trong** hàm so sánh, không dựa vào tính ổn định của thuật toán sắp xếp.

**Lý do**: `List.sort` trong Dart dùng introsort, **không đảm bảo ổn định**. Viết `sort((a, b) => b.voteCount - a.voteCount)` rồi kỳ vọng phần tử bằng phiếu giữ nguyên thứ tự là sai — đây đúng là kiểu lỗi mà FR-003 và SC-005 cấm. `Poll.options` đã về theo `position` tăng dần (`findByPollIdOrderByPositionAsc`), nên chỉ cần dùng chỉ số trong danh sách làm khoá phụ.

---

## R7 — Cuộn tới nhóm phương án vừa chạm (FR-001a)

**Quyết định**: Gắn `GlobalKey` cho từng tiêu đề nhóm, gọi `Scrollable.ensureVisible` trong `WidgetsBinding.instance.addPostFrameCallback` của khung hình đầu tiên.

**Lý do**: Đủ dùng cho danh sách vài trăm dòng và không kéo thêm phụ thuộc. Package `scrollable_positioned_list` chính xác hơn nhưng thêm một dependency cho một lần cuộn duy nhất — không tương xứng (Nguyên tắc IV).

**Ràng buộc kéo theo**: `ensureVisible` chỉ tìm được widget **đã dựng**, nên danh sách không được lười hoá phần trên vị trí cần cuộn tới. Với trần vài trăm dòng thì dựng thẳng bằng `Column` trong `SingleChildScrollView` là chấp nhận được và đơn giản hơn hẳn — xem R8.

---

## R8 — Hiệu năng cuộn với 200 người (SC-006)

**Quyết định**: `SingleChildScrollView` + `Column` các nhóm, mỗi nhóm là `Wrap`/`GridView` non-scrollable 2 cột. Không lười hoá.

**Lý do**: 200 người ≈ 100 dòng lưới + vài tiêu đề — dựng thẳng vẫn nằm trong ngân sách một khung hình trên máy tầm trung, và mỗi ô chỉ có một ảnh tròn + một dòng chữ. Đổi lại, `Scrollable.ensureVisible` (R7) hoạt động chắc chắn và code đọc thẳng từ trên xuống.

**Ngưỡng cần xem lại**: nếu về sau nhóm vượt ~500 người, phải chuyển sang `CustomScrollView` + slivers và đổi cách cuộn tới nhóm. Ghi lại đây để lần sau không phải đo lại.

**Phương án loại bỏ**: *Làm phẳng thành `ListView.builder` ngay từ đầu* — lười hoá đúng nhưng làm hỏng R7 và phức tạp hoá việc dựng lưới 2 cột trong nhóm, đổi lấy hiệu năng mà quy mô hiện tại không cần.

---

## R9 — Vùng chạm mở chi tiết phải tách khỏi vùng bỏ phiếu (FR-001b)

**Quyết định**: `_VoterAvatars` được bọc trong `GestureDetector` riêng, đặt **ngoài** `InkWell` bỏ phiếu của phương án.

**Lý do**: Hiện cả thẻ phương án nằm trong một `InkWell` với `onTap: _onTapOption` ([message_bubble_poll.dart:151](../../chat_frontend/lib/features/chat/widgets/message_bubble_poll.dart#L151)) — hàng avatar nằm *bên trong* nó. Nếu chỉ thêm `onTap` cho hàng avatar mà không tách, người dùng chạm để xem chi tiết sẽ **vô tình đổi phiếu của mình** — hỏng dữ liệu thật, không chỉ hỏng UI. Đây là rủi ro cao nhất của toàn feature và phải có test riêng.

---

## R10 — Biểu tượng cảm xúc trong nội dung phương án (FR-016): GIỚI HẠN, không xử lý trong feature này

**Quyết định**: Dùng đúng cơ chế render chữ của ứng dụng (theme + `fontFamilyFallback`), không thêm gì riêng cho màn này. Ghi nhận giới hạn: **cờ vùng lãnh thổ (🏴 England/Scotland/Wales) không hiển thị đúng trên Windows và một số bản Android** — đúng như lỗi thấy trong ảnh tham chiếu Zalo.

**Lý do**: Ứng dụng render emoji bằng font emoji của hệ điều hành (Inter đã bị gỡ cmap emoji qua `tool/strip_emoji_cmap.py` để nhường fallback). Cờ vùng lãnh thổ dùng chuỗi tag-sequence mà Segoe UI Emoji không hỗ trợ — không có cách sửa nào nằm trong tầm feature này:

- `EmojiImage` hiện chỉ map cứng **6 emoji** của bộ reaction và phụ thuộc CDN → không dùng lại cho chữ tự do được.
- Nhúng font emoji màu đầy đủ (Noto Color Emoji ~10 MB) là quyết định ảnh hưởng toàn ứng dụng, phải cân nhắc riêng.

**Đề xuất**: hạ FR-016 xuống "hiển thị nhất quán với phần còn lại của ứng dụng" và đưa việc xử lý emoji toàn cục thành đề mục riêng. **Cần người dùng xác nhận ở review gate.**

---

## R11 — Kiểm thử

**Quyết định**:
- Backend: bổ sung test thứ tự `voterIds` vào `PollControllerIT` (`@Nested` mới), trace `// FR-007a`.
- Frontend: `test/features/chat/widgets/poll_detail_sheet_test.dart` (nhóm/sắp xếp/nhóm chưa bình chọn/trạng thái rỗng) + bổ sung `message_bubble_poll` test cho R9 (chạm avatar không đổi phiếu).

**Lý do**: Nguyên tắc VI. Thay đổi backend tuy nhỏ nhưng đổi hành vi quan sát được qua HTTP → phải có test ở biên. Phần lớn rủi ro nằm ở frontend nên trọng tâm test đặt ở đó, đặc biệt R9 (rủi ro làm sai dữ liệu) và R6 (sắp xếp không ổn định).
