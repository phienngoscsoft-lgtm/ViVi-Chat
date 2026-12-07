package com.example.chat.chat.mydocuments;

import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigInteger;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

/**
 * Feature 031 — Đo dung lượng kho cá nhân.
 *
 * <p>Mức đã dùng được TÍNH mỗi lần cần chứ không nuôi một con số tổng: quy mô cá
 * nhân (hàng trăm tới hàng nghìn mục) đủ nhỏ để một phép SUM có index là rẻ, còn
 * con số nuôi sẵn sẽ trôi khỏi thực tế mỗi khi có một đường xoá quên cập nhật —
 * mà feature này có tới ba đường xoá.
 */
@Service
public class MyDocumentsStorageService {

    /** Kho còn thoải mái chỗ. */
    static final String STATE_OK = "OK";
    /** Đã chạm ngưỡng cảnh báo nhưng chưa vượt trần. */
    static final String STATE_NEAR_FULL = "NEAR_FULL";
    /** Đã vượt trần — nội dung lưu mới sẽ vào diện lưu tạm. */
    static final String STATE_OVER_QUOTA = "OVER_QUOTA";

    private final MyDocumentsItemRepository itemRepo;
    private final MyDocumentsProvisioningService provisioningService;
    private final AppProperties props;

    public MyDocumentsStorageService(MyDocumentsItemRepository itemRepo,
                                     MyDocumentsProvisioningService provisioningService,
                                     AppProperties props) {
        this.itemRepo = itemRepo;
        this.provisioningService = provisioningService;
        this.props = props;
    }

    @Transactional(readOnly = true)
    public MyDocumentsDtos.StorageUsageResponse usage(String ownerId) {
        provisioningService.getOrCreate(ownerId);
        long usedBytes = usedBytes(ownerId);
        long quotaBytes = props.myDocuments().quotaBytes();

        return new MyDocumentsDtos.StorageUsageResponse(
                usedBytes,
                quotaBytes,
                props.myDocuments().warnPercent(),
                stateOf(usedBytes, quotaBytes),
                breakdown(ownerId),
                temporarySummary(ownerId));
    }

    /** FR-001 → FR-004 — chỉ nội dung dài hạn trong kho, mỗi file tính một lần. */
    @Transactional(readOnly = true)
    public long usedBytes(String ownerId) {
        return itemRepo.sumPermanentBytes(ownerId);
    }

    /** Còn đủ chỗ cho một mục kích thước {@code sizeBytes} hay không (FR-013). */
    @Transactional(readOnly = true)
    public boolean hasRoomFor(String ownerId, long sizeBytes) {
        return usedBytes(ownerId) + sizeBytes <= props.myDocuments().quotaBytes();
    }

    String stateOf(long usedBytes, long quotaBytes) {
        if (usedBytes >= quotaBytes) {
            return STATE_OVER_QUOTA;
        }
        long warnAt = quotaBytes * props.myDocuments().warnPercent() / 100;
        return usedBytes >= warnAt ? STATE_NEAR_FULL : STATE_OK;
    }

    private List<MyDocumentsDtos.StorageBreakdownEntry> breakdown(String ownerId) {
        var rows = itemRepo.sumPermanentBytesByKind(ownerId);
        var entries = new ArrayList<MyDocumentsDtos.StorageBreakdownEntry>(rows.size());
        for (Object[] row : rows) {
            entries.add(new MyDocumentsDtos.StorageBreakdownEntry(
                    String.valueOf(row[0]).toLowerCase(),
                    toLong(row[1]),
                    (int) toLong(row[2])));
        }
        return entries;
    }

    private MyDocumentsDtos.TemporarySummary temporarySummary(String ownerId) {
        var rows = itemRepo.summarizeTemporary(ownerId);
        if (rows.isEmpty()) {
            return new MyDocumentsDtos.TemporarySummary(0, 0, null);
        }
        Object[] row = rows.get(0);
        Instant nextExpiry = (Instant) row[2];
        return new MyDocumentsDtos.TemporarySummary(
                (int) toLong(row[0]),
                toLong(row[1]),
                nextExpiry == null ? null : nextExpiry.toEpochMilli());
    }

    /**
     * Postgres trả {@code SUM} kiểu numeric và {@code COUNT} kiểu bigint qua JDBC,
     * nên kiểu Java tới tay là BigInteger / BigDecimal / Long tuỳ truy vấn.
     */
    private static long toLong(Object value) {
        if (value == null) {
            return 0L;
        }
        if (value instanceof BigInteger big) {
            return big.longValue();
        }
        return ((Number) value).longValue();
    }
}
