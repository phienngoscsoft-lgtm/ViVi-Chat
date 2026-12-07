# Feature Specification: Làm mờ nền trong cuộc gọi (chỉ Web)

**Feature Branch**: `024-call-web-background-blur`

**Created**: 2026-07-21

**Status**: Draft

**Input**: Giai đoạn 5 của [docs-app-chat/call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md): người dùng trên **Web** bật/tắt **làm mờ nền (background blur)** cho luồng camera của chính mình để che khung cảnh phía sau — **làm mờ**, KHÔNG thay nền bằng ảnh ảo (virtual background). Nút "Làm mờ nền" **chỉ hiển thị trên Web**, ẩn trên mobile và desktop. Vì phụ thuộc hiệu năng và cầu nối JS↔Flutter web nên **bắt buộc có một spike kỹ thuật kiểm chứng trước** (đo FPS/CPU thực tế) để quyết định **đi tiếp hay dừng** trước khi cam kết đầy đủ. Chỉ frontend, tái dùng hạ tầng call hiện có.

## Clarifications

### Session 2026-07-21

- Q: Khi bật làm mờ khiến máy quá tải lúc đang gọi (FPS tụt sâu / CPU cao) thì xử lý thế nào? → A: **Giữ nguyên, người dùng tự tắt** — không tự động can thiệp; ưu tiên đơn giản, tránh bất ngờ.
- Q: Lựa chọn bật/tắt làm mờ có được ghi nhớ giữa các cuộc gọi không? → A: **Nhớ lựa chọn lần trước** (lưu cục bộ trên máy); cuộc gọi mới tự áp dụng lại trạng thái đó.
- Q: Khi camera đang tắt mà người dùng bấm "Làm mờ nền" thì xử lý ra sao? → A: **Lưu lựa chọn, áp dụng khi bật camera** (cho phép bật trước, hiệu ứng áp dụng ngay khi camera bật lại).
- Q: Ngưỡng FPS tối thiểu để spike kết luận "go"? → A: **≥ 24 fps** trên máy tầm trung đại diện.

## Bối cảnh

Tính năng gọi hiện có hỗ trợ 1-1 và nhóm ≤ 8 người trên hạ tầng media self-host. Các feature trước đã bổ sung tương tác trong cuộc gọi (reactions/giơ tay, gallery động, polls/Q&A) và chia sẻ màn hình. Hiện cuộc gọi **chưa có** cách che khung cảnh riêng tư phía sau người dùng — một nhu cầu phổ biến khi gọi từ nhà, phòng chung, hay nơi có người/vật phía sau không muốn để lộ.

Feature này cho phép người dùng **trên Web** bật một lớp **làm mờ nền** cho luồng camera của chính họ: khuôn mặt/người ở tiền cảnh giữ rõ, phần nền phía sau bị làm mờ. Vì lớp xử lý này nằm **trước khi phát luồng lên cuộc gọi**, nên **mọi người tham gia** (trên bất kỳ nền tảng nào) đều thấy phiên bản đã làm mờ — không cần thiết bị người xem hỗ trợ gì thêm.

Phạm vi cố ý hẹp và có kiểm soát rủi ro:
- **Chỉ Web.** Mobile (Android/iOS) và desktop **không** có nút này (chi phí hiệu năng/pin cao, để đợt sau). Người dùng nền tảng khác vẫn xem bình thường luồng đã hoặc chưa làm mờ của người khác.
- **Chỉ làm mờ, không thay nền bằng ảnh.** Virtual background (thay nền) cần mặt nạ (mask) chính xác hơn nhiều — ngoài phạm vi.
- **Bắt buộc spike trước.** Đây là tính năng **có thể bị dừng** sau spike nếu hiệu năng trên Flutter web không đạt ngưỡng chấp nhận được. Spike là một User Story riêng, ưu tiên cao nhất và là cổng go/no-go cho phần còn lại.
- **Không đụng backend, không đụng hạ tầng media**; giữ nguyên giới hạn ≤ 8 người.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Spike kiểm chứng khả thi & quyết định đi/dừng (Priority: P1)

Trước khi cam kết xây dựng đầy đủ, đội phát triển thực hiện một **spike kỹ thuật** để kiểm chứng rằng có thể gắn một lớp xử lý làm mờ nền vào luồng camera trên **Flutter web** và luồng đã làm mờ phát được vào cuộc gọi cho người khác nhìn thấy. Spike **đo FPS và mức tải CPU thực tế** trên vài cấu hình máy đại diện (máy tầm trung), rồi đưa ra **kết luận go/no-go** kèm số liệu. Nếu đạt ngưỡng chấp nhận được → tiếp tục US2/US3. Nếu không đạt → dừng feature, ghi lại lý do và số liệu, không xây tiếp.

