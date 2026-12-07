package com.example.chat.common;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.Random;
import java.util.zip.CRC32;

/** Ảnh dựng tay cho test — những dạng ảnh mà thư viện đồ hoạ không chịu sinh ra. */
public final class TestImages {

    private TestImages() {}

    /**
     * PNG chỉ gồm chữ ký + IHDR + IEND: header khai kích thước nhưng không có điểm ảnh
     * nào. Code chỉ đọc header thì thấy đúng kích thước; code giải mã thật thì ném lỗi
     * thiếu dữ liệu — nhờ đó test phân biệt được hai cách mà không cần bung ảnh khổng lồ.
     */
    public static byte[] pngHeaderOnly(int width, int height) {
        try {
            var out = new ByteArrayOutputStream();
            out.write(new byte[]{(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'});
            var ihdr = ByteBuffer.allocate(13)
                    .putInt(width).putInt(height)
                    .put((byte) 8).put((byte) 2).put((byte) 0).put((byte) 0).put((byte) 0)
                    .array();
            writeChunk(out, "IHDR", ihdr);
            writeChunk(out, "IEND", new byte[0]);
            return out.toByteArray();
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    /** Ảnh một màu, mã hoá theo {@code format} ("png" / "jpg") bằng ImageIO. */
    public static byte[] solid(int width, int height, Color color, String format) {
        int type = "png".equals(format) ? BufferedImage.TYPE_INT_ARGB : BufferedImage.TYPE_INT_RGB;
        var image = new BufferedImage(width, height, type);
        var g = image.createGraphics();
        try {
            g.setColor(color);
            g.fillRect(0, 0, width, height);
        } finally {
            g.dispose();
        }
        return encode(image, format);
    }

    /** PNG nền trong suốt, giữa có một ô đặc — mô phỏng sticker đã tách nền. */
    public static byte[] transparentPng(int width, int height) {
        var image = new BufferedImage(width, height, BufferedImage.TYPE_INT_ARGB);
        var g = image.createGraphics();
        try {
            g.setColor(Color.RED);
            g.fillRect(width / 4, height / 4, width / 2, height / 2);
        } finally {
            g.dispose();
        }
        return encode(image, "png");
    }

    /**
     * PNG nhiễu ngẫu nhiên có kênh alpha: gần như không nén được, nên ở 512×512 nặng
     * khoảng 1MB — dùng để kiểm nhánh "vượt trần dung lượng thì tự thu nhỏ".
     */
    public static byte[] noisyTransparentPng(int width, int height, long seed) {
        var random = new Random(seed);
        var image = new BufferedImage(width, height, BufferedImage.TYPE_INT_ARGB);
        for (int y = 0; y < height; y++) {
            for (int x = 0; x < width; x++) {
                image.setRGB(x, y, random.nextInt());
            }
        }
        return encode(image, "png");
    }

    /**
     * JPEG {@code width}×{@code height} có thêm đoạn APP1 Exif khai hướng xoay
     * {@code orientation} (6 = xoay 90° theo chiều kim đồng hồ, như ảnh chụp dọc trên
     * điện thoại). ImageIO không ghi được EXIF nên phải chèn tay ngay sau APP0.
     */
    public static byte[] jpegWithExifOrientation(int width, int height, int orientation) {
        byte[] jpeg = solid(width, height, Color.BLUE, "jpg");
        int app0Length = ((jpeg[4] & 0xff) << 8) | (jpeg[5] & 0xff);
        int insertAt = 4 + app0Length;
        byte[] tiff = ByteBuffer.allocate(26)
                .put(new byte[]{'M', 'M', 0, 42}).putInt(8)          // header big-endian, IFD0 ở offset 8
                .putShort((short) 1)                                    // 1 entry
                .putShort((short) 0x0112).putShort((short) 3).putInt(1) // Orientation, SHORT, count 1
                .putShort((short) orientation).putShort((short) 0)      // giá trị + đệm
                .putInt(0)                                              // không có IFD kế
                .array();
        byte[] exifHeader = {'E', 'x', 'i', 'f', 0, 0};
        int segmentLength = 2 + exifHeader.length + tiff.length;
        var out = new ByteArrayOutputStream();
        out.write(jpeg, 0, insertAt);
        out.write(0xFF);
        out.write(0xE1);
        out.write((segmentLength >> 8) & 0xff);
        out.write(segmentLength & 0xff);
        out.writeBytes(exifHeader);
        out.writeBytes(tiff);
        out.write(jpeg, insertAt, jpeg.length - insertAt);
        return out.toByteArray();
    }

    private static byte[] encode(BufferedImage image, String format) {
        try {
            var out = new ByteArrayOutputStream();
            if (!ImageIO.write(image, format, out)) {
                throw new IllegalStateException("Không có bộ ghi cho " + format);
            }
            return out.toByteArray();
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    private static void writeChunk(ByteArrayOutputStream out, String type, byte[] data) throws IOException {
        byte[] typeBytes = type.getBytes(StandardCharsets.US_ASCII);
        out.write(ByteBuffer.allocate(4).putInt(data.length).array());
        out.write(typeBytes);
        out.write(data);
        var crc = new CRC32();
        crc.update(typeBytes);
        crc.update(data);
        out.write(ByteBuffer.allocate(4).putInt((int) crc.getValue()).array());
    }
}
