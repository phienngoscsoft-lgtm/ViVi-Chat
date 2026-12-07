# Kịch bản smoke test — Nâng cấp tính năng Call (GĐ0–GĐ4)

Bộ kịch bản kiểm thử tay hợp nhất cho các feature đã merge main: **021** (data channel,
reactions, giơ tay, gallery động + active speaker), **022** (Polls/Q&A), **023** (chia sẻ
màn hình), và **hồi quy các fix hậu-merge** (switch `ChatEvent`, log outbox).

Mã kịch bản giữ nguyên tham chiếu gốc để đóng các task còn treo trong spec:
- `US1–US3` → [specs/021-.../quickstart.md](../specs/021-call-in-call-interactions/quickstart.md) (T029)
- `P1–P7`, `Q1–Q4`, `PQ-perm` → [specs/022-.../quickstart.md](../specs/022-call-polls-qa/quickstart.md) (T040)
- `KB1–KB6` → [specs/023-.../quickstart.md](../specs/023-call-screen-share/quickstart.md) (T031)
- `RG1–RG4` → hồi quy fix `fix/call-postmerge-cleanup` (merge `e49a7f2`)

> Nguyên tắc: mỗi phiên là **một cuộc gọi**, kiểm nhiều hạng mục trong cùng cuộc gọi để
> giảm số lần thiết lập. Tổng thời lượng dự kiến: **~60–90 phút** cho cả 4 phiên.

---

## 0. Chuẩn bị

### Môi trường

```bash
make up              # centrifugo + redis + postgres
make backend         # :8080 — Flyway tự áp V44 (poll/qa)
cd chat_frontend && flutter pub get
```

Kiểm nhanh trước khi test:

```bash
# V44 đã áp (bảng poll tồn tại)
docker compose -f docker-compose.dev.yml exec postgres \
  psql -U app -d appchat -c "\dt call_poll*"

# Test tự động xanh (điều kiện vào cửa)
cd chat-backend && ./mvnw test -Dtest='CallPollControllerIT,CallQuestionControllerIT,CallPushHandlerTest'
cd chat_frontend && flutter test test/features/call test/services/call_data_channel_test.dart
```

### Thiết bị & tài khoản

| Vai | Thiết bị | Ghi chú |
|---|---|---|
| **A** — host | Chrome (web) | Người khởi tạo cuộc gọi → là host của poll/Q&A |
| **B** — thành viên | Android/iOS thật | Kiểm mobile chỉ-xem, đổ chuông nền, badge |
| **C** — khách mời / desktop | macOS app (`flutter run -d macos`) hoặc tab Chrome thứ 2 | Kiểm khách mời nhận poll qua `system:{userId}` + share desktop native |

- 3 tài khoản riêng (A, B, C). C nên là **khách được mời vào call** (không thuộc hội thoại)
  ở Phiên 2 để kiểm SC-004 của 022.
- Nếu không có máy macOS/Windows: thay C bằng tab Chrome — bỏ KB2, ghi chú lại.

---

## Phiên 1 — Tương tác trong cuộc gọi (021: US1–US3) · ~20 phút

Cuộc gọi nhóm A + B + C (video). Giữ nguyên cuộc gọi suốt phiên.

### US1 — Reactions & giơ tay

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| 1.1 | A bấm **Reaction** → chọn 👍 | Emoji bay trên **ô của A** ở cả 3 máy ≤1s, tự tắt sau ~2s | ☐ |
| 1.2 | A nhìn máy mình ngay khi bấm | A thấy emoji của chính mình tức thì (không đợi round-trip) | ☐ |
| 1.3 | A spam 👍 ~10 lần nhanh | Không tồn đọng (≤ ~5 emoji đồng thời/ô), UI không giật | ☐ |
| 1.4 | A bấm **Giơ tay** | Badge ✋ trên ô A ở cả 3 máy ≤1s; nút A đổi trạng thái | ☐ |
| 1.5 | B giơ tay sau A → mở panel giơ tay | Danh sách theo thứ tự thời gian: A trước, B sau | ☐ |
| 1.6 | A hạ tay; B rời cuộc gọi khi đang giơ tay | Badge A biến mất mọi máy; B biến mất khỏi panel | ☐ |

### US2 — Active speaker & chế độ xem

(B vào lại cuộc gọi trước khi tiếp tục.)

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| 2.1 | Vừa vào cuộc gọi | Mặc định **chế độ lưới** | ☐ |
| 2.2 | A nói; rồi A + B cùng nói; rồi im lặng | Ô A viền sáng ≤1s → **cả hai** ô sáng → tắt viền | ☐ |
| 2.3 | Chuyển sang chế độ **người nói** | Người đang nói chiếm ô lớn, còn lại thumbnail; đổi người nói → ô lớn đổi; về **lưới** → bố cục cũ, không màn hình trống | ☐ |
| 2.4 | Kiểm lại bố cục với 1-1 và nhóm 3 | Lưới đúng, không mất ô, không vỡ layout | ☐ |

### Kiểm "không chạm backend" (SC-006 của 021)

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| 3.1 | Mở DevTools Network (tab A) trong lúc thả reaction/giơ tay | **Không** có request REST mới tới `:8080` cho các thao tác này (đi qua LiveKit data channel) | ☐ |

---

## Phiên 2 — Polls & Q&A (022) · ~20 phút

Cuộc gọi mới: **A khởi tạo** (A = host), B tham gia, **C là khách được A mời vào call**
(dùng nút mời — C không thuộc hội thoại).

