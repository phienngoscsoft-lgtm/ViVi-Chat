# Đánh giá & Thứ tự Ưu tiên Xử lý Kiến trúc Hệ thống App Chat

Dựa trên việc phân tích mã nguồn (Backend: Spring Boot, PostgreSQL, Centrifugo | Frontend: Flutter), tôi xin đưa ra đánh giá dưới góc độ một Solution Architect. 

Để tối ưu hóa tài nguyên phát triển và đảm bảo tính ổn định, bảo mật cũng như khả năng mở rộng của hệ thống, tôi đã phân loại và sắp xếp lại **17 vấn đề kiến trúc** theo 4 mức độ ưu tiên:

*   **P0: CẬP BÁCH (Critical)**: Cần giải quyết ngay lập tức. Đây là các vấn đề liên quan trực tiếp đến Bảo mật, rủi ro sập hệ thống (DoS/OOM), hoặc những thiết kế nền tảng cực kỳ khó sửa đổi về sau nếu dữ liệu đã phình to.
*   **P1: CAO (High)**: Ảnh hưởng trực tiếp tới Trải nghiệm người dùng cốt lõi (Core UX), Hiệu năng DB chính, và rủi ro thắt cổ chai tài nguyên dưới tải cao.
*   **P2: TRUNG BÌNH (Medium)**: Các tối ưu hóa về thiết kế cơ sở dữ liệu, đồng bộ hóa thời gian và tăng tính tin cậy của luồng xử lý bất đồng bộ.
*   **P3: THẤP (Low)**: Các định hướng tối ưu hóa chi phí lưu trữ dài hạn hoặc chuyển đổi công nghệ khi hệ thống đạt quy mô rất lớn (hàng triệu người dùng hoạt động).

---

## Bảng Tổng hợp Độ ưu tiên (Prioritization Matrix)

| Độ ưu tiên | Vấn đề | Tác động chính | Lý do ưu tiên |
| :--- | :--- | :--- | :--- |
| **P0: CẬP BÁCH** | **Vấn đề 3**: Sinh khóa chính tiềm ẩn rủi ro đụng độ<br>**Vấn đề 13**: OOM khi fetch Link Preview file lớn<br>**Vấn đề 14**: Thiếu Timeout & Circuit Breaker cho Centrifugo<br>**Vấn đề 12**: Thiếu Refresh Token & cơ chế thu hồi quyền | Tránh sập server (OOM/Thread Block), Bảo mật hệ thống, tránh "nợ kỹ thuật" cực khó sửa về sau. | Các lỗi bảo mật và ổn định hạ tầng có thể kéo sập API Server ngay cả với lượng người dùng nhỏ. Khóa chính (ID) cần chuẩn hóa trước khi có data thực tế. |
| **P1: CAO** | **Vấn đề 10**: Tìm kiếm gây full table scan<br>**Vấn đề 5**: Lỗi phân trang Cursor<br>**Vấn đề 7**: Upload file gây nghẽn cổ chai RAM/Băng thông<br>**Vấn đề 11**: Frontend thiếu cơ chế Offline-First<br>**Vấn đề 15**: Thiếu Rate Limiting chống spam/DoS | Trải nghiệm người dùng (UI lag/mất tin nhắn), tối ưu tài nguyên mạng/bộ nhớ và bảo vệ DB. | Ảnh hưởng trực tiếp đến trải nghiệm thực tế của người dùng chat (lỗi phân trang, không xem được offline, upload chậm) và hiệu năng DB. |
| **P2: TRUNG BÌNH** | **Vấn đề 1**: "Dual Write" khi gửi tin nhắn<br>**Vấn đề 16**: Mất đồng bộ event nhóm realtime<br>**Vấn đề 2**: Bảng Messages quá "mập" (Fat Entity)<br>**Vấn đề 8**: Lỗi Clock Drift khi scale ngang<br>**Vấn đề 4**: Xử lý bất đồng bộ thiếu an toàn | Tính nhất quán dữ liệu (eventual consistency), cấu trúc DB sạch, độ tin cậy của task chạy ngầm. | Cải thiện độ tin cậy của hệ thống. Có thể xử lý sau khi đã giải quyết xong các rủi ro sập ứng dụng ở nhóm P0 & P1. |
| **P3: THẤP** | **Vấn đề 9**: Rò rỉ tài nguyên rác (Orphaned S3 files)<br>**Vấn đề 17**: Database Bloat & RAM Exhaustion khi data lớn<br>**Vấn đề 6**: Chuyển đổi Database tin nhắn sang NoSQL | Tiết kiệm chi phí lưu trữ, tối ưu hóa DB khi đạt quy mô cực lớn (Big Data). | Các vấn đề này chỉ thực sự phát sinh khi hệ thống đã chạy ổn định một thời gian dài và có lượng dữ liệu khổng lồ. |

