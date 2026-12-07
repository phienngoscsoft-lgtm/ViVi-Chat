# Feature Specification: Gọi thoại/video trong cuộc trò chuyện (giai đoạn 1 — foreground)

**Feature Branch**: `017-livekit-call`

**Created**: 2026-07-17

**Status**: Draft

**Input**: User description: "Tính năng gọi thoại/video (1-1 và nhóm) cho app chat, dùng LiveKit self-host làm SFU media server. Phạm vi giai đoạn 1: gọi được khi app đang mở (foreground). Signaling vòng đời cuộc gọi (mời/đổ chuông/chấp nhận/từ chối/kết thúc/nhỡ) qua kênh realtime hiện có. Gọi 1-1 và gọi nhóm trong room chat, audio trước video sau. Ngoài phạm vi: đổ chuông khi app bị kill, ghi âm cuộc gọi, screen share."

## Clarifications

### Session 2026-07-17

- Q: Giai đoạn 1 hỗ trợ gọi trên những nền tảng nào? → A: Mobile (iOS/Android) + Web đều gọi được.
- Q: Khi một tài khoản đang mở app trên nhiều thiết bị và có cuộc gọi đến, hệ thống đổ chuông thế nào? → A: Đổ chuông mọi thiết bị đang mở; nhận/từ chối ở một thiết bị thì các thiết bị còn lại tự dừng.
- Q: Cuộc gọi nhóm ở giai đoạn 1 hỗ trợ những gì? → A: Cả thoại + video, tối đa 8 người.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Gọi thoại 1-1 trong cuộc trò chuyện trực tiếp (Priority: P1)

Người dùng đang mở cuộc trò chuyện 1-1 với một người bạn, bấm nút gọi thoại. Bên kia (đang mở app) thấy màn hình cuộc gọi đến kèm tên/avatar người gọi và tiếng chuông, có thể chấp nhận hoặc từ chối. Khi chấp nhận, hai bên nói chuyện được với nhau; một trong hai bên có thể kết thúc cuộc gọi bất cứ lúc nào.

**Why this priority**: Đây là giá trị cốt lõi của tính năng — không có gọi thoại 1-1 thì mọi phần còn lại vô nghĩa. Một mình story này đã là MVP dùng được.

**Independent Test**: Hai thiết bị đăng nhập hai tài khoản, mở app; máy A gọi, máy B đổ chuông, chấp nhận, nói chuyện 2 chiều, kết thúc từ một trong hai máy.

**Acceptance Scenarios**:

1. **Given** hai người dùng đang mở app và là thành viên một cuộc trò chuyện 1-1, **When** người A bấm gọi thoại, **Then** người A thấy trạng thái "đang đổ chuông" và người B thấy màn hình cuộc gọi đến với tên/avatar của A trong vòng 3 giây.
2. **Given** người B đang thấy màn hình cuộc gọi đến, **When** B chấp nhận, **Then** hai bên nghe được tiếng nhau và cả hai thấy trạng thái "đang trong cuộc gọi" kèm thời lượng đang chạy.
3. **Given** người B đang thấy màn hình cuộc gọi đến, **When** B từ chối, **Then** cuộc gọi kết thúc ở cả hai phía và A thấy thông báo cuộc gọi bị từ chối.
4. **Given** hai bên đang trong cuộc gọi, **When** một bên bấm kết thúc, **Then** cuộc gọi đóng ở cả hai phía và luồng chat hiển thị tin nhắn hệ thống "cuộc gọi thoại, thời lượng X".
5. **Given** người A đang đổ chuông người B, **When** A hủy trước khi B trả lời, **Then** màn hình cuộc gọi đến của B biến mất và B thấy tin "cuộc gọi nhỡ" trong luồng chat.
6. **Given** người A gọi người B nhưng B không trả lời, **When** hết thời gian đổ chuông (60 giây), **Then** cuộc gọi tự kết thúc, A thấy "không trả lời", B thấy "cuộc gọi nhỡ" trong luồng chat.

---

### User Story 2 - Bật video trong cuộc gọi (Priority: P2)

Người dùng có thể bắt đầu cuộc gọi video (camera bật sẵn) hoặc bật/tắt camera giữa chừng trong một cuộc gọi thoại đang diễn ra. Hai bên nhìn thấy hình của nhau; ai tắt camera thì bên kia thấy avatar thay thế.

**Why this priority**: Video là mở rộng tự nhiên của cuộc gọi thoại, dùng chung toàn bộ vòng đời cuộc gọi của US1 — làm sau khi nền tảng thoại đã vững.

**Independent Test**: Từ cuộc gọi thoại đang diễn ra (US1), một bên bật camera — bên kia thấy hình trong vòng 3 giây; tắt camera — bên kia thấy avatar.

**Acceptance Scenarios**:

