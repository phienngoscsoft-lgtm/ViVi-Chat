package com.example.chat.chat.gif;

import java.util.List;

/**
 * DTO cho tab GIF (kho GIF ngoài — KLIPY).
 *
 * <p>Client chỉ nhận {@code slug} + ảnh xem trước; URL file gốc trên CDN của
 * KLIPY KHÔNG lộ ra ngoài đường gửi. Khi người dùng chọn một GIF, client gửi
 * lại {@code slug} và backend tự hỏi KLIPY lấy URL thật rồi tải về — không bao
 * giờ tải từ URL do client cung cấp (chống SSRF).
 */
public class GifDtos {

    /**
     * Một GIF trong lưới chọn.
     *
     * @param slug          định danh bền của GIF ở KLIPY; client gửi lại khi chọn.
     * @param title         mô tả ngắn, dùng làm nhãn trợ năng.
     * @param previewUrl    URL bản nhẹ để render lưới (không phải bản sẽ gửi).
     * @param previewWidth  chiều rộng pixel của bản xem trước.
     * @param previewHeight chiều cao pixel của bản xem trước.
     */
    public record GifItem(
            String slug,
            String title,
            String previewUrl,
            int previewWidth,
            int previewHeight) {}

    /**
     * Một trang kết quả. {@code hasNext} do KLIPY trả, client dùng để biết còn
     * trang sau mà nạp thêm khi cuộn tới đáy.
     */
    public record GifPage(List<GifItem> items, int page, boolean hasNext) {}

    private GifDtos() {}
}