---

## Chi tiết Đánh giá & Giải pháp theo Thứ tự Ưu tiên

### NHÓM P0: CẬP BÁCH (CRITICAL) - Xử lý ngay lập tức

#### 1. [Vấn đề 3 cũ] Sinh khóa chính (ID Generation) tiềm ẩn rủi ro đụng độ (Collision)
*   **Đánh giá Kiến trúc:** Đây là vấn đề **cực kỳ nghiêm trọng về mặt dữ liệu**. Việc băm UUID rồi cắt lấy 16 ký tự làm tăng xác suất trùng ID (Birthday Paradox) rất nhanh khi số lượng tin nhắn tăng lên. Nếu để hệ thống chạy production một thời gian rồi mới sửa, việc migration lại toàn bộ khóa chính và khóa ngoại của hàng triệu tin nhắn sẽ là một "cơn ác mộng" kiến trúc. Hơn nữa, UUID ngẫu nhiên làm giảm hiệu suất index B-Tree của PostgreSQL.
*   **Hiện trạng:** Tạo ID tin nhắn/phòng bằng cách băm UUID rồi cắt chuỗi: `UUID.randomUUID().toString().replace("-", "").substring(0, 16)`.
*   **Thiếu sót:** Việc cắt UUID xuống còn 16 ký tự làm mất đi tính độc nhất toàn cục của UUID, nguy cơ đụng độ (collision) ID sẽ tăng theo hàm số mũ khi hệ thống phát triển (Birthday Paradox). Hơn nữa, chuỗi ngẫu nhiên làm giảm hiệu suất chèn (insert) vào B-Tree index của PostgreSQL do hiện tượng phân mảnh (fragmentation).
*   **Giải pháp:**
    *   Dùng **ULID** (Universally Unique Lexicographically Sortable Identifier) hoặc thuật toán **Snowflake ID** (giống Twitter, Discord).
    *   *Ưu điểm:* ID vẫn là chuỗi/số độc nhất, nhưng có chứa timestamp ở phần đầu nên luôn tăng dần (sortable). Điều này giúp insert vào DB cực kỳ nhanh và hỗ trợ làm cursor phân trang (pagination) trực tiếp bằng ID thay vì dùng `created_at`.

#### 2. [Vấn đề 13 cũ] Nguy cơ lỗi tràn bộ nhớ (OutOfMemoryError) khi fetch Link Preview từ các file cực lớn
*   **Đánh giá Kiến trúc:** Rủi ro **DoS trực tiếp**. Một kẻ tấn công hoặc người dùng vô tình gửi link dẫn tới file dung lượng lớn (video 4K, file ZIP dung lượng hàng GB) sẽ khiến JVM cố gắng đọc toàn bộ vào Heap RAM dưới dạng byte array, gây OOM ngay lập tức và kéo sập API Server. Lỗi này rất dễ khai thác để phá hoại hệ thống.
*   **Hiện trạng:** Trong `LinkPreviewFetcher.java`, hệ thống đang sử dụng `HttpResponse.BodyHandlers.ofByteArray()` để tải nội dung trang web cần lấy preview.
*   **Thiếu sót:** Phương thức này sẽ tải toàn bộ response body vào Heap RAM trước khi trả ra kết quả để kiểm tra dung lượng. Nếu người dùng gửi tin nhắn chứa link tới một file dung lượng cực lớn (ví dụ video 1GB hoặc file ZIP bom), Java HttpClient sẽ cố tải toàn bộ file này vào bộ nhớ, gây lỗi `OutOfMemoryError` (OOM) làm crash API Server.
*   **Giải pháp:** Sử dụng `HttpResponse.BodyHandlers.ofInputStream()` kết hợp với việc đọc dữ liệu theo từng chunk và đếm tổng số byte đã nhận. Chủ động đóng stream và ngắt kết nối HTTP ngay khi kích thước vượt quá giới hạn cho phép (ví dụ 1MB) để bảo vệ tài nguyên bộ nhớ.