1. **Given** cuộc trò chuyện 1-1, **When** người A bấm gọi video, **Then** cuộc gọi bắt đầu với camera của A bật sẵn và B thấy màn hình cuộc gọi đến ghi rõ là cuộc gọi video.
2. **Given** hai bên đang trong cuộc gọi thoại, **When** một bên bật camera, **Then** bên kia nhìn thấy hình trong vòng 3 giây mà cuộc gọi không bị gián đoạn tiếng.
3. **Given** hai bên đang trong cuộc gọi video, **When** một bên tắt camera, **Then** bên kia thấy avatar thay cho video, tiếng vẫn liên tục.
4. **Given** đang trong cuộc gọi video, **When** người dùng bấm đổi camera trước/sau (mobile), **Then** hình gửi đi chuyển sang camera còn lại không gián đoạn cuộc gọi.

---

### User Story 3 - Gọi nhóm trong phòng chat (Priority: P3)

Trong một phòng chat nhóm, một thành viên bắt đầu cuộc gọi. Các thành viên khác đang mở app thấy lời mời tham gia (đổ chuông), có thể vào hoặc bỏ qua. Người vào sau vẫn tham gia được khi cuộc gọi đang diễn ra; từng người rời đi độc lập; cuộc gọi kết thúc khi người cuối cùng rời.

**Why this priority**: Giá trị cao nhưng phức tạp hơn hẳn (nhiều người tham gia, vào/rời giữa chừng) và phụ thuộc nền tảng của US1/US2.

**Independent Test**: Ba thiết bị trong cùng phòng nhóm; máy A bắt đầu gọi, máy B và C đổ chuông; B vào ngay, C vào sau 1 phút; lần lượt rời; kiểm tra cuộc gọi kết thúc khi người cuối rời và tin nhắn hệ thống ghi lại cuộc gọi.

**Acceptance Scenarios**:

1. **Given** phòng nhóm có N thành viên đang mở app, **When** một thành viên bắt đầu cuộc gọi, **Then** các thành viên còn lại thấy lời mời cuộc gọi trong vòng 3 giây, đồng thời trong phòng chat hiện banner "cuộc gọi đang diễn ra".
2. **Given** cuộc gọi nhóm đang diễn ra, **When** một thành viên chưa tham gia bấm vào banner, **Then** người đó vào cuộc gọi và mọi người trong cuộc gọi thấy người mới xuất hiện.
3. **Given** cuộc gọi nhóm 3 người, **When** một người rời, **Then** hai người còn lại tiếp tục nói chuyện bình thường.
4. **Given** cuộc gọi nhóm chỉ còn 1 người, **When** người đó rời, **Then** cuộc gọi kết thúc, banner biến mất, luồng chat ghi tin nhắn hệ thống về cuộc gọi (ai bắt đầu, thời lượng).
5. **Given** một thành viên bị mời nhưng bỏ qua không vào, **When** cuộc gọi kết thúc, **Then** thành viên đó không thấy "cuộc gọi nhỡ" cá nhân mà chỉ thấy tin nhắn hệ thống của phòng về cuộc gọi đã diễn ra.

---

### User Story 4 - Điều khiển trong cuộc gọi (Priority: P2)

Trong mọi cuộc gọi, người dùng điều khiển được: tắt/bật micro của mình, chuyển loa ngoài/loa trong (mobile), và thấy trạng thái mất kết nối/đang kết nối lại khi mạng chập chờn.

**Why this priority**: Không có mute và loa ngoài thì cuộc gọi thoại gần như không dùng được trong thực tế; đây là một phần của trải nghiệm gọi tối thiểu.

**Independent Test**: Trong cuộc gọi 1-1, tắt micro — bên kia không nghe thấy và thấy biểu tượng mute; bật loa ngoài — âm lượng phát qua loa ngoài; tắt mạng 5 giây rồi bật lại — cuộc gọi tự nối lại.

**Acceptance Scenarios**:

1. **Given** đang trong cuộc gọi, **When** người dùng tắt micro, **Then** phía bên kia không nghe thấy nữa và thấy chỉ báo người này đang tắt tiếng.
2. **Given** đang trong cuộc gọi trên mobile, **When** người dùng bật loa ngoài, **Then** âm thanh chuyển sang loa ngoài ngay lập tức.
3. **Given** đang trong cuộc gọi, **When** mạng của một bên gián đoạn dưới 10 giây, **Then** cuộc gọi tự khôi phục không cần thao tác, trong lúc đó cả hai bên thấy trạng thái "đang kết nối lại".
4. **Given** đang trong cuộc gọi, **When** mạng của một bên mất quá 30 giây, **Then** cuộc gọi kết thúc ở cả hai phía với thông báo mất kết nối, luồng chat vẫn ghi lại cuộc gọi với thời lượng đã diễn ra.

---

### Edge Cases

