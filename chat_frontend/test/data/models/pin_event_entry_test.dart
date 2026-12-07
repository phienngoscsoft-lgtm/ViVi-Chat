import 'package:chat_frontend/data/models/pin.dart';
import 'package:flutter_test/flutter_test.dart';

/// Chip lịch sử ghim chụp trích đoạn tin lúc ghim. Tin bị thu hồi thì server xoá
/// trích đoạn đó; chip đang mở trên máy cũng phải bỏ theo qua `withoutPreview()`.
void main() {
  const pinnedWithPreview = PinEventEntry(
    id: 'pe_1',
    action: PinEventAction.pin,
    actorId: 'u_bob',
    messageId: 'm_1',
    messagePreview: 'mật khẩu wifi: hoa-sen-2026',
    ts: 1700000000000,
  );

  test('withoutPreview() xoá trích đoạn nội dung', () {
    expect(pinnedWithPreview.withoutPreview().messagePreview, isEmpty);
  });

  test('withoutPreview() giữ nguyên các trường còn lại của sự kiện', () {
    final wiped = pinnedWithPreview.withoutPreview();

    expect(wiped.id, pinnedWithPreview.id);
    expect(wiped.action, pinnedWithPreview.action);
    expect(wiped.actorId, pinnedWithPreview.actorId);
    expect(wiped.messageId, pinnedWithPreview.messageId);
    expect(wiped.ts, pinnedWithPreview.ts);
  });
}
