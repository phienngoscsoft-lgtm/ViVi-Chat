package com.example.chat.common;

import java.security.SecureRandom;
import java.util.UUID;

public final class UlidCreator {
    private static final String SYMBOLS = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
    private static final char[] ALPHABET = SYMBOLS.toCharArray();
    private static final SecureRandom RANDOM = new SecureRandom();

    private static final int ULID_LENGTH = 26;
    private static final int BITS_PER_CHAR = 5;
    /** Ký tự đầu chỉ mang 3 bit: 26 ký tự x 5 bit = 130 bit, mà ULID chỉ có 128. */
    private static final int MAX_FIRST_CHAR_VALUE = 7;

    private UlidCreator() {}

    /**
     * Generates a ULID (Universally Unique Lexicographically Sortable Identifier).
     * Format is 26 characters of Crockford's Base32.
     * The first 10 characters are timestamp-based (48 bits), the last 16 characters are random (80 bits).
     */
    public static String nextUlid() {
        return nextUlid(System.currentTimeMillis());
    }

    public static String nextUlid(long timestamp) {
        char[] buffer = new char[26];
        long tempTime = timestamp;
        
        // Time component (10 characters, most significant first)
        for (int i = 9; i >= 0; i--) {
            buffer[i] = ALPHABET[(int) (tempTime & 31)];
            tempTime >>>= 5;
        }
        
        // Random component (16 characters)
        for (int i = 10; i < 26; i++) {
            buffer[i] = ALPHABET[RANDOM.nextInt(32)];
        }
        
        return new String(buffer);
    }

    /**
     * Đổi ULID sang UUID mang đúng 128 bit đó — hai chiều, không mất thông tin.
     *
     * <p>Dùng khi một hệ thống bên ngoài chỉ nhận UUID (CallKit của iOS) mà vẫn phải
     * suy ngược được về id gốc.
     *
     * @throws IllegalArgumentException khi chuỗi không phải ULID hợp lệ
     */
    public static UUID toUuid(String ulid) {
        if (ulid == null || ulid.length() != ULID_LENGTH) {
            throw new IllegalArgumentException("ULID phải dài đúng " + ULID_LENGTH + " ký tự");
        }
        if (valueOf(ulid.charAt(0)) > MAX_FIRST_CHAR_VALUE) {
            throw new IllegalArgumentException("ULID vượt quá 128 bit");
        }
        long mostSignificantBits = 0;
        long leastSignificantBits = 0;
        for (int i = 0; i < ULID_LENGTH; i++) {
            mostSignificantBits = (mostSignificantBits << BITS_PER_CHAR)
                    | (leastSignificantBits >>> (Long.SIZE - BITS_PER_CHAR));
            leastSignificantBits = (leastSignificantBits << BITS_PER_CHAR) | valueOf(ulid.charAt(i));
        }
        return new UUID(mostSignificantBits, leastSignificantBits);
    }

    private static int valueOf(char symbol) {
        int value = SYMBOLS.indexOf(Character.toUpperCase(symbol));
        if (value < 0) {
            throw new IllegalArgumentException("Ký tự không thuộc bảng mã ULID");
        }
        return value;
    }
}