**Why this priority**: Đây là rủi ro lớn nhất và không chắc chắn nhất của feature (hiệu năng + cầu nối JS↔Flutter web). Làm spike trước tránh đổ công vào một hướng có thể bất khả thi. Mọi User Story còn lại phụ thuộc kết quả spike này.

**Independent Test**: Trên một máy tính tầm trung, chạy bản dựng spike, bật làm mờ nền cho camera của mình trong một cuộc gọi thử với một thiết bị khác. Quan sát: (a) người ở thiết bị kia thấy nền của mình bị làm mờ; (b) đo được FPS luồng phát và mức CPU trước/sau khi bật; (c) có một kết luận đi/dừng bằng văn bản kèm số liệu.

**Acceptance Scenarios**:

1. **Given** một bản dựng spike chạy trên Web, **When** người dùng bật làm mờ nền trong cuộc gọi thử, **Then** thiết bị của người xem hiển thị luồng camera có phần nền bị làm mờ (tiền cảnh vẫn rõ ở mức chấp nhận được).
2. **Given** spike đang chạy, **When** đo hiệu năng trước và sau khi bật làm mờ, **Then** thu được số liệu FPS luồng phát và mức tải CPU tương ứng để so sánh với ngưỡng chấp nhận.
3. **Given** đã có số liệu đo, **When** kết thúc spike, **Then** có một **kết luận go/no-go** rõ ràng: nếu "go" → chốt ngưỡng và tham số cấu hình cho US2/US3; nếu "no-go" → feature dừng lại với lý do được ghi nhận.

---

### User Story 2 - Bật/tắt làm mờ nền cho camera của mình trên Web (Priority: P2)

Đang trong một cuộc gọi trên trình duyệt Web, người dùng muốn che khung cảnh phía sau. Họ bấm nút **"Làm mờ nền"** trong thanh điều khiển cuộc gọi. Luồng camera của họ chuyển sang phiên bản có nền được làm mờ; mọi người trong cuộc gọi thấy phiên bản đã làm mờ đó. Người dùng bấm lại để tắt, camera trở lại rõ hoàn toàn. Trạng thái bật/tắt được thể hiện rõ trên nút (đang bật/đang tắt).

**Why this priority**: Đây là phần mang lại giá trị người dùng cốt lõi của feature. Chỉ được triển khai **sau khi US1 kết luận "go"**.

**Independent Test**: Mở cuộc gọi giữa một máy Web và một thiết bị khác. Máy Web bấm "Làm mờ nền" → thiết bị kia thấy nền bị làm mờ, nút hiện trạng thái đang bật. Bấm lại → nền rõ trở lại, nút về trạng thái tắt.

**Acceptance Scenarios**:

1. **Given** người dùng đang gọi trên Web với camera đang bật, **When** họ bấm "Làm mờ nền", **Then** luồng camera phát đi có phần nền bị làm mờ và mọi người tham gia thấy phiên bản đã làm mờ.
2. **Given** làm mờ nền đang bật, **When** người dùng bấm "Làm mờ nền" lần nữa, **Then** hiệu ứng làm mờ tắt và luồng camera trở lại rõ hoàn toàn cho mọi người.
3. **Given** làm mờ nền đang bật, **When** người dùng nhìn thanh điều khiển, **Then** nút thể hiện rõ trạng thái "đang bật".
4. **Given** camera đang **tắt** (người dùng đã tắt camera), **When** người dùng bấm "Làm mờ nền", **Then** hệ thống **lưu lựa chọn** và **áp dụng ngay khi camera được bật lại**, không gây lỗi hay rớt cuộc gọi.
5. **Given** làm mờ nền đang bật, **When** người dùng tắt camera rồi bật lại, **Then** trạng thái làm mờ được giữ đúng theo lựa chọn của người dùng (không tự bật/tắt ngoài ý muốn).
6. **Given** người dùng đã **bật làm mờ ở cuộc gọi trước** trên cùng máy, **When** họ vào một cuộc gọi mới trên Web, **Then** làm mờ nền **tự bật lại** theo lựa chọn đã ghi nhớ.

---

### User Story 3 - Giới hạn nền tảng: nút chỉ hiện trên Web (Priority: P3)