#### 3. [Vấn đề 14 cũ] Thiếu cơ chế Connection Timeout và Circuit Breaker cho tích hợp Centrifugo
*   **Đánh giá Kiến trúc:** Rủi ro **Lỗi lan truyền (Cascade Failure)**. Centrifugo là dịch vụ realtime bên ngoài API Server. Nếu Centrifugo bị treo hoặc mạng nghẽn, Spring WebClient không có timeout sẽ giữ các luồng kết nối mở vô hạn. Dưới tải cao, toàn bộ thread pool của Spring Boot sẽ bị cạn kiệt (blocking), khiến toàn bộ API Server bị đơ và không thể xử lý bất kỳ request nào khác từ người dùng (kể cả đăng nhập, tải trang).
*   **Hiện trạng:** `CentrifugoClient.java` khởi tạo `WebClient` với cấu hình mặc định của Spring WebClient/Reactor Netty mà không chỉ định timeout hay retry cụ thể.
*   **Thiếu sót:** Nếu server Centrifugo phản hồi chậm hoặc bị quá tải mạng, các HTTP request từ Spring API Server sẽ bị treo hoặc xếp hàng dài. Việc này gây tắc nghẽn các reactor thread của ứng dụng chính và có thể kéo sập API Server. Đồng thời, chỉ một gián đoạn mạng rất nhỏ cũng làm thất bại hoàn toàn việc gửi tin nhắn realtime do thiếu retry policy.
*   **Giải pháp:**
    *   Cấu hình `HttpClient` cho `WebClient` với connection timeout ngắn (~1s) và read timeout (~2s).
    *   Sử dụng cơ chế Retry có lũy tiến thời gian (exponential backoff) hoặc tích hợp Circuit Breaker (như Resilience4j) để ngắt kết nối tới Centrifugo ngay khi hệ thống này không phản hồi nhằm bảo vệ tài nguyên API Server.

#### 4. [Vấn đề 12 cũ] Bảo mật: Thiếu Refresh Token và Cơ chế thu hồi quyền (Token Revocation)
*   **Đánh giá Kiến trúc:** Lỗ hổng **Bảo mật nghiêm trọng**. Hệ thống chat xử lý thông tin cá nhân của người dùng. Việc sử dụng JWT đơn hạn dài mà không có cơ chế thu hồi (revocation) hay Refresh Token khiến quản trị viên không thể block người dùng lập tức khi có sự cố lộ token, mất thiết bị hoặc tài khoản bị khóa. Người dùng bấm "Đăng xuất" nhưng token cũ vẫn có thể dùng để đọc trộm tin nhắn từ API bên ngoài.
*   **Hiện trạng:** Hệ thống xác thực dùng JWT đơn giản (`AppJwtService.java`).
*   **Thiếu sót:**
    *   Nếu thời gian sống (TTL) của JWT quá ngắn, người dùng sẽ liên tục bị văng ra ngoài. Nếu TTL quá dài, khi xảy ra sự cố lộ token hoặc Admin khóa tài khoản user đó, hệ thống không có cách nào chặn token (vì JWT là vô trạng thái - stateless).
    *   Khi người dùng bấm "Đăng xuất", token trên máy của họ bị xóa nhưng về bản chất token đó vẫn còn hiệu lực đối với Server nếu kẻ xấu bắt được.
*   **Giải pháp:**
    *   Xây dựng cơ chế **Access Token (sống ngắn hạn ~15 phút)** và **Refresh Token (sống dài hạn ~30 ngày)**.
    *   Lưu trữ (hoặc đánh dấu) Refresh Token hợp lệ trên Database/Redis. Khi người dùng đăng xuất, đổi mật khẩu hoặc bị khóa nick, ta chỉ cần xóa bỏ Refresh Token đó. Token ngắn hạn sẽ tự hết hạn và không thể làm mới được nữa.

---

### NHÓM P1: ƯU TIÊN CAO (HIGH) - Trải nghiệm Core & Hiệu năng hệ thống

