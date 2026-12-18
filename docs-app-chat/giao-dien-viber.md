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
| Bong bóng | bo góc ~15px, rộng tối đa ~360px, đệm ~10px; giờ ~11px xám ở góc dưới phải, nằm trong bong bóng |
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

## Còn thiếu

- **Tin thoại:** trong các cuộc trò chuyện đã mở không có tin thoại. Tạm làm theo mô tả cũ: nút phát, dải sóng âm
  bấm vào để tua, chỉnh tốc độ x1 / x1.5 / x2. Trang trợ giúp không nói về dải sóng âm và tốc độ.
- **Video:** chưa tìm được cuộc trò chuyện có video để xem trình phát của Viber.
- **Hiệu ứng khi thả cảm xúc:** không có nguồn nào mô tả. Muốn xem tận mắt thì phải thả thật vào một tin, ví dụ
  trong "My Notes" của chính mình.
- **Thanh chọn cảm xúc khi rê chuột:** công cụ quan sát không rê chuột được; số đo giữ theo lần đo trước.
- **Trang trợ giúp:** chưa đọc toàn văn bài nào (trang chặn đọc tự động). Chỗ nào ghi "chưa rõ" là không tìm được nguồn.
- **Chế độ tối:** chưa đo, vì phải đổi cài đặt của Viber.
