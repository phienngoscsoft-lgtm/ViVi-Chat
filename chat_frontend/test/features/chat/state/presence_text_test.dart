import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:chat_frontend/features/chat/state/presence_text.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/l10n/app_localizations_vi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final AppLocalizations l10n = AppLocalizationsVi();
  final now = DateTime.utc(2026, 9, 22, 12, 0, 0);

  String nhanCua(UserPresence presence) =>
      presenceLabel(presence, l10n, serverNow: now);

  UserPresence roiDiTruoc(Duration khoang) =>
      UserPresence(online: false, lastActiveAt: now.subtract(khoang));

  group('presenceLabel — dòng chữ trạng thái kiểu Zalo (feature 036)', () {
    test('Đang hoạt động → "Đang hoạt động"', () {
      expect(
        nhanCua(UserPresence(online: true, lastActiveAt: now)),
        l10n.active,
      );
    });

    test('Chưa từng ghi nhận → "Không hoạt động", không hiện mốc bịa', () {
      // FR-009
      expect(nhanCua(UserPresence.unknown), l10n.inactive);
    });

    test('Rời đi 5 phút → hiện đơn vị phút', () {
      // FR-008
      expect(
        nhanCua(roiDiTruoc(const Duration(minutes: 5))),
        l10n.lastSeenMinutesAgo(5),
      );
    });

    test('Rời đi 3 giờ → hiện đơn vị giờ', () {
      expect(
        nhanCua(roiDiTruoc(const Duration(hours: 3))),
        l10n.lastSeenHoursAgo(3),
      );
    });

    test('Rời đi 2 ngày → hiện đơn vị ngày', () {
      expect(
        nhanCua(roiDiTruoc(const Duration(days: 2))),
        l10n.lastSeenDaysAgo(2),
      );
    });

    test('Dưới 1 phút → coi như đang hoạt động, không hiện "0 phút trước"', () {
      expect(nhanCua(roiDiTruoc(const Duration(seconds: 30))), l10n.active);
    });

    test(
      'Đồng hồ thiết bị chạy nhanh (khoảng âm) → coi như đang hoạt động',
      () {
        // FR-010: không bao giờ hiện số âm hay giá trị vô lý
        expect(
          nhanCua(
            UserPresence(
              online: false,
              lastActiveAt: now.add(const Duration(minutes: 10)),
            ),
          ),
          l10n.active,
        );
      },
    );
  });

  group('Biên giữa các đơn vị', () {
    test('59 phút → vẫn đơn vị phút', () {
      expect(
        nhanCua(roiDiTruoc(const Duration(minutes: 59))),
        l10n.lastSeenMinutesAgo(59),
      );
    });

    test('60 phút → chuyển sang đơn vị giờ', () {
      expect(
        nhanCua(roiDiTruoc(const Duration(minutes: 60))),
        l10n.lastSeenHoursAgo(1),
      );
    });

    test('23 giờ → vẫn đơn vị giờ', () {
      expect(
        nhanCua(roiDiTruoc(const Duration(hours: 23))),
        l10n.lastSeenHoursAgo(23),
      );
    });

    test('24 giờ → chuyển sang đơn vị ngày', () {
      expect(
        nhanCua(roiDiTruoc(const Duration(hours: 24))),
        l10n.lastSeenDaysAgo(1),
      );
    });
  });
}