#### 5. [Vấn đề 10 cũ] Chức năng Tìm kiếm gây "Sập" Database (Full Table Scan)
*   **Đánh giá Kiến trúc:** Rủi ro **sập DB hiệu năng**. Tìm kiếm tin nhắn là tính năng cơ bản. Câu lệnh `LIKE %keyword%` không thể sử dụng chỉ mục B-tree thông thường của Postgres, dẫn đến việc quét toàn bộ bảng tin nhắn (Sequential Scan). Khi số lượng tin nhắn tăng lên hàng triệu, một vài user cùng gõ tìm kiếm sẽ đẩy CPU của database lên 100%, gây nghẽn toàn bộ hệ thống.
*   **Hiện trạng:** Trong `MessageSearchRepository.java`, truy vấn tìm kiếm dùng toán tử `LIKE %keyword%` kết hợp với 4 lệnh `JOIN` (conversations, users...) và 1 truy vấn con `EXISTS`.
*   **Thiếu sót:** PostgreSQL không thể dùng Index thông thường (B-Tree) cho câu lệnh `LIKE` chứa `%` ở đầu. Hệ quả là DB sẽ phải quét toàn bộ bảng tin nhắn (Sequential Scan). Khi hệ thống đạt hàng chục triệu tin nhắn, mỗi lượt tìm kiếm sẽ tốn nhiều giây và ngốn 100% CPU của DB, cực kỳ dễ bị tấn công DoS.
*   **Giải pháp:**
    *   *Tối thiểu:* Cấu hình **GIN Index** với **pg_trgm** (Trigram) hoặc **tsvector** (Full-Text Search) trong Postgres cho cột `text`.
    *   *Chuyên nghiệp (Long-term):* Đồng bộ dữ liệu tin nhắn qua **Elasticsearch** / **Meilisearch** để xử lý tìm kiếm văn bản toàn văn, giải phóng tải cho DB chính.

#### 6. [Vấn đề 5 cũ] Lỗi phân trang Cursor (Cursor Pagination Flaw)
*   **Đánh giá Kiến trúc:** Lỗi **Trải nghiệm người dùng nghiêm trọng**. Phân trang tin nhắn là xương sống của màn hình chat. Khi forward hàng loạt hoặc trong giờ cao điểm, việc nhiều tin nhắn có cùng timestamp mili-giây sẽ làm trôi tin nhắn hoặc lặp tin nhắn khi người dùng cuộn xem lịch sử. Người dùng sẽ thấy giao diện hiển thị sai lệch nội dung chat.
*   **Hiện trạng:** Hệ thống lấy lịch sử tin nhắn bằng cách query `createdAt < before` (với `before` là epoch milli).
*   **Thiếu sót:** Nếu có nhiều tin nhắn được sinh ra trong cùng một mili-giây (thường gặp khi forward nhiều tin nhắn cùng lúc, hoặc hệ thống tải cao), việc phân trang bằng timestamp sẽ bị lặp lại hoặc bỏ sót tin nhắn.
*   **Giải pháp:**
    *   Chuyển sang dùng Keys Pagination với tuple: `(created_at, id) < (cursor_timestamp, cursor_id)`.
    *   Hoặc đơn giản nhất là áp dụng **Giải pháp số 1 (dùng ULID/Snowflake)** ở nhóm P0, sau đó chỉ cần phân trang theo chính Message ID: `WHERE id < cursor_id ORDER BY id DESC`, vì bản thân ID đã mang tính thứ tự thời gian.

#### 7. [Vấn đề 7 cũ] Kiến trúc Upload File gây "Nghẽn cổ chai" (Storage Bottleneck)
*   **Đánh giá Kiến trúc:** Rủi ro **hao phí tài nguyên & OOM**. Việc bắt API Server làm proxy trung chuyển file làm tăng gấp đôi băng thông mạng của server và ngốn lượng lớn RAM JVM để lưu buffer byte array của file (đặc biệt là video). Nó hạn chế khả năng scale-up của backend và làm tăng chi phí hạ tầng không cần thiết.
*   **Hiện trạng:** Trong `AttachmentService`, hệ thống bắt client upload file (ảnh/video) lên API Server (Spring Boot) dưới dạng `MultipartFile`, sau đó Spring Boot đọc byte array (`file.getBytes()`) rồi mới đẩy sang MinIO/S3.
*   **Thiếu sót:**
    *   *Tốn RAM và CPU:* Xử lý các file lớn (như video) trực tiếp trên memory của JVM rất dễ gây lỗi `OutOfMemoryError` (OOM) và làm tăng chu kỳ dọn rác (GC Pauses) làm treo server.
    *   *Tốn băng thông:* Băng thông mạng bị nhân đôi (Client -> Backend -> MinIO).
*   **Giải pháp:** Dùng cơ chế **Pre-signed URL** của S3. Client gọi API xin một URL upload tạm thời từ server. Sau đó, Client upload file **trực tiếp** thẳng lên MinIO/S3. Tải trọng mạng và RAM của Backend sẽ được giải phóng hoàn toàn.

