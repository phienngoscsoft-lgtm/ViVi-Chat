package com.example.chat.common;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.TypeMismatchException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.HttpMediaTypeNotSupportedException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.ServletRequestBindingException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.multipart.support.MissingServletRequestPartException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    /**
     * Câu trả lời cho lỗi ngoài dự kiến. Cố ý KHÔNG mang {@code ex.getMessage()}:
     * message của exception Java là ngôn ngữ của lập trình viên (tên cột SQL,
     * "null", tên class) — người dùng cuối đọc chỉ thấy hoang mang, còn kẻ tấn
     * công lại đọc ra cấu trúc bên trong hệ thống. Manh mối để truy vết nằm ở
     * {@code traceId} của {@link ApiError}: người dùng đọc được mã đó trên màn
     * hình, người vận hành grep thẳng mã đó trong log.
     */
    private static final String INTERNAL_ERROR_MESSAGE =
            "Hệ thống đang gặp sự cố, vui lòng thử lại sau.";

    @ExceptionHandler(ApiException.class)
    public ResponseEntity<ApiError> handleApi(ApiException ex) {
        logExpectedFailure(ex);
        return ResponseEntity.status(ex.getStatus())
                .body(ApiError.of(ex.getCode(), ex.getMessage()));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ApiError> handleValidation(MethodArgumentNotValidException ex) {
        var msg = ex.getBindingResult().getFieldErrors().stream()
                .findFirst()
                .map(fe -> fe.getField() + ": " + fe.getDefaultMessage())
                .orElse("Validation failed");
        // Dòng access log đã ghi 400 kèm path; ở đây chỉ bổ sung field nào hỏng khi bật DEBUG.
        log.debug("Validation thất bại: {}", msg);
        return ResponseEntity.badRequest().body(ApiError.of("VALIDATION_FAILED", msg));
    }

    @ExceptionHandler(MissingServletRequestParameterException.class)
    public ResponseEntity<ApiError> handleMissingParam(MissingServletRequestParameterException ex) {
        log.debug("Thiếu tham số bắt buộc: {}", ex.getParameterName());
        return ResponseEntity.badRequest().body(ApiError.of(
                "VALIDATION_FAILED",
                "Thiếu tham số '" + ex.getParameterName() + "'."));
    }

    /**
     * Request hỏng mà Spring phát hiện trước khi vào controller: JSON không đọc được,
     * tham số sai kiểu, thiếu header/part bắt buộc. Trước đây rơi xuống
     * {@link #handleAny} thành 500 kèm stack trace mức ERROR (SEC-17) — mà
     * {@code /api/auth/refresh} không cần token, nên ai cũng bơm được log lỗi giả.
     */
    @ExceptionHandler({
            HttpMessageNotReadableException.class,
            TypeMismatchException.class,
            ServletRequestBindingException.class,
            MissingServletRequestPartException.class})
    public ResponseEntity<ApiError> handleMalformedRequest(Exception ex) {
        return clientError(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED",
                "Yêu cầu không hợp lệ.", ex);
    }

    /** Đường dẫn không tồn tại — máy quét dò đường dẫn không được sinh ra lỗi 500. */
    @ExceptionHandler(NoResourceFoundException.class)
    public ResponseEntity<ApiError> handleNoResource(NoResourceFoundException ex) {
        return clientError(HttpStatus.NOT_FOUND, "NOT_FOUND",
                "Không tìm thấy đường dẫn này.", ex);
    }

    @ExceptionHandler(HttpRequestMethodNotSupportedException.class)
    public ResponseEntity<ApiError> handleMethodNotSupported(HttpRequestMethodNotSupportedException ex) {
        return clientError(HttpStatus.METHOD_NOT_ALLOWED, "METHOD_NOT_ALLOWED",
                "Phương thức không được hỗ trợ cho đường dẫn này.", ex);
    }

    @ExceptionHandler(HttpMediaTypeNotSupportedException.class)
    public ResponseEntity<ApiError> handleMediaTypeNotSupported(HttpMediaTypeNotSupportedException ex) {
        return clientError(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "UNSUPPORTED_MEDIA_TYPE",
                "Định dạng nội dung gửi lên không được hỗ trợ.", ex);
    }

    @ExceptionHandler(MaxUploadSizeExceededException.class)
    public ResponseEntity<ApiError> handleMaxUploadSize(MaxUploadSizeExceededException ex) {
        return clientError(HttpStatus.PAYLOAD_TOO_LARGE, "PAYLOAD_TOO_LARGE",
                "Tệp gửi lên vượt dung lượng cho phép.", ex);
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ApiError> handleAny(Exception ex) {
        // Lỗi ngoài dự kiến — luôn kèm stack trace, vì đây là manh mối duy nhất
        // còn lại khi sự cố xảy ra trên máy khách hàng không ai truy cập được.
        log.error("Lỗi không lường trước: {}", ex.getMessage(), ex);
        return ResponseEntity.internalServerError()
                .body(ApiError.of("INTERNAL_ERROR", INTERNAL_ERROR_MESSAGE));
    }

    /** Lỗi của client: access log đã ghi status + path, ở đây chỉ bổ sung chi tiết khi bật DEBUG. */
    private static ResponseEntity<ApiError> clientError(HttpStatus status, String code,
                                                        String message, Exception ex) {
        log.debug("Từ chối request ({}): {}", status.value(), ex.getMessage());
        return ResponseEntity.status(status).body(ApiError.of(code, message));
    }

    /**
     * {@link ApiException} là lỗi nghiệp vụ đã lường trước. Mức 4xx chỉ cần DEBUG
     * (access log đã ghi nhận), nhưng 5xx cố ý ném ra thì đáng cảnh báo.
     */
    private void logExpectedFailure(ApiException ex) {
        if (ex.getStatus().is5xxServerError()) {
            log.warn("Lỗi nghiệp vụ {}: {}", ex.getCode(), ex.getMessage(), ex);
        } else {
            log.debug("Từ chối {} ({}): {}", ex.getCode(), ex.getStatus().value(), ex.getMessage());
        }
    }
}
