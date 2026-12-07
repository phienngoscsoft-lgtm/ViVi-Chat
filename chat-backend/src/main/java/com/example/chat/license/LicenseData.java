package com.example.chat.license;

import java.time.Instant;

public class LicenseData {
    private String customerName;
    private String hardwareId;
    private Instant issuedAt;
    private Instant expiresAt;
    private Integer maxUsers;

    public LicenseData() {
    }

    public LicenseData(String customerName, String hardwareId, Instant issuedAt, Instant expiresAt, Integer maxUsers) {
        this.customerName = customerName;
        this.hardwareId = hardwareId;
        this.issuedAt = issuedAt;
        this.expiresAt = expiresAt;
        this.maxUsers = maxUsers;
    }

    public String getCustomerName() {
        return customerName;
    }

    public void setCustomerName(String customerName) {
        this.customerName = customerName;
    }

    public String getHardwareId() {
        return hardwareId;
    }

    public void setHardwareId(String hardwareId) {
        this.hardwareId = hardwareId;
    }

    public Instant getIssuedAt() {
        return issuedAt;
    }

    public void setIssuedAt(Instant issuedAt) {
        this.issuedAt = issuedAt;
    }

    public Instant getExpiresAt() {
        return expiresAt;
    }

    public void setExpiresAt(Instant expiresAt) {
        this.expiresAt = expiresAt;
    }

    public Integer getMaxUsers() {
        return maxUsers;
    }

    public void setMaxUsers(Integer maxUsers) {
        this.maxUsers = maxUsers;
    }
}