#### 8. [Vấn đề 11 cũ] Kiến trúc Frontend thiếu cơ chế Offline-First (Local Cache)
*   **Đánh giá Kiến trúc:** Trải nghiệm người dùng trên Mobile. Với app chat di động, kết nối mạng chập chờn là bình thường. Việc không có local cache (SQLite/Isar/Hive) bắt app luôn phải fetch từ API làm giao diện bị giật lag, tốn dữ liệu mạng di động và không thể mở lịch sử xem lại khi mất mạng. Việc tái cấu trúc Flutter sang Offline-First càng làm muộn thì chi phí sửa đổi code Flutter càng lớn.
*   **Hiện trạng:** Toàn bộ mã nguồn `chat_repository.dart` của Flutter đang gọi trực tiếp REST API và lưu trạng thái trên RAM (Riverpod). Không sử dụng cơ sở dữ liệu cục bộ nào.
*   **Thiếu sót:**
    *   Đây là lỗi thiết kế nghiêm trọng đối với Mobile Chat App. Nếu người dùng mở app lúc rớt mạng, họ sẽ nhận được một màn hình trắng hoặc báo lỗi thay vì xem được lịch sử trò chuyện.
    *   Trải nghiệm giật lag do mỗi lần cuộn trang / mở lại app đều phải tải lại dữ liệu từ đầu.
*   **Giải pháp:**
    *   Xây dựng kiến trúc **Offline-First**: Áp dụng Local Database ở Client (ví dụ: **Isar**, **Drift / SQLite**, hoặc **Hive**).
    *   Giao diện UI sẽ luôn đọc từ Local Database (Single Source of Truth). Luồng gọi API (và Centrifugo Realtime) chỉ đóng vai trò đồng bộ ngầm dữ liệu từ Server về Local Database.

#### 9. [Vấn đề 15 cũ] Hệ thống hoàn toàn thiếu cơ chế Rate Limiting chống Spam tin nhắn và DoS
*   **Đánh giá Kiến trúc:** Bảo vệ tài nguyên hệ thống. Thiếu Rate Limit khiến hacker dễ dàng viết script tự động gửi tin nhắn rác hoặc spam upload tệp làm tràn ổ cứng lưu trữ S3/MinIO, hoặc spam tìm kiếm làm nghẽn DB.
*   **Hiện trạng:** Các API quan trọng như gửi tin nhắn (DM, Room), tải file (`AttachmentController`), tìm kiếm... chưa áp dụng bất kỳ bộ lọc giới hạn tần suất (Rate Limiter) nào.
*   **Thiếu sót:** Người dùng xấu có thể viết script gửi hàng vạn tin nhắn mỗi giây, spam upload file dung lượng lớn để gây cạn kiệt dung lượng lưu trữ S3/MinIO, hoặc spam gọi API Search (đang bị full table scan) làm quá tải CPU của database.
*   **Giải pháp:** Tích hợp các thư viện Rate Limiting ở tầng ứng dụng như **Bucket4j** (Spring Boot) để giới hạn số lượt request/phút trên từng User ID/IP cho các endpoint nhạy cảm, hoặc cấu hình Rate Limit ở tầng Gateway/Reverse Proxy (Nginx, Kong).

---

### NHÓM P2: ƯU TIÊN TRUNG BÌNH (MEDIUM) - Tính nhất quán & Tối ưu thiết kế

#### 10. [Vấn đề 1 cũ] Vấn đề "Dual Write" (Ghi kép) khi gửi tin nhắn
*   **Đánh giá Kiến trúc:** Đảm bảo **Tính nhất quán dữ liệu**. Lỗi ghi kép xảy ra khi lưu DB thành công nhưng Centrifugo bị lỗi hoặc ngược lại, dẫn đến tình trạng tin nhắn đã lưu vào DB nhưng các client online tại thời điểm đó không nhận được realtime (phải reload lại app). Đây là bài toán kinh điển trong microservices.
*   **Hiện trạng:** Trong `RoomService.sendMessage` và các service tương tự, hệ thống đang lưu tin nhắn vào Database (PostgreSQL qua JPA), sau đó gọi `centrifugo.publish(...)` để đẩy realtime.
*   **Thiếu sót:** Nếu bước lưu DB thành công nhưng gọi Centrifugo thất bại (do network, Centrifugo down), người dùng khác sẽ không nhận được tin nhắn realtime (cho đến khi họ tự reload). Ngược lại, nếu dùng transaction, việc gọi external API trong transaction sẽ giữ connection DB quá lâu.
*   **Giải pháp:**
    *   **Sử dụng Transactional Outbox Pattern:** Lưu sự kiện (event) cần đẩy vào một bảng `outbox` trong cùng transaction với việc lưu tin nhắn. Sau đó có một worker (hoặc dùng Debezium CDC) đọc bảng outbox và đẩy lên Centrifugo.
    *   Hoặc đơn giản hơn: Tận dụng cơ chế History & Recovery của Centrifugo kết hợp với việc retry đẩy message ở background nếu lỗi.