Để tránh nhầm lẫn và lỗi trên nền tảng chưa hỗ trợ, nút "Làm mờ nền" **chỉ xuất hiện trên Web**. Người dùng trên mobile (Android/iOS) và desktop **không thấy** nút này. Việc thiếu nút không ảnh hưởng gì tới khả năng xem: người dùng mobile/desktop vẫn thấy luồng đã làm mờ (nếu người phát bật) hay chưa làm mờ của người khác bình thường.

**Why this priority**: Là lớp hoàn thiện đảm bảo trải nghiệm sạch trên mọi nền tảng; US1/US2 vẫn có giá trị mà không cần phần này, nhưng cần trước khi phát hành để tránh nút "chết" trên nền tảng không hỗ trợ.

**Independent Test**: Mở cùng cuộc gọi trên một máy Web và một điện thoại. Máy Web thấy nút "Làm mờ nền"; điện thoại **không** thấy nút. Khi máy Web bật làm mờ, điện thoại vẫn xem được luồng đã làm mờ bình thường.

**Acceptance Scenarios**:

1. **Given** người dùng vào cuộc gọi trên **Web**, **When** họ mở thanh điều khiển, **Then** nút "Làm mờ nền" hiển thị.
2. **Given** người dùng vào cuộc gọi trên **mobile hoặc desktop**, **When** họ mở thanh điều khiển, **Then** nút "Làm mờ nền" **không** hiển thị.
3. **Given** một người dùng Web đang bật làm mờ nền, **When** một người dùng mobile xem luồng của họ, **Then** người dùng mobile thấy phần nền đã bị làm mờ (chỉ xem, không có nút điều khiển làm mờ).

---

### Edge Cases

- **Máy yếu / hiệu năng tụt khi đang gọi**: khi bật làm mờ khiến FPS tụt sâu hoặc CPU quá tải, hệ thống **giữ nguyên hiệu ứng** và để người dùng **tự tắt** (không tự động can thiệp trong đợt này).
- **Bật làm mờ khi camera đang tắt**: hệ thống **lưu lựa chọn** và áp dụng ngay khi camera bật lại (US2 kịch bản 4).
- **Đổi thiết bị camera** (chọn webcam khác) khi làm mờ đang bật: hiệu ứng làm mờ phải tiếp tục áp dụng cho nguồn camera mới, không rơi về rõ ngoài ý muốn.
- **Trình duyệt không hỗ trợ** khả năng cần thiết cho làm mờ: nút nên ẩn hoặc vô hiệu kèm giải thích, không thất bại im lặng.
- **Bật/tắt liên tục nhiều lần**: không được gây rò rỉ tài nguyên, treo, hay rớt cuộc gọi.
- **Ghi nhớ lựa chọn giữa các cuộc gọi**: người dùng đã bật làm mờ ở cuộc trước thì cuộc sau **tự bật lại** theo lựa chọn đã lưu (US2 kịch bản 6).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hệ thống PHẢI thực hiện một **spike kỹ thuật** kiểm chứng khả năng gắn lớp làm mờ nền vào luồng camera trên Web **trước khi** triển khai đầy đủ, và tạo ra kết luận **go/no-go** kèm số liệu FPS và mức tải CPU đo được (FR gắn với US1).
- **FR-002**: Trong spike, hệ thống PHẢI cho phép đo được FPS của luồng camera phát đi và mức tải CPU **trước và sau** khi bật làm mờ, trên ít nhất một cấu hình máy tầm trung đại diện.
- **FR-003**: Người dùng **trên Web** PHẢI bật/tắt được làm mờ nền cho luồng camera của **chính mình** bằng một nút trong thanh điều khiển cuộc gọi (triển khai chỉ khi US1 kết luận "go").
- **FR-004**: Khi làm mờ nền bật, hệ thống PHẢI phát luồng camera có **phần nền bị làm mờ** (tiền cảnh/người vẫn nhận ra được) tới mọi người tham gia; khi tắt, luồng trở lại rõ hoàn toàn.
- **FR-005**: Hệ thống PHẢI **chỉ làm mờ**, KHÔNG thay nền bằng ảnh ảo (virtual background nằm ngoài phạm vi).
- **FR-006**: Nút "Làm mờ nền" PHẢI **chỉ hiển thị trên Web**; PHẢI ẩn trên mobile (Android/iOS) và desktop.
- **FR-007**: Nút "Làm mờ nền" PHẢI thể hiện rõ **trạng thái hiện tại** (đang bật / đang tắt).
- **FR-008**: Người xem trên **bất kỳ nền tảng nào** PHẢI thấy được luồng đã làm mờ của người phát mà **không cần** thiết bị của họ hỗ trợ khả năng làm mờ (xử lý diễn ra phía người phát).
- **FR-009**: Việc bật/tắt làm mờ nền KHÔNG được làm **rớt cuộc gọi**, gián đoạn âm thanh, hay rò rỉ tài nguyên khi thao tác lặp lại nhiều lần.
- **FR-010**: Khi trình duyệt/thiết bị không đủ khả năng chạy làm mờ, hệ thống PHẢI xử lý tường minh (ẩn/vô hiệu nút kèm giải thích), KHÔNG thất bại im lặng.
- **FR-011**: Feature này KHÔNG được thay đổi backend, hạ tầng media, hay giới hạn số người trong cuộc gọi.
- **FR-012**: Khi người dùng bật làm mờ trong lúc **camera đang tắt**, hệ thống PHẢI lưu lựa chọn và **tự áp dụng hiệu ứng khi camera được bật lại** (không báo lỗi, không treo).
- **FR-013**: Hệ thống PHẢI **ghi nhớ lựa chọn bật/tắt làm mờ trên máy đó** (lưu cục bộ phía client) và tự áp dụng lại ở các cuộc gọi Web tiếp theo.
- **FR-014**: Khi hiệu năng tụt lúc đang gọi, hệ thống KHÔNG tự động tắt làm mờ; người dùng tự tắt nếu muốn (không có cơ chế giám sát/tự-tắt runtime trong đợt này).

