package com.example.chat.auth.twofactor;

import java.io.ByteArrayOutputStream;

/**
 * Mã hoá Base32 theo RFC 4648 (không đệm '=') — định dạng secret mà mọi app
 * Authenticator đọc được. Tự viết vì chỉ cần đúng chừng này, không đáng thêm thư viện.
 */
final class Base32 {

    private static final String ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    private static final int BITS_PER_CHAR = 5;
    private static final int BITS_PER_BYTE = 8;
    private static final int CHAR_MASK = 0x1F;

    private Base32() {}

    static String encode(byte[] data) {
        var out = new StringBuilder((data.length * BITS_PER_BYTE + BITS_PER_CHAR - 1) / BITS_PER_CHAR);
        int buffer = 0;
        int bitsInBuffer = 0;
        for (byte b : data) {
            buffer = (buffer << BITS_PER_BYTE) | (b & 0xFF);
            bitsInBuffer += BITS_PER_BYTE;
            while (bitsInBuffer >= BITS_PER_CHAR) {
                bitsInBuffer -= BITS_PER_CHAR;
                out.append(ALPHABET.charAt((buffer >> bitsInBuffer) & CHAR_MASK));
            }
        }
        if (bitsInBuffer > 0) {
            out.append(ALPHABET.charAt((buffer << (BITS_PER_CHAR - bitsInBuffer)) & CHAR_MASK));
        }
        return out.toString();
    }

    /** Bỏ qua khoảng trắng, '=' và không phân biệt hoa thường. */
    static byte[] decode(String text) {
        var out = new ByteArrayOutputStream();
        int buffer = 0;
        int bitsInBuffer = 0;
        for (char c : text.toUpperCase().toCharArray()) {
            if (c == '=' || Character.isWhitespace(c)) {
                continue;
            }
            int value = ALPHABET.indexOf(c);
            if (value < 0) {
                throw new IllegalArgumentException("Ký tự Base32 không hợp lệ: " + c);
            }
            buffer = (buffer << BITS_PER_CHAR) | value;
            bitsInBuffer += BITS_PER_CHAR;
            if (bitsInBuffer >= BITS_PER_BYTE) {
                bitsInBuffer -= BITS_PER_BYTE;
                out.write((buffer >> bitsInBuffer) & 0xFF);
            }
        }
        return out.toByteArray();
    }
}