#### 11. [Vấn đề 16 cũ] Nguy cơ mất đồng bộ quyền hạn và trạng thái nhóm do đẩy Event Realtime lỏng lẻo
*   **Đánh giá Kiến trúc:** Tương tự như vấn đề Dual Write của tin nhắn nhưng áp dụng cho cấu hình nhóm (Room). Nếu event cập nhật quyền/kick thành viên đẩy lên Centrifugo thất bại, client sẽ không biết mình đã bị kick hoặc được thăng quyền, dẫn đến xung đột logic ở giao diện.
*   **Hiện trạng:** Khi Admin thêm/xóa thành viên hay thay đổi vai trò trong `RoomService.java`, hệ thống thay đổi dữ liệu trong DB rồi gọi Centrifugo qua hàm publish fire-and-forget `publishFireAndForget(...)` mà không kiểm soát tính bền vững.
*   **Thiếu sót:** Nếu kết nối tới Centrifugo bị lỗi tại thời điểm đó, client sẽ không nhận được event cập nhật giao diện (ví dụ người dùng bị kick vẫn gửi được tin nhắn hoặc người dùng được add không thấy nhóm xuất hiện) cho đến khi họ tự reload lại ứng dụng.
*   **Giải pháp:** Đưa các sự kiện thay đổi trạng thái hội thoại (Room joined, kicked, role changed) vào bảng `outbox` tương tự như tin nhắn thông thường để đảm bảo tính nhất quán cuối cùng (Eventual Consistency) của hệ thống.

#### 12. [Vấn đề 2 cũ] Thiết kế Cơ sở dữ liệu (Database Design) - Bảng Messages quá "mập" (Fat Entity)
*   **Đánh giá Kiến trúc:** Tối ưu hóa schema DB. Việc lưu quá nhiều cột nullable đặc thù cho từng loại tin nhắn khiến bảng `messages` bị phình to (bloated) và làm giảm hiệu quả cache của DBMS. Nên cấu trúc lại sớm bằng JSONB hoặc bảng quan hệ 1-1 trước khi cấu trúc bảng này trở nên quá phức tạp để thay đổi.
*   **Hiện trạng:** `MessageEntity` chứa mọi field cho mọi loại tin nhắn: `attachment_url`, `attachment_mime`, `sticker_id`, `contact_username`, `link_title`, `appointment_id`, v.v.
*   **Thiếu sót:** Thiết kế này vi phạm chuẩn hóa (Normalization). Khi số lượng tin nhắn lên tới hàng chục triệu, bảng `messages` sẽ phình to rất nhanh, phần lớn các column này sẽ mang giá trị `NULL` (ví dụ tin nhắn text thì không có attachment). Quá nhiều cột cũng làm giảm hiệu suất caching của database.
*   **Giải pháp:**
    *   **Dùng kiểu dữ liệu JSONB của PostgreSQL:** Gom tất cả các trường metadata đặc thù của từng loại tin nhắn (sticker, link_preview, attachment, contact) vào một cột `metadata` (kiểu JSONB).
    *   **Hoặc tách bảng:** Bảng chính `messages` chỉ giữ các thông tin cốt lõi (ID, sender_id, conversation_id, content_type, created_at). Các thông tin khác tách ra các bảng con như `message_attachments`, `message_link_previews` nối bằng quan hệ 1-1.

#### 13. [Vấn đề 8 cũ] Lỗi đồng bộ thời gian (Clock Drift) và "Hardcode" logic
*   **Đánh giá Kiến trúc:** Khi scale hệ thống lên nhiều node backend, clock drift giữa các server là điều không tránh khỏi. Tuy nhiên, nếu đã áp dụng **Giải pháp dùng ULID/Snowflake (Vấn đề 3 - P0)**, phần lớn rủi ro sai thứ tự do clock drift sẽ được kiểm soát vì ID được sinh ra mang tính đơn điệu tăng dần hoặc dựa trên DB timestamp tập trung. Việc gỡ bỏ hardcode cấu hình giúp hệ thống linh hoạt hơn.
*   **Hiện trạng:** Thời gian tạo tin nhắn dùng `Instant.now()` trên JVM của Java Server. Đồng thời, các giới hạn như số lượng member (`MAX_MEMBERS_TOTAL = 100`) bị gán cứng (hardcode) trong code.
*   **Thiếu sót:** Khi hệ thống chạy trên nhiều máy chủ (Horizontal Scaling), hiện tượng lệch thời gian (Clock Drift) giữa các máy chủ sẽ làm cho tin nhắn gửi sau nhưng lại có timestamp sớm hơn tin nhắn trước. Việc này làm phá vỡ phân trang và thứ tự tin nhắn.
*   **Giải pháp:**
    *   *Giải quyết Clock Drift:* Để Database tự gán thời gian (VD: `DEFAULT NOW()` trong Postgres) hoặc quay lại **Giải pháp số 1 (ULID/Snowflake ID)** để đảm bảo tính tăng dần (monotonic) bất chấp clock drift.
    *   Đưa các limit cấu hình ra file `application.yml` hoặc database để hỗ trợ các gói (tiers) người dùng khác nhau trong tương lai.

