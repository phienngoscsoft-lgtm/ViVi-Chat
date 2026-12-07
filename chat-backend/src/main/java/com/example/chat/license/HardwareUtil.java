package com.example.chat.license;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.net.NetworkInterface;
import java.util.Enumeration;

public class HardwareUtil {

    private static final Logger log = LoggerFactory.getLogger(HardwareUtil.class);

    /**
     * Lấy Hardware ID (MAC Address dạng Hex) của máy chủ hiện tại.
     */
    public static String getHardwareId() {
        try {
            Enumeration<NetworkInterface> interfaces = NetworkInterface.getNetworkInterfaces();
            while (interfaces != null && interfaces.hasMoreElements()) {
                NetworkInterface ni = interfaces.nextElement();
                if (ni.isLoopback() || ni.isVirtual() || !ni.isUp()) {
                    continue;
                }
                byte[] mac = ni.getHardwareAddress();
                if (mac != null && mac.length > 0) {
                    StringBuilder sb = new StringBuilder();
                    for (byte b : mac) {
                        sb.append(String.format("%02X", b));
                    }
                    return sb.toString();
                }
            }
        } catch (Exception e) {
            log.warn("Không thể tự động đọc MAC address: {}", e.getMessage());
        }
        return "UNKNOWN_HW_ID";
    }
}