### Poll

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| P1 | A: menu "…" → Tạo bình chọn (câu hỏi + 3 phương án, single) → gửi | B **và C (khách)** thấy poll ≤2s | ☐ |
| P2 | B bỏ phiếu | A và C thấy số phiếu cập nhật ≤2s | ☐ |
| P3 | B bấm vote lại | Bị chặn (khoá phiếu sau submit) | ☐ |
| P4 | A tạo poll thứ 2 khi poll 1 còn mở | Bị chặn (tối đa 1 poll mở/lúc) | ☐ |
| P5 | A đóng poll | Mọi người thấy kết quả cuối, không vote thêm được | ☐ |
| P6 | B rời rồi vào lại cuộc gọi | B thấy đúng trạng thái poll/kết quả hiện tại | ☐ |
| P7 | A tạo poll mới rồi **cúp máy kết thúc call** | Poll tự đóng (auto-close khi call ended) | ☐ |

### Q&A

(Gọi lại nếu đã kết thúc ở P7.)

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| Q1 | B gửi câu hỏi text | A và C thấy trong danh sách ≤2s | ☐ |
| Q2 | C upvote câu hỏi của B; rồi C upvote lại | Upvote tăng ở mọi máy; lần 2 **không** tăng thêm (idempotent) | ☐ |
| Q3 | A đánh dấu "đã trả lời" | Trạng thái đổi ở mọi máy | ☐ |
| Q4 | B gửi câu hỏi rỗng | Bị từ chối, có thông báo | ☐ |

### Phân quyền

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| PQ-perm | B (không phải host) gọi API tạo/đóng poll hoặc answer (curl với token B) | 403 | ☐ |

---

## Phiên 3 — Chia sẻ màn hình (023: KB1–KB6) · ~20 phút

Cuộc gọi A (Chrome) + B (điện thoại) + C (macOS app nếu có).

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| KB1a | A (web) bấm **Chia sẻ màn hình** → chọn cửa sổ trong hộp thoại trình duyệt | B thấy nội dung ở **ô lớn ≤3s**, camera mọi người xuống thumbnail | ☐ |
| KB1b | A bấm **Dừng chia sẻ** trong app | Mọi máy về bố cục thường ≤3s, không tàn dư | ☐ |
| KB1c | A share lại rồi dừng bằng **thanh điều khiển của trình duyệt** | App A vẫn reset đúng trạng thái nút/bố cục | ☐ |
| KB2a | C (macOS) bấm chia sẻ | **UI chọn nguồn của app** hiện màn hình/cửa sổ kèm thumbnail; chọn → các máy thấy ô lớn | ☐ |
| KB2b | macOS lần đầu chưa cấp quyền Screen Recording | App hướng dẫn mở System Settings, không đứng im | ☐ |
| KB3 | A đang share, C bấm share | C thấy cảnh báo "thay thế?"; đồng ý → share của A **tự dừng**, chỉ 1 luồng hiển thị | ☐ |
| KB4 | Đang presentation, B chuyển sang **lưới** | Chỉ máy B đổi (override cục bộ), máy khác giữ nguyên | ☐ |
| KB5 | Người đang share **cúp đột ngột / tắt app** | Track share biến mất, mọi người tự rời presentation, không ai kẹt | ☐ |
| KB6 | Nhìn thanh điều khiển trên từng nền tảng | Android/iOS: **không** có nút share nhưng xem được; Web/desktop: **có** nút | ☐ |

---

## Phiên 4 — Hồi quy fix hậu-merge (RG) · ~10 phút

Kiểm các fix trong merge `e49a7f2` không gây tác dụng phụ.

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| RG1 | B **đang mở màn chat** (không ở màn call) trong khi A tạo poll ở cuộc gọi mà B là participant | Màn chat của B **không crash / không hiện gì lạ**; mở màn call → poll hiển thị đúng (case `CallPollEvent` no-op trong chat_screen) | ☐ |
| RG2 | Tương tự RG1 với sự kiện Q&A (A đánh dấu answered khi B đang ở màn chat) | Như trên | ☐ |
| RG3 | Nhìn log backend trong lúc test (mức INFO mặc định) | **Không** còn dòng `[DIAG] Outbox publishing` mỗi event; realtime vẫn hoạt động bình thường | ☐ |
| RG4 | `cd chat-backend && ./mvnw -v` | Maven wrapper chạy được (3.9.x) | ☐ |

### Đổ chuông nền (nợ cũ 018 — kiểm kèm nếu có máy Android thật)

| # | Bước | Kỳ vọng | Đạt |
|---|---|---|---|
| BG1 | A gọi B, kết thúc; app B đưa xuống **nền**; A gọi B lần 2 | B đổ chuông bình thường (không im lặng) | ☐ |
| BG2 | Khoá màn hình B rồi gọi | B đổ chuông; nhận cuộc gọi → âm thanh giữ được khi màn khoá | ☐ |

---

## Ghi kết quả

- Đánh dấu ☑ trực tiếp vào file này (hoặc copy bảng vào issue).
- Mỗi mục **fail**: ghi lại thiết bị, bước, ảnh/video ngắn, log console — tạo mục trong
  phần "Lỗi phát hiện" bên dưới.
- Khi cả 4 phiên đạt: cập nhật `docs-app-chat/roadmap.md` + memory trạng thái, và có thể
  đóng T029 (021), T040 (022), T031 (023).

### Lỗi phát hiện

| Ngày | Kịch bản | Thiết bị | Mô tả | Trạng thái |
|---|---|---|---|---|
| | | | | |

### Ngoài phạm vi bộ smoke này

- Build/đóng gói/ký app desktop để phân phối (T002 của 023 — việc vận hành riêng).
- GĐ5 blur nền Web (feature 024 — chưa implement, sẽ có quickstart riêng sau spike).
- Tải nặng/đo băng thông khi share màn hình (chấp nhận ~1 Mbps/luồng ở quy mô ≤8).