#### 14. [Vấn đề 4 cũ] Xử lý bất đồng bộ (Async Processing) thiếu an toàn
*   **Đánh giá Kiến trúc:** Độ tin cậy của các tác vụ chạy ngầm. Sử dụng `@Async` trong bộ nhớ của JVM rất dễ bị mất task nếu server crash hoặc restart (điều xảy ra thường xuyên khi deploy phiên bản mới). Mặc dù vậy, với các tính năng không quá chí mạng như Link Preview hay tạo thumbnail, việc mất mát đôi khi có thể chấp nhận được ở giai đoạn đầu, nên xếp ở mức độ Trung bình.
*   **Hiện trạng:** Tính năng lấy Link Preview (Feature 017) đang được gọi bất đồng bộ (`linkPreviewService.fetchAndPersist`) ngay trên memory của application.
*   **Thiếu sót:** Nếu server bị crash hoặc restart ngay sau khi user gửi tin, tiến trình fetch Link Preview trên memory sẽ chết và tin nhắn đó sẽ vĩnh viễn không có link preview.
*   **Giải pháp:**
    *   Đưa các task bất đồng bộ (như fetch link preview, resize ảnh, push notification) vào một **Message Queue** chuyên dụng (ví dụ: RabbitMQ, Kafka, hoặc Redis Queue/BullMQ).
    *   Các worker sẽ consume từ queue và xử lý, đảm bảo cơ chế retry nếu thất bại.

---

### NHÓM P3: THẤP (LOW) - Tối ưu hóa lâu dài & Quy mô lớn

#### 15. [Vấn đề 9 cũ] Rò rỉ tài nguyên rác (Orphaned Data / Storage Leaks)
*   **Đánh giá Kiến trúc:** Tối ưu hóa chi phí lưu trữ. Khi user xóa tin nhắn (Soft Delete), file đính kèm trên S3/MinIO vẫn tồn tại. Việc này tích tụ dữ liệu rác gây tốn dung lượng ổ đĩa. Tuy nhiên, nó không ảnh hưởng ngay lập tức đến tính năng hay tốc độ của hệ thống, có thể giải quyết sau bằng các cronjob chạy ngầm định kỳ.
*   **Hiện trạng:** Dự án có dùng Soft Delete (`deleted_at`, `recalled_at`) cho tin nhắn. Tuy nhiên, khi một tin nhắn chứa file đính kèm nặng (ví dụ video 100MB) bị xóa, hệ thống không hề gọi API để xóa file đó khỏi MinIO/S3.
*   **Thiếu sót:** Chi phí lưu trữ (Storage cost) sẽ tăng liên tục một cách lãng phí với các file "rác" không bao giờ được truy cập tới.
*   **Giải pháp:** Viết một tiến trình chạy ngầm (CronJob hoặc Quartz Scheduler) quét các tin nhắn đã bị soft-delete qua 30 ngày. Tiến trình này sẽ gửi lệnh xóa object trên MinIO và xóa cứng (hard-delete) dòng dữ liệu trong DB.