- Người được gọi không mở app (offline hoặc app ở background): với giai đoạn 1, người đó không đổ chuông; sau timeout, cuộc gọi ghi nhận là nhỡ và hiển thị trong luồng chat khi họ mở app lại.
- Người được gọi đang trong một cuộc gọi khác: hệ thống báo "máy bận" cho người gọi và ghi cuộc gọi nhỡ cho người được gọi.
- Hai người gọi cho nhau gần như đồng thời trong cùng cuộc trò chuyện: chỉ một cuộc gọi được thiết lập, không tạo hai cuộc gọi song song.
- Người dùng từ chối cấp quyền micro/camera cho app: hiển thị hướng dẫn mở quyền trong cài đặt, không bắt đầu cuộc gọi ở trạng thái nửa vời.
- Người gọi thoát app / mất mạng ngay sau khi bấm gọi: bên được gọi không bị "chuông ma" — màn hình cuộc gọi đến tự biến mất sau timeout.
- Bắt đầu gọi trong phòng nhóm đang có cuộc gọi diễn ra: người bấm được đưa vào cuộc gọi hiện có thay vì tạo cuộc gọi mới.
- Thành viên bị xoá khỏi phòng nhóm khi đang trong cuộc gọi của phòng đó: bị đưa ra khỏi cuộc gọi.
- Cuộc gọi nhóm ở phòng đông thành viên: số người tham gia đồng thời tối đa 8; người thứ 9 bấm vào được báo cuộc gọi đã đầy.
- Tài khoản mở app trên nhiều thiết bị: mọi thiết bị cùng đổ chuông; nhận trên một thiết bị thì các thiết bị khác dừng ngay; thiết bị đang trong cuộc gọi không đổ chuông cuộc gọi khác (áp dụng quy tắc "máy bận" theo tài khoản).

## Requirements *(mandatory)*

### Functional Requirements

**Vòng đời cuộc gọi**

- **FR-001**: Người dùng PHẢI bắt đầu được cuộc gọi thoại hoặc video từ màn hình cuộc trò chuyện 1-1 và phòng nhóm mà mình là thành viên.
- **FR-002**: Hệ thống PHẢI hiển thị lời mời cuộc gọi (đổ chuông) cho những người được gọi đang mở app trong vòng 3 giây, kèm danh tính người gọi và loại cuộc gọi (thoại/video).
- **FR-003**: Người được gọi PHẢI chấp nhận hoặc từ chối được lời mời; từ chối kết thúc đổ chuông ở mọi phía liên quan.
- **FR-004**: Người gọi PHẢI hủy được cuộc gọi khi đang đổ chuông; màn hình cuộc gọi đến của bên kia phải biến mất ngay.
- **FR-005**: Cuộc gọi không được trả lời sau 60 giây đổ chuông PHẢI tự kết thúc và ghi nhận là cuộc gọi nhỡ.
- **FR-006**: Bất kỳ bên nào trong cuộc gọi PHẢI kết thúc được cuộc gọi của mình bất cứ lúc nào; với gọi 1-1 điều này kết thúc cuộc gọi cho cả hai, với gọi nhóm chỉ người đó rời đi.
- **FR-007**: Mỗi cuộc gọi kết thúc (hoàn thành, nhỡ, từ chối, mất kết nối) PHẢI để lại một tin nhắn hệ thống trong luồng chat tương ứng, ghi loại cuộc gọi, kết cục và thời lượng (nếu có).
- **FR-008**: Một người dùng PHẢI chỉ ở trong tối đa một cuộc gọi tại một thời điểm; cuộc gọi đến khi đang bận phải được báo "máy bận" cho người gọi và ghi nhỡ cho người được gọi.
- **FR-021**: Khi một tài khoản đang mở app trên nhiều thiết bị, mọi thiết bị PHẢI cùng đổ chuông khi có cuộc gọi đến; chấp nhận hoặc từ chối trên một thiết bị PHẢI dừng đổ chuông ngay trên các thiết bị còn lại, và cuộc gọi chỉ diễn ra trên thiết bị đã chấp nhận.

**Trong cuộc gọi**

- **FR-009**: Người dùng PHẢI tắt/bật được micro của mình; trạng thái tắt tiếng phải hiển thị cho những người còn lại.
- **FR-010**: Người dùng PHẢI bật/tắt được camera giữa chừng và đổi được camera trước/sau trên mobile mà không gián đoạn âm thanh.
- **FR-011**: Người dùng trên mobile PHẢI chuyển được giữa loa trong và loa ngoài.
- **FR-012**: Khi mạng gián đoạn ngắn (dưới 10 giây), cuộc gọi PHẢI tự khôi phục; khi mất kết nối quá 30 giây, cuộc gọi PHẢI kết thúc rõ ràng thay vì treo vô hạn.

**Gọi nhóm**

