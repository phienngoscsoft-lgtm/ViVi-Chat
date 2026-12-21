# Giao diện Viber: số đo tham khảo cho ViVi Chat

Thu thập ngày 18/12/2026. Mục đích: lấy cách bố trí và cảm giác dùng của Viber cho giao diện ViVi Chat
(`chat_frontend/`). Không chép logo, tên, biểu tượng hay hoạ tiết nền của Viber.

## Nguồn

- Trang trợ giúp chính thức "Chat knowledge base":
  https://help.viber.com/hc/en-us/articles/9423180947869-Chat-knowledge-base (đọc được đầy đủ).
- Brand Center của Viber (https://www.viber.com/media-kit/), biết qua kết quả tìm kiếm. Mở trực tiếp thì
  trang chuyển hướng sang chỗ khác. Brand Book 4.0 (PDF) đã bị gỡ (lỗi 404).
- Viber bản desktop 29.9 đã cài trên máy này (`/Applications/Viber.app`). Đã chụp và đo trực tiếp,
  xem mục "Đo trên Viber desktop". Ảnh chụp đã xoá sau khi đo.
- Mô tả giao diện (QML) nằm trong gói cài Viber 29.9 trên máy này: số đo, màu, thứ tự mục, thời lượng hiệu ứng.
  Chỉ đọc, ghi lại bằng lời — xem mục "Đặc tả chi tiết từng phần".
- Toàn văn các bài trợ giúp help.viber.com (đọc qua API công khai của trung tâm trợ giúp) cho phím tắt, thư
  mục, menu, cài đặt.

## Màu

| Màu | Mã | Ghi chú |
|---|---|---|
| Tím chính | `#7360F2` (RGB 115, 96, 242) | Màu chính hiện nay theo Brand Center |
| Tím cũ | `#665CAC` / `#655CAC` | Bản 2018 và bảng màu cho doanh nghiệp. Không dùng |

- Bảng màu đầy đủ có 9 màu: 3 sắc tím và 5 màu nhấn. Chưa đọc được mã từng màu.
- Quy tắc của Viber: mỗi bố cục chỉ dùng **một** màu nhấn. Màu nhấn chỉ dùng cho các nhãn trạng thái
  (cam = AI nghi lỗi), còn lại là tím và xám.

## Bố cục bản desktop

- **Cột trái, danh sách cuộc trò chuyện**
  - Ô tìm kiếm ở trên cùng. Kết quả chia hai thẻ: cuộc trò chuyện và tin nhắn.
  - Mục yêu thích (tối đa 7) ghim trên danh sách thường.
  - Có tuỳ chọn xếp cuộc trò chuyện chưa đọc lên đầu.
  - Mỗi dòng hiện một đoạn ngắn của tin cuối. Di chuột vào thì xem được cả tin.
  - Chuột phải vào một dòng: đánh dấu chưa đọc, tắt thông báo, xếp vào thư mục, yêu thích.
  - Cuộc trò chuyện chưa đọc có dấu hiệu riêng.
- **Khung giữa, cuộc trò chuyện**
  - Tên ở đầu khung, có nút **Info**.
  - Tin ghim nằm ngay dưới đầu khung.
  - Ô gõ ở dưới cùng, có nút micro để gửi tin thoại.
- **Màn Info, mở từ nút Info** (trên desktop là cột phải)
  - Ảnh, đường dẫn và file đã gửi.
  - Tắt thông báo, nền riêng cho từng cuộc trò chuyện, dịch tự động, thêm vào yêu thích, người tham gia.

## Thành phần tin nhắn

| Thành phần | Cách hoạt động |
|---|---|
| Trả lời | Tin gốc được trích ở trên tin trả lời. Bấm vào phần trích thì nhảy về tin gốc |
| Ghim tin | Mỗi lúc ghim được một tin, tin ghim nằm ở đầu khung. Bấm vào thì nhảy tới tin đó |
| Thả cảm xúc | Biểu tượng trái tim cạnh tin. Rê chuột vào để chọn cảm xúc khác (cười, ngạc nhiên, buồn, giận) |
| Trạng thái tin | Hiện cạnh giờ gửi: đang gửi, đã gửi, đã nhận, đã xem |
| Đang gõ | "Draft" trong danh sách khi mình gõ dở. "Typing…" khi người kia đang gõ |
| Sửa tin | Sau khi sửa, dưới tin hiện chữ "Edited" |
| Tin thoại | Nút phát, dải sóng âm bấm vào để tua, chỉnh tốc độ x1 / x1.5 / x2 (trên điện thoại) |
| Menu chuột phải | Trả lời, Chép, Chuyển tiếp, Sửa, Chọn nhiều, Dịch, Ghim, Xoá |
| Định dạng chữ | `_nghiêng_`, `*đậm*`, `~gạch~`, ```` ```đơn cách``` ```` |
| Biểu tượng cạnh tên | Bot, Đã xác minh |

## Đo trên Viber desktop 29.9 (máy Mac, chế độ sáng)

Đo ngày 18/12/2026 từ các ảnh chụp cửa sổ 1512 × 949 pt. Màu lấy bằng cách đo điểm ảnh, ảnh JPEG nên
có thể lệch vài đơn vị. Kích thước tính theo px CSS, sai số khoảng ±2 px. Ảnh chụp không lưu vào dự án.

### Khung tổng

```
┌──────────── thanh trên cùng 40px: ‹ ›                         [Viber Out] [ChatGPT] ⚙ ──┐
│ cột trái 300px          │ đầu khung chat 70px: ảnh 48 · tên · "Active"    🔍 👤+ 📞 🎥 ⓘ │
│ - băng tím (cập nhật)   │──────────────────────────────────────────────────────────────│
│ - ảnh mình ▾ · tìm kiếm │  nền #F3F2F0 có hoạ tiết mờ                                   │
│ - nút thư mục · +       │  bong bóng nhận (trắng) ở bên trái, ♡ và ↪ nằm ngoài bong bóng │
│ "Chats" ···             │              ( Today )  ← nhãn ngày ở giữa                    │
│ (All)(Unread)(Thư mục)+ │                                                              │
│ danh sách, dòng 73px    │  [✦ Suggest Replies]  ← nút nổi trên ô gõ                     │
│                         │ ＋ ☺ ⏱  Type a message…                               (🎤)  │
└─────────────────────────┴──────────────────────────────────────── ô gõ 52px ──────────┘
```

### Màu đo được

| Chỗ | Mã |
|---|---|
| Tím chính: băng cập nhật, nút micro, nút thư mục đang chọn, dấu đã xem ✓✓ | `#735FF2` (khớp Brand Center) |
| Nền cột trái, thanh trên, đầu khung chat, ô gõ, bong bóng nhận | `#FFFFFF` |
| Nền khung chat (có hoạ tiết vẽ nét mờ) | `#F3F2F0` |
| Ô tìm kiếm, nút tròn phụ, chip chưa chọn | `#F6F6F6` |
| Chip đang chọn: nền tím rất nhạt, viền tím 1px | nền `#F1EFFC`, viền `#735FF2` |
| Dòng đang chọn trong danh sách (xanh nhạt, không phải tím) | `#ECF4FF` |
| Khối xem trước đường dẫn trong bong bóng | `#F6F6F7` |
| Nhãn ngày "Today": nền xám, chữ trắng | `#BAB8BB` |
| Chấm đang hoạt động trên ảnh đại diện | `#29C957`, viền trắng |
| Nút "Viber Out" (màu nhấn duy nhất) | `#51AAAB` |
| Chữ đường dẫn: tím, gạch chân | khoảng `#735FF2` |
| Chữ chính / chữ phụ (xem trước, giờ, "Active") | gần đen / xám vừa. Chữ quá mảnh, đo điểm ảnh không chính xác, phải chỉnh bằng mắt |

### Kích thước và hình dạng

| Thành phần | Số đo |
|---|---|
| Cột trái | rộng ~300px, có đường kẻ mảnh ngăn với khung chat |
| Thanh trên cùng | cao ~40px: nút lùi/tiến bên trái, nút dạng viên thuốc bên phải |
| Ô tìm kiếm | cao ~28px, bo tròn hết, có kính lúp, chữ gợi ý xám |
| Chip lọc (All, Unread, thư mục) | cao ~28px, bo tròn hết, chữ ~13px; cuối hàng có nút + |
| Dòng trong danh sách | cao ~73px. Ảnh tròn 48px. Tên đậm ~14px; giờ ~11px xám ở góc phải; xem trước tối đa 2 dòng xám ~13px, cắt bằng "…" |
| Dòng đang chọn | nền xanh nhạt, bo góc ~10px, thụt vào ~4px mỗi bên (không tràn sát mép) |
| Dấu hiệu trên dòng | ✓✓ tím (đã xem), loa gạch (tắt thông báo), ghim, dấu tích xanh (đã xác minh), "Tên: " in đậm trước tin trong nhóm |
| Đầu khung chat | cao ~70px: ảnh 48px, tên ~16px, trạng thái ~12px xám; bên phải 5 biểu tượng nét mảnh xám ~22px |
| Bong bóng | bo góc ~15px (chuẩn: 16), rộng tối đa ~360px (chuẩn: 60% khung tin), đệm ~10px; giờ ~11px xám ở góc dưới phải, nằm trong bong bóng |
| Nút cạnh bong bóng | ♡ (thả cảm xúc) và ↪ (chuyển tiếp): tròn viền mảnh ~24px, nằm ngoài, bên phải bong bóng |
| Nhãn ngày | viên thuốc nhỏ ở giữa, cao ~18px, chữ ~11px |
| Nút nổi trên ô gõ | viên thuốc trắng có bóng mờ, chữ ~12px, biểu tượng tím, kèm phím tắt |
| Ô gõ | cao ~52px, nền trắng; trái có 3–4 biểu tượng nét mảnh (+, nhãn dán, hẹn giờ); phải có nút tròn tím ~35px |
| Phông chữ | phông hệ thống của Mac (San Francisco) |

### Cảm giác chung

- Phẳng, rất ít đường kẻ: các vùng tách nhau bằng nền trắng và nền xám ấm, không dùng khung.
- Tím chỉ dùng cho điểm nhấn: nút chính, chip đang chọn, dấu đã xem, đường dẫn. Mảng lớn đều trắng hoặc xám.
- Mọi nút phụ đều tròn hoặc hình viên thuốc, không có nút góc vuông.
- Biểu tượng nét mảnh, màu xám.

### Bong bóng gửi đi và nhận về

| | Gửi đi (của mình) | Nhận về |
|---|---|---|
| Vị trí | sát phải | sát trái |
| Nền | tím đặc `#735FF2` | trắng `#FFFFFF` |
| Chữ | trắng | gần đen |
| Giờ | trắng mờ, góc dưới phải | xám, góc dưới phải |
| Dấu đã xem ✓✓ | xanh trời nhạt khoảng `#69A7F5`, sau giờ | không có |
| Nút ♡ | nằm bên **trái** bong bóng | nằm bên **phải** bong bóng |

- Các tin liền nhau của cùng một người nằm sát nhau, cách khoảng 6px. Không lặp tên hay ảnh đại diện.
- Đã có người thả cảm xúc: cạnh ♡ hiện thêm biểu tượng cảm xúc (tim tím), cả hai nằm chung trong một
  viên thuốc trắng nhỏ.
- Rê chuột lên tin: hiện thanh chọn cảm xúc (tim tím, cười, ngạc nhiên, buồn, giận, thích, +). Thanh này
  là viên thuốc trắng có bóng mờ, nằm ngay trên tin.

### Tin trả lời có trích

- Phần trích nằm **trong** bong bóng, ở trên nội dung trả lời.
- Khối trích: nền đậm hơn nền bong bóng một bậc (trên bong bóng tím là `#6151CB`), bo góc ~6px, bên trái
  có vạch dọc trắng 2–3px.
- Trong khối trích: dòng 1 là tên người viết tin gốc ("You") in đậm; dòng 2 là nội dung tin gốc, một
  dòng, cắt bằng "…" nếu dài.
- Bấm vào khối trích thì nhảy về tin gốc (theo trang trợ giúp).

### Menu chuột phải trên một tin

- Hộp trắng, bo góc ~14px, bóng mờ lớn, rộng ~270px, mở ngay cạnh tin.
- Mỗi mục cao ~33px: biểu tượng đen nét đặc ~16px ở bên trái, chữ ~13px.
- Thứ tự mục: Trả lời, Sửa, Chép tin, Chọn, Dịch, Ghim, Chuyển tiếp, rồi một vạch ngăn, rồi các mục xoá.
- Mục xoá dùng chữ và biểu tượng màu đỏ khoảng `#E5394F`.

### Màn Info (cột phải)

- Mở bằng nút ⓘ trên đầu khung chat. Nút ⓘ chuyển sang màu tím khi màn đang mở.
- Cột rộng ~300px, đẩy khung chat hẹp lại chứ không đè lên. Góc trên phải có nút ✕.
- Trên cùng là ảnh đại diện lớn tràn hết bề ngang, cao ~245px. Tên viết chữ trắng đè lên góc dưới trái
  của ảnh; góc dưới phải có nút thêm người và nút ☆.
- Bên dưới là các dòng cao ~44px, cách nhau bằng vạch mảnh `#F3F4F7`:
  - nhãn xám ở bên trái;
  - số hoặc liên kết tím ("Show all", "Add") ở bên phải;
  - công tắc bật/tắt nhỏ, xám khi đang tắt.
- Các nhóm dòng cách nhau bằng dải xám nhạt `#F5F6FA` cao ~8px.
- Nhóm ảnh và file: một lưới ảnh nhỏ 2 hàng, cuộn ngang.
- Dòng nguy hiểm ("Block this contact") ở cuối, chữ đỏ.

### Dấu chưa đọc trong danh sách

- Cuộc trò chuyện có tin chưa đọc: giờ đổi sang màu tím; dưới giờ có vòng tròn số đếm ~18px.
  Vòng tròn màu tím nếu cuộc trò chuyện bật thông báo, xám `#C5C5C5` nếu đã tắt thông báo.
- Chip "Unread" có một chấm tím nhỏ ghi số, gắn ở góc trên phải của chip.

## Hành vi người dùng: Viber làm thế nào, ViVi Chat đang ra sao

Phần này đi theo những việc người dùng làm hằng ngày trong app chat. Mỗi dòng ghi cách Viber làm, cách ViVi Chat
đang làm, và chỗ khác nhau.

Ký hiệu nguồn:
- **[đo]**: tự xem trên Viber desktop 29.9 ngày 18/12/2026. Chỉ quan sát, không gửi tin, không thả cảm xúc.
- **[help]**: trang trợ giúp hoặc blog chính thức của Viber. help.viber.com chặn đọc tự động, nên nội dung lấy
  từ đoạn trích của kết quả tìm kiếm trỏ về đúng bài đó, chưa đọc toàn văn. Danh sách bài ở mục "Nguồn tra cứu hành vi".
- **[bên thứ 3]**: trang không phải của Viber.
- **ViVi**: đọc từ mã `chat_frontend/` và [huong-dan-su-dung.md](huong-dan-su-dung.md).

### 1. Xem ảnh

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Ảnh trong khung chat | Ảnh không có viền bong bóng, bo góc, giờ đè ở góc dưới phải ảnh. Dưới ảnh có nút "Remix image" (sửa ảnh bằng AI) **[đo]** | Ảnh trong bong bóng; nhiều ảnh liền nhau gom thành lưới (2 cột, 2×2, 3 cột, quá 9 ảnh hiện "+N") |
| Mở ảnh | Bấm ảnh → lớp phủ tối gần như đặc, phủ cả cửa sổ app, không mở cửa sổ mới **[đo]** | Trình xem toàn màn kiểu Zalo PC; trên máy tính mở cửa sổ riêng |
| Thanh trên của trình xem | Trái: ảnh đại diện + tên người gửi. Giữa: 6 nút biểu tượng ♡ (thả cảm xúc), chia sẻ, tải về, sao chép, xoá, "···". Phải: chữ "Close" **[đo]** | Tên người gửi ở đầu, thanh nút riêng |
| Chuyển ảnh | Mũi tên ‹ › ở mép trái/phải; phím mũi tên. Đi qua **mọi** ảnh của cuộc trò chuyện, không chỉ cụm đang xem **[đo]** | Vuốt hoặc bấm trái/phải trong bộ ảnh |
| Thông tin ở đáy | Trái: bộ đếm "333/334". Giữa: chú thích ảnh (nếu có), số cảm xúc ("1 Reaction"), giờ gửi **[đo]** | Đáy: ảnh đại diện, tên, giờ |
| Phóng to | Nút "− 🔍 +" nhỏ ngay trên mép ảnh **[đo]** | Có phóng to |
| Dải ảnh nhỏ | **Không có** dải ảnh nhỏ bên cạnh **[đo]** | Có cột ảnh nhỏ bên phải, chia theo ngày |
| Đóng | Esc hoặc "Close" **[đo]** | Esc / nút đóng |
| Hạn tải | Ảnh không mở trong 14 ngày thì không tải được nữa (máy chủ không giữ) **[help]** | Máy chủ giữ theo chính sách lưu trữ riêng |

Khác nhau chính: Viber gọn hơn (không dải ảnh nhỏ, mọi thứ nằm ở hai thanh trên và dưới) và luôn mở trong cửa sổ
đang dùng. Muốn giống Viber thì bỏ dải ảnh nhỏ và đưa thả cảm xúc lên thanh trên.

### 2. Xem video

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Trong khung chat | Video đã tải về **tự phát lặp, tắt tiếng** ngay trong khung chat; có cài đặt tắt tự phát (cả desktop: "Videos play automatically") **[help]** | Ảnh khung đầu + nút ▶, không tự phát |
| Bấm vào | Mở trình xem toàn màn. Chi tiết nút, tốc độ phát, xem trong cửa sổ nhỏ: **chưa rõ** (chưa tìm được video để xem) | Trình phát toàn màn (play, tua, toàn màn hình); máy tính mở cửa sổ riêng |
| Tin video quay nhanh | Chỉ trên điện thoại: giữ nút để quay, thả để gửi, tối đa 20 giây, camera trước, không xem lại trước khi gửi; vuốt nút micro để đổi sang chế độ video **[help]** | Không có |
| Giới hạn | Video ~200 MB / 10 phút **[bên thứ 3]** | Nén video trước khi gửi, tối đa 10 tệp mỗi lần |

### 3. Gửi ảnh, video, tệp

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Nút trên ô gõ (desktop) | 5 nút nét mảnh: **+** (mở thẳng hộp chọn tệp của hệ thống), danh thiếp, bình chọn, cảm xúc/nhãn dán/GIF, hẹn giờ tự huỷ **[đo]** | Nút ảnh, đính kèm, cảm xúc, micro, "Tùy chọn khác" (thoại, vị trí, danh thiếp, nhắc hẹn, bình chọn), thanh định dạng Aa |
| Chất lượng ảnh | 3 mức: nén (~180 KB), tốt (~250 KB), rất tốt (~650 KB) **[help]** | Chuẩn bị ảnh trước khi gửi, không cho chọn mức |
| Kéo thả (desktop) | Hỏi "Original size" (giữ nguyên) hay "Instant delivery" (nén theo cài đặt) **[help]** | Kéo thả được, không hỏi |
| Danh thiếp | Hộp giữa màn hình: ô tìm, mục "Recents" và "Contacts", mỗi dòng có nút chọn tròn, nút "Send" ở đáy **[đo]** | Có, chọn người theo chữ cái, có ô tìm |

### 4. Thả cảm xúc

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Nút | ♡ nét mảnh nằm **ngoài** bong bóng, bên phải tin nhận và bên trái tin gửi. Bấm một lần = thả tim **[đo][help]** | 👍 nhỏ dán nửa trong nửa ngoài góc dưới bong bóng (kiểu Messenger); nút 👍 gửi nhanh ở ô gõ |
| Chọn cảm xúc khác | Desktop: rê chuột lên ♡. Điện thoại: giữ ♡. Bộ gốc 5 cảm xúc (tim, cười, ngạc nhiên, buồn, giận); từ 2025 chọn được emoji bất kỳ (chắc chắn có ở Cộng đồng) **[help]** | 6 emoji kiểu Zalo 👍 ❤️ 😆 😮 😢 😠; desktop rê chuột, điện thoại giữ tin để mở lớp phủ (cảm xúc + lưới hành động) |
| Sau khi có người thả | ♡ và emoji đã thả nằm chung trong một viên thuốc trắng nhỏ cạnh bong bóng; **số đếm nằm dưới** viên thuốc **[đo]** | Cụm emoji (tối đa 3 loại) + tổng số, dán ở mép dưới bong bóng |
| Xem ai đã thả | Giữ tin / chuột phải → **Info**: ai đã xem, giờ xem, ai thả gì. Danh sách chi tiết chỉ giữ 14 ngày, sau đó còn số đếm **[help]**. Bấm vào số đếm không mở gì **[đo]** | Bảng danh sách người thả |
| **Hiệu ứng khi thả** | Không tìm thấy nguồn nào nói có hiệu ứng khi thả **[help]**. Chưa thử vì thử là phải thả thật vào tin của người khác | **Có**: pháo hoa (vòng sóng, tia toả, emoji bay lên) tại nút vừa bấm, tôn trọng cài đặt "giảm chuyển động" |
| Khi không thả được | Cuộc trò chuyện đang bật tin tự huỷ **[help]** | — |

Gợi ý: ViVi Chat đang có hiệu ứng mạnh hơn Viber. Giữ hiệu ứng pháo hoa là quyết định riêng, không vướng gì khi
chuyển bố cục.

### 5. Hiệu ứng toàn màn hình theo từ khoá

- Viber có "Hidden Gems": tin có cụm như "Happy Birthday", "Congratulations" thì cụm đó đổi màu tím, và **cả hai
  bên** thấy hiệu ứng toàn màn hình (bóng bay, pháo giấy). Trước khi gửi bấm ✕ cạnh cụm đó để bỏ; desktop có mục
  "Remove animation". Việc nhận ra từ khoá chạy trên máy. Có cả loại từ khoá của nhãn hàng (quảng cáo) **[help]**.
- ViVi Chat: chưa có. Nếu làm thì là **tính năng mới**, không phải đổi giao diện. Có thể dùng từ khoá tiếng Việt
  ("Chúc mừng sinh nhật", "Chúc mừng năm mới").

### 6. Emoji, nhãn dán, GIF

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Bảng chọn | Hộp nổi ~330 × 560 px ngay trên nút, bo góc, có bóng. 3 thẻ ở **đáy**: Emoji, GIF, Nhãn dán. Mỗi thẻ có ô tìm ở trên **[đo]** | Bảng chung các thẻ Emoji / Sticker / GIF + "Gần đây"; điện thoại gõ `@GIF` để tìm GIF ngay trên ô gõ |
| Emoji | Ô tìm, hàng biểu tượng nhóm, mục "Recents", lưới 8 cột **[đo]** | Có lưới và mục gần đây |
| Nhãn dán | Ô tìm, hàng gói nhãn dán, lưới 6 cột, nút cài đặt **[đo]**. Một số gói có chuyển động hoặc âm thanh; bấm vào nhãn dán trong khung chat để phát lại. Tự làm nhãn dán từ ảnh (1–24 cái mỗi gói) **[help]** | Có nhãn dán và nhãn dán cá nhân |
| GIF | Ô tìm của một nhà cung cấp GIF **[đo]** | Có, khi máy chủ đã cấu hình kho GIF |
| Tin chỉ có emoji | Chưa rõ có vẽ to hay không | Vẽ to |

### 7. Tin thoại

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Ghi trên điện thoại | Giữ micro để ghi, thả là gửi, trượt sang bên để huỷ, vuốt lên để khoá rảnh tay **[help]** | Bấm micro, rồi bấm "Gửi" hoặc "Hủy"; tối đa 120 giây; chấm đỏ nhấp nháy |
| Ghi trên desktop | Bấm micro, bấm ✓ để gửi hoặc nút huỷ **[help]**. Nút micro tròn tím ở góc phải ô gõ **[đo]** | Như trên |
| Nghe | Nút phát, dải sóng âm, tốc độ x1 / x1.5 / x2: theo mô tả cũ, chưa thấy tận mắt | Nút phát, tua; **không có** dải sóng âm, **không có** chỉnh tốc độ |
| Chuyển thành chữ | Gói trả phí, chỉ iOS **[help]** | Không có |

### 8. Thao tác trên một tin

| Việc | Viber | ViVi Chat hiện nay |
|---|---|---|
| Trả lời | Phần trích nằm trong bong bóng; bấm phần trích thì nhảy về tin gốc. Điện thoại: vuốt tin sang phải để trả lời **[help]** | Có trả lời, trích tin gốc |
| Chuyển tiếp | Nút ↪ ngay cạnh bong bóng **[đo]**; "My Notes" (ghi chú của mình) luôn đứng đầu danh sách người nhận **[help]** | Có, kèm lời nhắn; nhắc hẹn không chuyển được |
| **Sửa tin** | Sửa được mọi tin mình gửi, kể cả tin đã xem; dưới tin hiện chữ "Edited" **[help]** | **Chưa có** (chỉ có thu hồi) |
| Xoá | "Xoá với mọi người" để lại dòng "This message was deleted"; "Xoá với tôi" **[help]** | Thu hồi (cả hai phía), Xoá ở phía tôi |
| Chọn nhiều | Có (trợ giúp nói chỉ desktop, có bài nói ngược lại) **[help]** | Có: Copy / Chia sẻ / Thu hồi / Xóa |
| Ghim | Ghim một tin, thanh ghim nằm dưới đầu khung chat, có chữ "Pinned on 4/11/26" và nút bỏ ghim ở bên phải **[đo]** | Có, kèm "Danh sách ghim" |
| **Dịch** | Bản dịch hiện ngay dưới tin, chỉ mình thấy **[help]** | **Chưa có** |
| Đánh dấu tin quan trọng | Không có (gần nhất là chuyển vào "My Notes") | Có (mục ngôi sao) |

### 9. Tin tự huỷ và cuộc trò chuyện ẩn

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Tin tự huỷ | Nút hẹn giờ trên ô gõ (desktop). Chọn 10 giây / 1 phút / 1 giờ / 1 ngày, áp cho mọi người trong cuộc trò chuyện; đếm giờ từ lúc người nhận mở. Không trả lời, chép, chuyển tiếp hay thả cảm xúc được. Có người chụp màn hình thì báo cho cả hai bên (iPhone), chặn chụp (Android) **[help]** | **Chưa có** |
| Cuộc trò chuyện ẩn | Mã PIN 4 số dùng chung cho mọi cuộc trò chuyện ẩn; không có trên desktop **[help]** | Có, PIN 4 số, mở bằng cách gõ PIN vào ô tìm kiếm |

### 10. Nhắc tên, bình chọn

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Nhắc tên | `@` chọn người; `@all` báo cho cả nhóm **[help]** | `@` chọn thành viên |
| Tạo bình chọn | Bảng **trượt lên từ đáy khung chat** (không phải hộp thoại giữa màn hình): công tắc "Quiz mode", câu hỏi, các lựa chọn có tay kéo để đổi thứ tự, nút +, "Allow multiple answers", nút "Create" ở đáy **[đo]**. Tối đa 10 lựa chọn; tạo xong không thêm được **[help]** | Hộp thoại: câu hỏi, 2–10 phương án, "Chọn nhiều phương án" |
| Câu đố | Quiz mode: có một đáp án đúng, mỗi người trả lời một lần **[help]** | Không có |

### 11. Tìm lại nội dung

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Tìm trong cuộc trò chuyện | Cmd/Ctrl+F; mũi tên lên/xuống để nhảy giữa các kết quả **[help]** | Có, lọc theo người gửi và khoảng ngày |
| Tìm toàn app | Ô tìm ở đầu danh sách, chia thẻ cuộc trò chuyện / tin nhắn **[help]** | Tìm cùng lúc liên hệ, tin nhắn, tệp; có lọc |
| Ảnh, đường dẫn, tệp đã gửi | Màn Info: dòng "Media" có 2 hàng ảnh nhỏ cuộn ngang + "Show all"; các dòng "GIFs", "Links", "Files" chỉ ghi số đếm ở bên phải **[đo]**. "Show all" mở lưới 2 cột ảnh vuông ngay trong cột phải, có nút ‹ quay lại, không chia theo ngày **[đo]** | Panel thông tin có các mục Ảnh/Video, File, Link; "Xem tất cả" mở Kho lưu trữ, lọc theo người gửi và ngày |
| Nhảy về tin từ thư viện | Chuột phải → "Show in conversation" (desktop) **[help]** | Có nhảy tới tin (từ tìm kiếm, từ thanh ghim) |

### 12. Biết tin mới và trạng thái

| | Viber | ViVi Chat hiện nay |
|---|---|---|
| Đã xem | ✓✓ thường = đã tới máy; ✓✓ tím = đã xem. Ai tắt "đã xem" của mình thì cũng không thấy "đã xem" của người khác **[help]** | Có "ai đã xem" trong Xem chi tiết |
| Đang gõ | "Typing…"; tin gõ dở hiện "Draft" trong danh sách **[help]** | "đang soạn tin…"; có lưu bản nháp |
| Tắt thông báo | 1 giờ / 8 giờ / 24 giờ / luôn tắt **[help]**; cuộc trò chuyện đã tắt có loa gạch cạnh tên **[đo]** | 1 / 4 / 8 giờ, đến 8:00 sáng, đến khi mở lại |
| Tóm tắt tin chưa đọc | Nhóm có tóm tắt tin chưa đọc bằng AI **[help]** | Không có |
| Nút xuống cuối | Chưa rõ | Có, kèm số tin chưa đọc màu đỏ |
| Gợi ý trả lời | Nút nổi "Suggest Replies" và "Polish message" (sửa câu bằng AI) trên ô gõ **[đo]** | Không có |

### 13. Nền và giao diện

- Viber: chủ đề chat đổi được cả **nền và màu bong bóng**, dùng chung hoặc riêng từng cuộc trò chuyện; có sáng / tối /
  theo hệ thống, mỗi thiết bị đặt riêng **[help]**. Nền mặc định có hoạ tiết vẽ nét mờ **[đo]** (không chép).
- ViVi Chat: đổi được hình nền riêng từng cuộc trò chuyện (chưa có trên web); chỉ có giao diện sáng.

### 14. Gọi điện (tóm tắt)

- Viber: gọi nhóm tối đa 60 người, màn hiện 8 người, vuốt để xem thêm, chạm đúp một người để ghim. Desktop có
  chế độ lưới và chế độ người nói; giữ phím Space để tạm bật micro **[help]**.
- ViVi Chat: có gọi thoại/video, màn hình cuộc gọi riêng; chưa đối chiếu chi tiết.

### Tóm lại: những gì ViVi Chat chưa có so với Viber

Đây là **tính năng mới**, không phải đổi giao diện. Nên tách thành việc riêng nếu muốn làm:

| Tính năng | Ghi chú |
|---|---|
| Sửa tin đã gửi + nhãn "Đã sửa" | Cần cả backend (lưu lịch sử sửa, đẩy sự kiện realtime) |
| Tin tự huỷ | Cần backend (hẹn giờ xoá) và quy tắc riêng: không trả lời, không chuyển tiếp |
| Hiệu ứng toàn màn hình theo từ khoá | Chỉ frontend, nhận diện từ khoá ngay trên máy |
| Tự phát video trong khung chat (tắt tiếng, lặp) | Chỉ frontend; cần cài đặt bật/tắt vì tốn mạng |
| Chỉnh tốc độ và dải sóng âm cho tin thoại | Dải sóng âm cần tính sẵn lúc ghi hoặc lúc tải lên |
| Giữ micro để ghi, trượt để huỷ, vuốt lên để khoá (điện thoại) | Chỉ frontend |
| Chọn chất lượng ảnh, hỏi "giữ nguyên / nén" khi kéo thả | Chỉ frontend |
| Dịch tin, gợi ý trả lời, tóm tắt tin chưa đọc | Cần dịch vụ dịch hoặc AI; xem lại vấn đề lưu dữ liệu ở bản on-premise |
| Câu đố trong bình chọn | Cần backend |

Ngược lại, ViVi Chat có những thứ Viber không có và nên giữ: gom ảnh thành lưới, hiệu ứng pháo hoa khi thả cảm
xúc, đánh dấu tin quan trọng, nhắc hẹn, kho lưu trữ có lọc, thanh định dạng chữ.

### Nguồn tra cứu hành vi

Trang trợ giúp chính thức (đọc qua đoạn trích tìm kiếm):
- Chat knowledge base: https://help.viber.com/hc/en-us/articles/9423180947869-Chat-knowledge-base
- Groups knowledge base: https://help.viber.com/hc/en-us/articles/9303357265949-Groups-knowledge-base
- Cài đặt: https://help.viber.com/hc/en-us/articles/9732679198493-Rakuten-Viber-settings
- Cài đặt desktop: https://help.viber.com/hc/en-us/articles/9085121209117-Manage-your-desktop-settings
- Ảnh và bộ nhớ: https://help.viber.com/hc/en-us/articles/9754824415773-Manage-your-media-and-storage
- Phím tắt desktop: https://help.viber.com/hc/en-us/articles/8820723236253-Keyboard-shortcuts-for-Viber-on-desktop
- Nhãn dán: https://help.viber.com/hc/en-us/articles/9204828903837-Use-and-create-stickers-on-Viber
- Hidden Gems: https://help.viber.com/hc/en-us/articles/33920483753629-Animations-in-chats-Hidden-Gems
- Chủ đề chat: https://help.viber.com/hc/en-us/articles/30908630640029-Personalize-your-chat-theme
- Bảo vệ riêng tư (chụp màn hình): https://help.viber.com/hc/en-us/articles/9046626798237-Protecting-your-privacy-on-Viber
- Gọi nhóm: https://help.viber.com/hc/en-us/articles/9030608320413-Group-voice-and-video-calls-on-Rakuten-Viber
- Blog cảm xúc 2020: https://www.viber.com/en/blog/2020-09-30/perfectly-react-to-messages-and-everything-else-thats-new-on-viber/
- Blog 2025 (thả emoji bất kỳ): https://www.viber.com/en/blog/2025-02-17/whats-new-on-rakuten-viber/

## Đặc tả chi tiết từng phần (đọc từ gói cài Viber 29.9)

Thu thập ngày 21/12/2026. Gói cài Viber desktop trên máy này chứa mô tả giao diện (QML) dưới dạng dữ liệu
nén bên trong tệp chạy. Đọc mô tả đó (không chạy, không sửa gì) cho ra các số đo, màu, thứ tự và thời lượng
hiệu ứng chính xác hơn đo bằng mắt. Mục này chỉ ghi **sự thật về số đo và cách hoạt động** bằng lời của mình,
không chép mã hay tài nguyên của Viber. Thông tin chức năng bổ sung lấy từ trang trợ giúp (đọc toàn văn qua
API công khai của help.viber.com).

Khi số đo ở đây khác với mục "Đo trên Viber desktop" phía trên (đo bằng mắt), **lấy số ở mục này**.
Ví dụ: bong bóng không rộng tối đa 360px như đo bằng mắt mà rộng tối đa 60% bề ngang khung tin.

Mỗi phần có dòng **ViVi hiện tại** để thấy chỗ còn khác.

### 0. Quy chuẩn chung

| Nhóm | Giá trị |
|---|---|
| Chữ chính / phụ / mờ | `#323232` / `#7E7E7E` / `#AFAFAF` |
| Tím chính | `#7360F2` |
| Nền trắng / xám nhạt / hover / dòng đang chọn | `#FFFFFF` / `#F6F6F6` / `#F6F6F6` (chip hover `#EFEFEF`) / `#ECF5FF` |
| Đường kẻ mảnh | `#E4E9F2`, dày 1px |
| Đỏ / xanh lá | `#E32D42` / `#2AC75A` |
| Chip đang chọn | nền `#F1EFFE` |
| Kiểu chữ | tiêu đề lớn 24 đậm · tiêu đề khung chat 18 thường · tiêu đề phụ 16 đậm · tên/nhãn đậm 14 (DemiBold) · thân 14 · chú thích 12 · chú thích đậm 12 · giờ trong danh sách 10 |
| Bo góc | 4 · 8 · 12 · 14 (ảnh) · 16 (bong bóng) · 20 (menu) · 32 (viên thuốc) |
| Khoảng cách | bội số của 4: 2, 4, 8, 12, 16, 20, 24, 32… |
| Ảnh đại diện | 24 · 32 (trong khung tin, thành viên) · 48 (danh sách, đầu khung) · 100 |
| Phông | phông hệ thống |

**ViVi hiện tại:** chữ chính `#081C36`, chữ phụ `#7589A3` (xanh than kiểu Zalo, nhìn lạnh hơn Viber rõ rệt);
đường kẻ `#EBECF0`; hover `#F1F2F4`; đỏ `#FF424E`; phông Inter.

### 1. Cột trái và danh sách

**Hiển thị**
- Cột rộng cố định 300, kẻ mảnh bên phải. Từ trên xuống:
  1. hàng nút: ảnh mình ▾ (48×28, ảnh 24) · ô tìm (cao 28, bo 16, kính lúp 16) · nút soạn tin (nền xám, bút tím 16);
  2. hàng chat yêu thích (ảnh 32, tối đa 7, nút +);
  3. dòng "Chats" (14 đậm) cùng số chưa đọc, nút ··· bên phải;
  4. dải chip cao 49: chip cao 28, rộng tối thiểu 46, đệm ngang 16, bo 32, viền 1px, chữ 14; cách nhau 8;
  5. danh sách.
- Dòng chat cao 72 (ảnh 48 + đệm 12 trên dưới). Nền dòng thụt trái 4, phải 10, bo 12, **không có đường kẻ**
  giữa các dòng. Đệm trong 8, ảnh cách chữ 12.
- Tên 14 đậm `#323232`; tin cuối 14 thường `#7E7E7E`, tối đa 2 dòng, cao dòng 18; tên và tin cuối cách 2.
- Giờ 10px `#AFAFAF`, đổi tím khi có tin chưa đọc. Cuộc gọi nhỡ: chữ đỏ.
- Sau tên: dấu xác minh 16, rồi loa gạch 16 (tắt tiếng) hoặc mặt trăng (hoãn), cách nhau 4.
- Số chưa đọc: viên cao 20, bo tròn, chữ trắng 12. Tím; xám `#AFAFAF` khi tắt tiếng/hoãn; đỏ kèm dấu
  cảnh báo khi có tin gửi lỗi; khi "đánh dấu chưa đọc" thì không có số, chỉ có ngôi sao.
- Chấm đang hoạt động 12px, viền trắng 1px, cách góc ảnh 2.
- Đang gõ: chữ nghiêng "… đang gõ" với dấu chấm chạy 0→3 trong 1 giây. Nháp: biểu tượng nháp + "Draft:" màu
  đỏ + nội dung; chỉ hiện khi không có tin chưa đọc và dòng không đang mở.
- Danh sách trống: "No conversations"; thư mục Chưa đọc trống: "You're all caught up!".

**Tương tác**
- Nền dòng: thường trắng, rê chuột `#F6F6F6`, đang mở `#ECF5FF`.
- Rê chuột lên dòng 0,5 giây (trên desktop): hiện toàn văn tin cuối; kèm một thanh nút dọc rộng 32 ở mép trái
  dòng: Đánh dấu đọc/chưa đọc · Xoá · Tắt/bật tiếng (hiện mờ dần 100ms).
- Bấm trái mở chat. Không có xử lý nhấp đúp. Không di chuyển bằng phím mũi tên trong danh sách.
- Chuột phải trên dòng, theo thứ tự (mỗi mục có điều kiện hiện): Yêu thích → Info → (Kết thúc cuộc gọi) →
  Gọi / Viber Out / Gọi video → Xoá nội dung → Thông báo ▸ → Tắt tiếng → Hoãn 30 ngày → Rời và xoá / Xoá →
  Đánh dấu đã đọc/chưa đọc → Chuyển sang hộp thư doanh nghiệp → Thư mục ▸ (danh sách thư mục có ô tick, cuối là
  "Quản lý thư mục").
- Chuột phải trên chip thư mục: Thêm/bớt chat → Đổi tên → Quản lý thư mục → Đánh dấu tất cả đã đọc → Ẩn (chỉ
  chip Chưa đọc) → Xoá thư mục. Chip "All" luôn đứng đầu, không di chuyển; "Unread" không xoá/đổi tên được.
  Số trên chip là **số chat** có tin chưa đọc. Tối đa 5 thư mục tự tạo, tên 1–15 ký tự.
- Nút ···: Tin mới nhất trên cùng / Tin chưa đọc trên cùng → Hiện mục yêu thích → Đánh dấu tất cả đã đọc.
- Kéo một chat thả vào chip thư mục để thêm vào thư mục (All và Unread không nhận), rồi hiện toast
  "Đã cập nhật thư mục". Giữ vật đang kéo trên một dòng 2 giây thì mở chat đó.
- Tìm kiếm: khi bấm vào ô hiện "Chat gần đây / Tìm gần đây"; khi gõ (chờ 200ms) có 2 tab Chats / Messages,
  chấm xanh 5px báo tab kia có kết quả; kết quả chia nhóm thu gọn được. Esc xoá chữ rồi thoát.
- Desktop không ghim chat; "yêu thích" (tối đa 7) đóng vai trò đó.
- Hiệu ứng: sắp lại danh sách 220ms (chỉ ở tab Chưa đọc), cuộn dải chip 200ms.

**ViVi hiện tại:** dòng tên 15px, giờ 12px, nền dòng thụt 4/4 bo 10; có thanh điều hướng riêng (Tin đánh dấu,
Kho, Quản trị) thay cho hàng yêu thích; chip Ưu tiên/Khác/thẻ phân loại; chuột phải là menu riêng của ViVi;
chưa có thanh nút khi rê chuột, chưa có xem toàn văn tin cuối khi rê chuột, chưa có kéo chat vào chip.

### 2. Đầu khung chat, tìm trong chat, tin ghim

- Đầu khung cao 72, kẻ đáy 1px, đệm 16 ngang, 12 dọc, các phần tử cách 12. Ảnh 48.
- Tên 18 thường `#323232`, loa gạch 18 ngay sau tên nếu tắt tiếng. Chuột phải lên tên: Chép tên / Chép số.
- Dòng phụ 14: tin riêng hiện trạng thái hoạt động; nhóm hiện "N thành viên" màu tím, gạch chân khi rê, bấm mở
  danh sách thành viên. **Không** hiện "đang gõ" ở đầu khung.
- Nút phải: biểu tượng 24, không nền, xám `#7E7E7E` → tím khi rê/đang bật. Thứ tự: Tìm · Thêm người · Gọi ·
  Gọi video · Info. Info tô tím khi bảng đang mở.
- Tìm trong chat: thanh cao 52 trượt xuống dưới đầu khung (100ms); ô tìm bên trái; giữa là ‹ n/tổng ›
  ("/tổng" màu mờ); ✕ bên phải. Từ khớp tô nền vàng `#FFE891`, chữ `#101010`; kết quả đang chọn nền `#F3B166`.
- Tin ghim (1 tin mỗi chat): dải cao 52 dưới đầu khung, ảnh nhỏ 32 bo 4, một dòng nội dung + ngày giờ chú thích
  xám; nút bỏ ghim 24 bên phải (chỉ khi có quyền); bấm dải → nhảy tới tin và tô sáng.

**ViVi hiện tại:** cao 70, nút tròn có nền; thanh tìm và dải ghim theo kiểu riêng.

### 3. Khung tin

**Bố cục**
- Hàng tin rộng `min(bề ngang, 1000) − 32`, nằm giữa (cửa sổ rất rộng thì tin không dàn sát hai mép).
- Bong bóng chữ rộng tối đa 60% bề ngang đó. Ảnh/video/album: 50% + 60. Chiều cao ảnh tối đa 1,33 × bề ngang.
  Rộng tối thiểu: ảnh 160×120, tệp/bình chọn/danh thiếp 240, album 330.
- Khoảng cách: tin đầu cụm cách tin trên 12; tin liền nhau cùng người 4.
- Bo 16. **Tin đầu cụm có góc trên phía người gửi vuông** (trên-trái với tin đến, trên-phải với tin đi);
  các tin sau trong cụm bo đủ 4 góc. Viền 0,5px.
- Đệm trong tin chữ: ngang 12, dọc 8; chữ cách hàng giờ 4.
- Nhóm: ảnh 32 chỉ ở tin đầu cụm (tin sau vẫn chừa chỗ 32), cách bong bóng 4. Tên người gửi nằm trong bong
  bóng, 14 đậm, tím phụ; rê chuột gạch chân, bấm mở chat riêng.
- Giờ góc dưới-phải trong bong bóng, 12px màu mờ. Tin đã sửa: chữ "Edited" ngay trước giờ.
- Dấu trạng thái 16: đang gửi (đồng hồ, chỉ hiện nếu quá 1 giây) → đã gửi → đã nhận → đã xem, chuyển mờ 200ms.
- Trên ảnh: giờ nằm trong viên đen 40%, cách góc 6.
- Chuyển tiếp: biểu tượng 16 + chữ nghiêng "Forwarded: **Tên**", tên bấm được.
- Khối trích trong bong bóng: lề 8, nền đậm hơn bong bóng một bậc, bo 8, vạch dọc 3px; ảnh nhỏ 56 bo 4; tên đậm
  14, nội dung tối đa 3 dòng (ảnh 2, video 1).
- Tin chỉ có emoji: 30px; đúng 1 emoji: không bong bóng, cỡ ~58px.

**Đa phương tiện**
- Ảnh trong bong bóng cách viền 2, bo 14; góc phía người gửi ở tin đầu cụm vuông.
- Album: 2 cột (3 cột khi hơn 5 ảnh), khe 2; ô cuối phủ đen 70% với "+N".
- Tin thoại: nút phát tròn 36, dải sóng âm (vạch rộng 1,5, khe 1,5), ảnh người gửi 24 bên phải — khi đang phát
  thì thành nút tốc độ "x1.5"; có nút chuyển thành chữ; thời lượng 12px. Bấm vào sóng âm để tua.
- Tệp: rộng tối thiểu 240.

**Ngăn cách và cuộn**
- Nhãn ngày: viên cao 20, chữ đậm 12 trắng trên nền xám. Ngày **nổi** ở đầu khung chỉ hiện khi đang cuộn: hiện
  200ms, ngừng cuộn 0,5 giây thì ẩn trong 200ms.
- Vạch "New messages": dải cao 20, bo 4, rộng gần hết khung, nền xám, chữ trắng. Mở chat thì cuộn tới vạch này.
- Thông báo hệ thống: viên bo tròn, chữ trắng, rộng tối đa 345.
- Kéo lên đỉnh tự tải thêm.
- Nút cuộn xuống: viên tròn trắng có viền 1 và bóng, biểu tượng tím 24, cách phải 14 và dưới 8; số chưa đọc
  nằm trên đỉnh nút. Hiện khi cách đáy hơn 100px (hiện/ẩn 200ms). Bấm: nếu vừa nhảy từ trích dẫn thì quay lại
  tin trước đó, không thì về đáy.
- Bấm khối trích: cuộn tin gốc ra giữa và nháy sáng 1 giây.
- Phím: mũi tên cuộn 30px, PageUp/PageDown một trang, End về đáy.

**ViVi hiện tại:** bong bóng tối đa 360px cố định (Viber: 60% bề ngang, rộng hơn nhiều trên màn lớn); bo 15
đủ 4 góc; ảnh đại diện 28 cách 8; tên người gửi 13,5; giờ 11; nhãn ngày không nổi khi cuộn; nút cuộn xuống có
badge đỏ.

### 4. Rê chuột, cảm xúc, chuột phải, chọn nhiều

- Nút cạnh bong bóng **luôn hiện**, cách bong bóng 4, giữa theo chiều dọc: ♡ tròn 24 (chỉ khi mình chưa thả
  cảm xúc; thả xong thì thu lại trong 200ms) và ↪ chuyển tiếp (**không có ở tin chữ thường**).
- Rê chuột vào bong bóng: hàng giờ/trạng thái được **thay bằng nút Trả lời** 16.
- Bảng chọn cảm xúc: mở khi rê lên ♡ 150ms, đóng 150ms sau khi rời chuột hoặc khi cuộn. Nằm trên ♡ cách 4.
  Thứ tự: ❤️ · 😂 · 😮 · 😢 · 😡 · 👍 · + (mở bộ emoji bất kỳ). Mỗi ô 38×37, bình thường thu 0,8, rê vào phóng
  1,1. Nền trắng, bo 21, viền 1, có bóng. Mở/đóng bằng phóng + mờ 150ms. Bấm thẳng ♡ = thả tim.
- Cảm xúc đã có: viên cao 24 nằm dưới bong bóng, chồng lên mép dưới 5px; biểu tượng 16, cách 6, số đếm 12 xám.
  Bấm viên → bảng "Info" có tab Đã xem và tab từng cảm xúc.
- Hiệu ứng: cảm xúc mới hiện phóng 0→1 trong 200ms; cảm xúc của mình nảy 1,06 → 0,9 → 1; gỡ 120ms. Gửi tin
  không có hiệu ứng bong bóng, chỉ cuộn về đáy.
- Chuột phải trên tin, thứ tự (lọc theo điều kiện): Đặt nhắc → Trả lời → Trả lời riêng (nhóm) → Sửa → Chép ảnh /
  Chép / Chép chữ → Chép liên kết tin → Chọn → Dịch → Info → ChatGPT ▸ → Ghim → Gửi lại → Hiện trong Finder →
  Lưu thành → Tải xuống → Báo cáo → Chuyển tiếp → Xem trong cuộc trò chuyện; vạch ngăn; Xoá cho mình → Xoá cho
  mọi người.
- Không có xử lý nhấp đúp. Chữ trong tin bôi đen được; bôi đen → chuột phải có "Tìm trên web".
- Chọn nhiều: ô tick 20 cách mép trái 8, tin đến dịch sang phải tối đa 36 (250ms). Thanh dưới: "N đã chọn" ·
  Báo cáo · Xoá ▸ · Chép · Chuyển tiếp · ✕.

**ViVi hiện tại:** đã có ♡ luôn hiện và ↪ cho tin tệp; thanh công cụ khi rê nằm trên bong bóng (Viber thay
hàng giờ bằng nút Trả lời); bộ cảm xúc bắt đầu bằng ❤️ nhưng thứ tự/số lượng khác; cảm xúc hiển thị khác vị trí;
menu chuột phải theo thứ tự riêng.

### 5. Ô gõ

- Thanh nền trắng, kẻ trên 1px `#E4E9F2`. **Không có ô nhập bo tròn.** Đệm dọc 8, ngang 16; nhóm nút, ô chữ,
  nút gửi cách nhau 16; nút gửi bám đáy.
- Thanh thu gọn cao tối thiểu 52, ô chữ tối thiểu 31; ô chữ cao dần tới tối đa ½ chiều cao khung tin rồi cuộn.
- Chữ 14 `#323232`. Gợi ý `#AFAFAF`: "Type a message…", khi đang trả lời "Reply…".
- Nút trái (biểu tượng 24, cách 8, xám `#7E7E7E`, rê/bật thành tím), thứ tự:
  **+** (mở thẳng hộp chọn tệp, không có menu) · Chia sẻ danh bạ · Bình chọn (chỉ nhóm; chấm xanh khi có nháp) ·
  Nhãn dán/emoji · Hẹn giờ tự huỷ (khi bật thành vòng tím 28 ghi thời gian; chọn 10 giây / 1 phút / 1 giờ /
  1 tuần / Tắt).
- Nút phải tròn 36, nền tím, biểu tượng trắng 20: đang sửa → ✓; ô trống → micro; có chữ → gửi.
- Phía trên ô gõ xếp: gợi ý @ → dải "Sửa tin" → dải trả lời → xem trước liên kết, ngăn nhau bằng kẻ 1px.
  - Dải trả lời: vạch trái 3px, ảnh nhỏ 40 bo 4, tên 14 đậm, một dòng nội dung, ✕ 16 xám.
  - Dải sửa: cao 34, chữ "Edit message" xám, ✕ hoặc Esc để huỷ.
  - Gợi ý @: cao tối đa 170, dòng 38, ảnh 24; dòng đang chọn `#ECF5FF`; ↑/↓ chọn, Enter/Tab xác nhận, Esc đóng.
  - Xem trước liên kết: ảnh 36 bo 4, tiêu đề 14 đậm, tên miền 12 xám, ✕.
- Bảng emoji/GIF/nhãn dán: hộp nổi rộng 360, cao tối đa 600, bo 16, có mũi nhọn chỉ xuống nút; **tab ở đáy**
  (Emoji · GIF · Sticker, tab chọn có nền viên thuốc xám); nhớ tab dùng lần cuối; mở bằng phóng + mờ 150ms.
  Emoji: lưới 8 cột, ô tìm ở trên, nhóm "Gần đây" đứng đầu. GIF: 2 cột so le.
- Kéo tệp vào khung chat: phủ xám 60–70%, khung viền trắng đứt nét bo 10, chữ trắng 28. Với ảnh, lớp phủ chia
  đôi: "Thả để gửi ảnh gốc" / "Thả để gửi nhanh".
- Dán ảnh: mở màn xem trước phủ đen 90%, trượt lên 250ms, ô chú thích bo 24; Enter gửi, ←/→ chuyển ảnh, Esc đóng.
- Tin thoại: **bấm một lần** (không giữ); thanh nút mờ đi, khung ghi trượt vào 200ms: nút huỷ · chấm đỏ nhấp
  nháy · thời gian · ✓ gửi. Không có sóng âm khi ghi, không có khoá. Dưới 1 giây báo lỗi.
- Phím: Enter gửi; Shift+Enter hoặc ⌘+Enter xuống dòng; ↑ khi ô trống = sửa tin vừa gửi; Alt+↑/↓ chọn tin để
  trả lời; Esc lần lượt đóng: gợi ý @ → bảng emoji → hẹn giờ → bỏ trả lời → bỏ sửa → bỏ bôi đen → xoá chữ.
- Bôi đen chữ trong ô gõ → thanh định dạng nổi (bo 12): Đậm ⌘B, Nghiêng ⌘I, Gạch ⌘⇧X, Gạch chân ⌘U,
  Đơn cách ⌘⇧C, danh sách chấm, danh sách số.
- "Đang gõ" hiện ở góc dưới-trái khung tin, ngay trên ô gõ (cao 48).
- Nút nổi "Suggest Replies" (AI) cao 34, bo 16 ở góc dưới-trái khung tin — tính năng AI, ViVi không cần chép.

**ViVi hiện tại:** nút + mở menu nhiều mục; thứ tự nút khác (nhãn dán, ảnh, tệp, định dạng, ···); bảng emoji
tab ở trên; micro theo kiểu riêng; chưa có ↑ để sửa tin vừa gửi, chưa có chuỗi Esc như Viber.

### 6. Bảng Info

- Rộng 300, **trượt vào 400ms và đẩy** khung tin hẹp lại (cửa sổ hẹp thì thành hộp nổi). ✕ đè góc trên-phải ảnh.
  Esc đóng.
- Ảnh đầu cao 250, phủ kín; dải tối phía trên cao 62 (đen 25% → trong), phía dưới cao 134 (trong → đen 45%).
  Tên trắng 14 có bóng ở góc dưới-trái; nút trắng 20 góc dưới-phải (Sửa tên ở nhóm, Chia sẻ ở tin riêng,
  Yêu thích). Nhóm: rê vào ảnh phủ đen 70% + "Đổi ảnh nhóm".
- Dòng thường cao 48: nhãn trái màu mờ, số đếm phải màu chính, kẻ đáy 1px. Dòng công tắc: tiêu đề + mô tả +
  công tắc tím. Mục Media: "Xem tất cả" tím, lưới ô 54, 1–2 hàng.
- Thứ tự tin riêng: Media · Nhắc · GIF · Liên kết · Tệp · ─ · Thành viên ("Thêm" tím) · Thêm vào nhóm · Nhóm
  chung · Tắt tiếng · Tự dịch · Nền · ─ · Chặn / Báo cáo / Xoá cuộc trò chuyện (chữ đỏ).
- Thứ tự nhóm: Media · Nhắc · GIF · Liên kết · Tệp · ─ · Thành viên · Tắt tiếng nhóm · Dịch · Tóm tắt AI · Nền ·
  ─ · Hoãn 30 ngày · Rời và xoá / Rời im lặng (đỏ).
- Trang con: đầu trang cao 40 (‹ + tiêu đề giữa); trang Media là lưới 2 cột ô vuông.
- Thành viên: nhóm "Quản trị (n)" / "Thành viên (n)" + Thêm; dòng ảnh 32, tên 14 đậm, lần cuối hoạt động xám;
  rê chuột hiện nút gọi/nhắn 36, quản trị có thêm ✕ xoá; chuột phải: Thêm/bỏ quản trị, Xoá khỏi nhóm.

**ViVi hiện tại:** ảnh đầu 245 không có dải tối phía trên; dòng 44; đã có công tắc cho Tắt thông báo và Ghim;
thứ tự mục và tên mục theo nghiệp vụ ViVi (Bảng tin nhóm, Nhắc hẹn…); bảng mở không có hiệu ứng trượt.

### 7. Trình xem ảnh

- Phủ toàn cửa sổ, nền đen 95%; bấm vào nền hoặc Esc thì đóng (đang phóng to thì Esc thu về trước).
- Thanh trên cao 64: trái ảnh 32 + tên người gửi; giữa các nút cách nhau 32: Cảm xúc · Chuyển tiếp · Lưu thành ·
  Xoay · Xoá · Thêm (Info, Mở, Hiện trong Finder, Xem trong cuộc trò chuyện); phải chữ "Close".
- Mũi tên trái/phải và bộ đếm n/tổng tự ẩn sau 1 giây không động chuột (mờ 400ms).
- Chân cao 62: chú thích, số cảm xúc, giờ + ngày.
- Phóng to: hộp nút −/+ giữa phía trên; Ctrl+cuộn, nhấp đúp, ⌘+ / ⌘− / ⌘0. ←/→ chuyển ảnh, ⌘C chép ảnh.
- Video: thanh điều khiển 546×32 bo 8, tự ẩn sau 1,5 giây.
- Không có dải ảnh nhỏ.

**ViVi hiện tại:** đã có tiêu đề trái, chữ "Đóng" phải, dải ảnh nhỏ mặc định tắt; còn khác ở nền, chân trang,
nút tự ẩn và phóng to bằng nhấp đúp.

### 8. Menu, toast, thanh trên

- Menu nổi: nền trắng, bo 20, bóng vừa, đệm 8; mỗi mục đệm 12×8, biểu tượng 20, chữ 14; rê chuột nền bo 8;
  vạch ngăn 1px; hiện/ẩn mờ 200ms. Mục nguy hiểm: **chỉ biểu tượng đỏ**, chữ vẫn màu thường.
- Toast: viên thuốc nền xám đậm (`#323232`), chữ trắng 14, đệm 16×8, tối đa 2 dòng, nằm giữa đáy khung tin cách
  ô gõ 10; hiện 400ms, giữ 2 giây, ẩn 400ms. Toast có "Hoàn tác": giữ 5 giây, có ✕, vòng đếm ngược 24 và chữ
  "Undo" gạch chân.
- Thanh trên cửa sổ cao 40, kẻ đáy: trái ‹ | › (biểu tượng 20, rê nền xám); phải: nút Viber Out, nút ChatGPT,
  khoá, cài đặt — ViVi không có những tính năng này, chỉ cần nếu muốn giống khung.

**ViVi hiện tại:** menu bo 14, mục xoá đỏ cả chữ; toast ở giữa màn hình (theo quy ước dự án `AppToast`).

### 9. Phím tắt desktop

| Việc | Mac | Windows |
|---|---|---|
| Tìm | ⌘F | Ctrl+F |
| Soạn tin mới | ⌘N | Ctrl+N |
| Chat kế / trước | ⌃Tab / ⌃⇧Tab | Ctrl+Tab / Ctrl+Shift+Tab |
| Ẩn/hiện nhãn dán | ⌘S | Ctrl+S |
| Đậm / nghiêng / gạch chân | ⌘B / ⌘I / ⌘U | Ctrl+B / I / U |
| Gạch ngang / đơn cách | ⌘⇧X / ⌘⇧M | Ctrl+Shift+X / M |
| Đóng ô nhập, bảng, xem ảnh | Esc | Esc |
| Chép ảnh khi xem | ⌘C | Ctrl+C |
| Khoá màn hình | ⌘L | Ctrl+L |

(Trang trợ giúp ghi đơn cách là ⌘⇧M, mô tả giao diện ghi ⌘⇧C — chưa rõ bản nào đúng.)

### 10. ViVi còn khác Viber ở đâu — xếp theo mức dễ thấy

1. **Màu chữ:** đổi chữ chính/phụ/mờ sang `#323232` / `#7E7E7E` / `#AFAFAF`, kẻ `#E4E9F2`, hover `#F6F6F6`.
   Đây là khác biệt lớn nhất còn lại về cảm giác.
2. **Bong bóng:** rộng tối đa 60% khung tin; bo 16 với góc trên phía người gửi vuông ở tin đầu cụm; khoảng
   cách 4 / 12; ảnh đại diện 32 cách 4; tên người gửi 14 đậm; giờ 12; "Edited" trước giờ.
3. **Danh sách:** tên 14 đậm, giờ 10, nền dòng thụt 4/10 bo 12; thanh nút dọc khi rê chuột 0,5 giây.
4. **Rê chuột lên tin:** thay hàng giờ bằng nút Trả lời; bảng cảm xúc mở khi rê lên ♡; bộ ❤️😂😮😢😡👍+;
   cảm xúc hiển thị thành viên dưới bong bóng, chồng mép 5px.
5. **Ô gõ:** thứ tự nút + · danh bạ · bình chọn · nhãn dán · hẹn giờ; + mở thẳng chọn tệp; biểu tượng 24 xám;
   nút gửi/micro 36; bảng emoji tab ở đáy; ↑ để sửa tin vừa gửi; chuỗi Esc.
6. **Cuộn:** ngày nổi khi cuộn; vạch "Tin mới"; nút cuộn xuống badge tím, quay lại sau khi nhảy trích dẫn.
7. **Đầu khung:** cao 72, nút không nền; thanh tìm trong chat ‹ n/tổng › với tô vàng/cam.
8. **Bảng Info:** trượt 400ms; ảnh 250 có dải tối trên dưới; dòng 48; nhãn mờ + số đếm; thứ tự mục.
9. **Trình xem ảnh:** nền đen 95%, thanh trên 64 với nút ở giữa, nút tự ẩn, chân trang 62.
10. **Menu & toast:** menu bo 20, mục xoá chỉ đỏ biểu tượng; toast viên thuốc đáy khung tin (cần quyết định vì
    quy ước dự án đang là toast giữa màn hình).
11. **Phím tắt:** ⌘F, ⌘N, ⌃Tab, ⌘S.

## Còn thiếu

- **Mã màu một số chỗ:** màu riêng của bong bóng (nền khối trích, vạch trích, tím phụ của tên người gửi, nền nhãn
  ngày) nằm trong bảng màu đã biên dịch, chưa đọc được giá trị; tạm dùng số đo bằng mắt ở mục trên.
- **Thứ tự menu chuột phải trên tin:** lấy từ mô tả menu; điều kiện hiện từng mục có phần nằm trong mã C++ nên
  có thể lệch đôi chút với thực tế.
- **Chưa bấm thử trực tiếp trên Viber:** cửa sổ Viber nằm ở desktop khác với màn hình toàn màn hình đang dùng,
  nên chỉ chụp được ảnh, không rê chuột/bấm được. Hiệu ứng thực tế (độ nảy cảm xúc, trượt bảng) mới biết qua
  thời lượng ghi trong mô tả.
- **Chế độ tối:** chưa đo.
- **Ghép ảnh đại diện nhóm** (ảnh ghép từ thành viên) và định dạng giờ trong danh sách: do mã C++ dựng, không
  đọc được quy tắc.