#### 16. [Vấn đề 17 cũ] Hiệu năng dài hạn khi dữ liệu phình to (Database Bloat & RAM Exhaustion)
*   **Đánh giá Kiến trúc:** Tối ưu hóa Big Data. Khi số lượng tin nhắn đạt hàng trăm triệu, dung lượng index B-Tree vượt quá RAM vật lý làm tốc độ đọc ghi đĩa chậm đi rõ rệt. Tuy nhiên, vấn đề này chỉ xảy ra sau một thời gian dài hoạt động thực tế. Giải pháp phân vùng bảng (Table Partitioning) hoặc lưu trữ phân tầng có thể triển khai dần khi dữ liệu bắt đầu đạt mốc chục triệu dòng.
*   **Hiện trạng:** Toàn bộ dữ liệu tin nhắn (kèm theo các metadata nặng về ảnh, video, contact card) từ lúc khởi tạo đến nay đều được lưu giữ vĩnh viễn trên một bảng `messages` duy nhất của PostgreSQL.
*   **Thiếu sót:**
    *   *Nghẽn RAM/Disk I/O:* Khi hệ thống tích lũy hàng trăm triệu tin nhắn, kích thước bảng và các chỉ mục B-Tree sẽ vượt quá dung lượng bộ nhớ RAM khả dụng (`shared_buffers`) của database server. Các thao tác chèn (insert) và truy vấn phân trang sẽ liên tục kích hoạt đọc/ghi đĩa vật lý, làm tốc độ phản hồi giảm đi rõ rệt.
    *   *Quá tải Autovacuum:* PostgreSQL sử dụng cơ chế MVCC. Các thao tác cập nhật (như recall, edit) hoặc soft-delete tạo ra lượng lớn các dead tuples, buộc tiến trình Autovacuum phải chạy liên tục trên bảng khổng lồ này, làm cạn kiệt tài nguyên CPU của DB Server.
    *   *Rủi ro Sao lưu/Phục hồi (MTTR):* Thời gian sao lưu (Backup) và phục hồi thảm họa (Disaster Recovery) sẽ kéo dài từ nhiều giờ đến nhiều ngày khi dung lượng dữ liệu quá lớn, làm tăng thời gian ngừng hoạt động hệ thống (downtime).
    *   *Lãng phí chi phí:* 90% truy vấn của người dùng chỉ tập trung vào tin nhắn mới (trong vòng 15-30 ngày gần nhất). Việc lưu trữ các tin nhắn từ nhiều năm trước trên ổ đĩa SSD tốc độ cao (Hot Storage) là rất lãng phí.
*   **Giải pháp:**
    *   **Table Partitioning (Phân vùng dữ liệu):** Thực hiện phân vùng bảng `messages` (ví dụ theo tháng hoặc theo quý). Khi đó, các câu lệnh truy vấn tin nhắn mới chỉ cần làm việc trên các phân vùng gần nhất có kích thước nhỏ, tăng tốc độ truy cập và tối ưu index.
    *   **Lưu trữ phân tầng (Hot/Cold Data Tiering):** Định kỳ (ví dụ qua CronJob/Worker) chuyển các tin nhắn cũ hơn 1 năm sang lưu trữ lạnh (Cold Storage) như các NoSQL Database giá rẻ (DynamoDB, Cassandra) hoặc xuất ra file định dạng tối ưu (như Apache Parquet) lưu trữ trên S3/MinIO và xóa khỏi PostgreSQL chính. Khi người dùng cuộn xem lại lịch sử cổ, một service chuyên biệt sẽ chịu trách nhiệm đọc dữ liệu từ Cold Storage này.

#### 17. [Vấn đề 6 cũ] Kiến trúc cho tương lai: Database cho Messages
*   **Đánh giá Kiến trúc:** Định hướng công nghệ dài hạn. Mặc dù JPA/RDBMS có overhead lớn, Postgres vẫn là lựa chọn cực kỳ tốt cho giai đoạn đầu nhờ tính toàn vẹn dữ liệu (ACID) cao. Việc chuyển dịch sang các cơ sở dữ liệu NoSQL chuyên dụng cho chat (Cassandra/ScyllaDB) là định hướng dài hạn khi quy mô tải của hệ thống vượt ngưỡng đáp ứng của RDBMS đơn lẻ.
*   **Hiện trạng:** Dùng RDBMS (Postgres + Hibernate) để lưu Message.
*   **Thiếu sót:** Hibernate/JPA có overhead lớn khi parse entity. Ứng dụng chat điển hình có tỉ lệ read/write rất cao và dữ liệu tin nhắn không thay đổi nhiều (immutable nature). Càng về sau DB quan hệ sẽ càng phình to, khó scale-out.
*   **Giải pháp (Long-term):**
    *   Khi scale lớn, nên cân nhắc tách service quản lý tin nhắn (Message Service) sang dùng **NoSQL** tối ưu cho Time-Series hoặc Document (như ScyllaDB, Cassandra, MongoDB, DynamoDB).
    *   Nếu vẫn giữ Postgres, hãy chuyển từ JPA sang **Spring Data JDBC** hoặc **jOOQ** đối với các hàm insert/select messages liên tục để giảm tải CPU overhead của ORM, kết hợp với Table Partitioning trong Postgres (chia bảng messages theo tháng hoặc năm).
