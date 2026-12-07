import 'package:chat_frontend/data/models/audit_event.dart';
import 'package:chat_frontend/features/admin/audit/audit_log_screen.dart';
import 'package:chat_frontend/l10n/app_localizations_vi.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 042 — đọc nhật ký kiểm toán từ máy chủ.
void main() {
  group('AuditEventPage.fromJson', () {
    test('Đọc đủ trường, FAILURE → succeeded = false', () {
      final page = AuditEventPage.fromJson({
        'total': 1,
        'items': [
          {
            'id': 7,
            'occurredAt': '2026-12-07T03:00:00Z',
            'action': 'LOGIN_FAILED',
            'outcome': 'FAILURE',
            'actorUsername': 'alice',
            'detail': 'UNAUTHENTICATED',
            'ipAddress': '10.0.0.5',
          },
        ],
      });

      expect(page.total, 1);
      final event = page.items.single;
      expect(event.id, 7);
      expect(event.succeeded, isFalse);
      expect(event.actorUsername, 'alice');
      expect(event.occurredAt.isUtc, isFalse, reason: 'hiển thị theo giờ máy');
    });

    test('Thiếu items/total → trang rỗng, không lỗi', () {
      final page = AuditEventPage.fromJson({});

      expect(page.items, isEmpty);
      expect(page.total, 0);
    });
  });

  group('auditActionLabel', () {
    final l10n = AppLocalizationsVi();

    test('Mọi loại sự kiện lọc được đều có tên tiếng Việt, không lộ mã', () {
      for (final action in auditActionFilters) {
        expect(auditActionLabel(l10n, action), isNot(action));
      }
    });

    test('Loại sự kiện lạ (máy chủ mới hơn app) → giữ nguyên mã', () {
      expect(
        auditActionLabel(l10n, 'TWO_FACTOR_ENABLED'),
        'TWO_FACTOR_ENABLED',
      );
    });
  });
}
