import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

/// Cửa đọc phiên **đồng bộ** — thứ cho phép redirect của router trả lời ngay
/// trong cùng khung hình thay vì mở ra một khoảng chờ async (xem
/// `core/router.dart`: lượt điều hướng đang chờ có thể bị huỷ và URL cũ được áp
/// lại, khiến cú bấm vào hội thoại rơi vào hư không).
void main() {
  late _MockSecureStorage secureStorage;
  late AuthStorage authStorage;

  setUp(() {
    secureStorage = _MockSecureStorage();
    when(() => secureStorage.read(key: any(named: 'key'))).thenAnswer((
      invocation,
    ) async {
      final key = invocation.namedArguments[#key] as String;
      return key == 'app_jwt' ? 'tok_da_luu' : 'gia_tri_$key';
    });
    when(
      () => secureStorage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => secureStorage.delete(key: any(named: 'key')),
    ).thenAnswer((_) async {});
    authStorage = AuthStorage(storage: secureStorage);
  });

  group('Đọc phiên đồng bộ', () {
    test(
      'Chưa đọc secure storage lần nào → isSessionLoaded=false và currentToken=null',
      () {
        expect(authStorage.isSessionLoaded, isFalse);
        expect(
          authStorage.currentToken,
          isNull,
          reason:
              '"chưa biết" phải khác "không có phiên" — nơi gọi buộc phải '
              'chờ ensureSessionLoaded() trước khi kết luận',
        );
      },
    );

    test(
      'Nạp xong cache → isSessionLoaded=true và currentToken trả đúng token',
      () async {
        await authStorage.ensureSessionLoaded();

        expect(authStorage.isSessionLoaded, isTrue);
        expect(authStorage.currentToken, 'tok_da_luu');
      },
    );

    test(
      'Đăng nhập (save) → currentToken đổi ngay, không cần đọc lại đĩa',
      () async {
        await authStorage.save(
          token: 'tok_moi',
          userId: 'u_1',
          username: 'alice',
        );

        expect(authStorage.isSessionLoaded, isTrue);
        expect(authStorage.currentToken, 'tok_moi');
        verifyNever(() => secureStorage.read(key: 'app_jwt'));
      },
    );

    test(
      'Đăng xuất (clear) → currentToken về null nhưng vẫn coi là đã nạp',
      () async {
        await authStorage.ensureSessionLoaded();

        await authStorage.clear();

        expect(authStorage.isSessionLoaded, isTrue);
        expect(authStorage.currentToken, isNull);
      },
    );
  });
}