- **FR-013**: Trong phòng nhóm đang có cuộc gọi, hệ thống PHẢI hiển thị banner "cuộc gọi đang diễn ra" cho mọi thành viên mở phòng đó, kèm nút tham gia.
- **FR-014**: Thành viên phòng PHẢI tham gia được cuộc gọi nhóm đang diễn ra bất cứ lúc nào (không cần được mời lại), và rời đi độc lập.
- **FR-015**: Cuộc gọi nhóm PHẢI kết thúc khi người tham gia cuối cùng rời; hệ thống không giữ cuộc gọi rỗng.
- **FR-016**: Cuộc gọi nhóm PHẢI giới hạn 8 người tham gia đồng thời; người vào khi đã đầy phải nhận thông báo rõ ràng.

**Quyền truy cập & an toàn**

- **FR-017**: Chỉ thành viên của cuộc trò chuyện/phòng PHẢI tham gia được cuộc gọi thuộc cuộc trò chuyện/phòng đó; người ngoài không thể vào kể cả khi biết định danh cuộc gọi.
- **FR-018**: Thành viên bị xoá khỏi phòng khi đang trong cuộc gọi của phòng PHẢI bị đưa ra khỏi cuộc gọi.
- **FR-019**: Nếu người dùng chưa cấp quyền micro (và camera với cuộc gọi video), hệ thống PHẢI hướng dẫn cấp quyền và không được bắt đầu/tham gia cuộc gọi khi thiếu quyền tối thiểu (micro).
- **FR-020**: Nội dung âm thanh/hình ảnh cuộc gọi KHÔNG được lưu trữ lại trên máy chủ; chỉ metadata cuộc gọi (ai gọi, khi nào, kết cục, thời lượng) được lưu làm lịch sử.

### Key Entities

- **Cuộc gọi (Call)**: một phiên gọi thuộc về đúng một cuộc trò chuyện (1-1 hoặc phòng nhóm); có loại (thoại/video khởi tạo), người khởi tạo, thời điểm bắt đầu/kết thúc, kết cục (hoàn thành / nhỡ / từ chối / bận / mất kết nối).
- **Người tham gia cuộc gọi (Call Participant)**: một người dùng trong một cuộc gọi; có thời điểm vào/rời, trạng thái mic/camera.
- **Tin nhắn hệ thống về cuộc gọi**: bản ghi trong luồng chat đại diện cho một cuộc gọi đã kết thúc; hiển thị được cho cả người không tham gia (trong phòng nhóm).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Từ lúc bấm gọi đến lúc bên kia đổ chuông không quá 3 giây trong điều kiện mạng bình thường.
- **SC-002**: Từ lúc chấp nhận cuộc gọi đến lúc hai bên nghe được tiếng nhau không quá 3 giây.
- **SC-003**: Cuộc gọi nhóm hoạt động ổn định với 8 người tham gia đồng thời, tiếng và hình của mọi người tới đủ những người còn lại.
- **SC-004**: 100% cuộc gọi kết thúc (kể cả nhỡ/từ chối/mất kết nối) để lại đúng một tin nhắn hệ thống trong luồng chat.
- **SC-005**: Gián đoạn mạng dưới 10 giây không làm rớt cuộc gọi; người dùng không phải thao tác gì để nối lại.
- **SC-006**: Người ngoài cuộc trò chuyện không tham gia được cuộc gọi trong mọi trường hợp thử nghiệm.
- **SC-007**: Người dùng hoàn thành thao tác "gọi → bên kia nghe máy" chỉ với 1 chạm ở mỗi phía (1 chạm để gọi, 1 chạm để nghe).

## Assumptions

- Giai đoạn 1 chỉ yêu cầu đổ chuông khi app đang mở (foreground hoặc đang chạy có kết nối realtime); đổ chuông khi app bị tắt hẳn thuộc giai đoạn sau (đã ghi trong roadmap tính năng).
- Ghi âm/ghi hình cuộc gọi và chia sẻ màn hình nằm ngoài phạm vi giai đoạn này.
- Quy mô sử dụng là cá nhân/nhóm nhỏ (hạ tầng tự vận hành); giới hạn 8 người/cuộc gọi nhóm là đủ và có thể nâng sau.
- Timeout đổ chuông 60 giây và ngưỡng mất kết nối 30 giây là giá trị mặc định hợp lý, có thể cấu hình được về sau.
- Tài khoản và quyền thành viên cuộc trò chuyện dùng lại hệ thống xác thực và dữ liệu thành viên hiện có của app.
- Người dùng chạy app trên mobile (iOS/Android) hoặc web; cả ba nền tảng đều trong phạm vi hỗ trợ.
- Hạ tầng máy chủ media tự vận hành (self-host) cùng cụm với hệ thống hiện tại; băng thông máy chủ đáp ứng được 8 luồng video đồng thời.