### Key Entities

*Không có thực thể dữ liệu bền mới.* Feature chỉ tác động lên luồng media cục bộ phía người phát và một cờ trạng thái UI (đang bật/tắt làm mờ), không lưu vào cơ sở dữ liệu backend.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Spike (US1) kết thúc với một **quyết định go/no-go bằng văn bản** kèm số liệu FPS và CPU đo được — đội có đủ căn cứ để quyết có xây tiếp hay không mà không cần đoán.
- **SC-002**: Khi làm mờ nền bật trên một máy tầm trung, luồng camera phát đi giữ được **≥ 24 khung hình/giây** (ngưỡng "go" của spike) và không giật rõ rệt.
- **SC-003**: Người dùng bật hoặc tắt làm mờ nền và thấy kết quả phản ánh trên luồng của mình trong vòng **~2 giây**.
- **SC-004**: Trong toàn bộ thử nghiệm bật/tắt làm mờ (kể cả lặp lại nhiều lần), **không có** trường hợp rớt cuộc gọi hay mất âm thanh do thao tác làm mờ.
- **SC-005**: Nút "Làm mờ nền" xuất hiện trên **100%** phiên Web và **0%** phiên mobile/desktop được kiểm thử.
- **SC-006**: Người xem trên mọi nền tảng thấy đúng phiên bản luồng (đã làm mờ khi người phát bật, rõ khi tắt) trong các phiên kiểm thử.

## Assumptions

- **Chỉ Web trong đợt này.** Mobile và desktop nằm ngoài phạm vi vì chi phí hiệu năng/pin; người dùng các nền tảng đó vẫn xem được luồng của người khác bình thường.
- **Chỉ làm mờ, không thay nền ảo.** Chấp nhận mô hình phân tách người/nền nhẹ, dung thứ với mặt nạ chưa hoàn hảo (mép có thể chưa sắc), đổi lấy hiệu năng.
- **Tính năng phụ thuộc kết quả spike (US1).** Nếu spike kết luận "no-go", US2/US3 KHÔNG được triển khai; feature dừng lại và tài liệu ghi rõ lý do.
- **Tái dùng hạ tầng call hiện có**, không thêm dịch vụ backend, không migration, không đổi giới hạn ≤ 8 người.
- **Máy đại diện để đo hiệu năng**: máy tính xách tay tầm trung phổ thông; không nhắm tới máy đời quá cũ/yếu. Ngưỡng "go" của spike là **≥ 24 fps**.
- **Hành vi khi hiệu năng tụt lúc đang gọi**: giữ nguyên hiệu ứng, người dùng tự tắt — không có giám sát/tự-tắt runtime trong đợt này.
- **Ghi nhớ lựa chọn giữa các cuộc gọi**: có — lưu cục bộ phía client và tự áp dụng lại ở cuộc gọi Web sau.
- **Cường độ làm mờ** giả định là một mức cố định (không cần thanh trượt điều chỉnh độ mờ trong đợt này) trừ khi có yêu cầu khác.
