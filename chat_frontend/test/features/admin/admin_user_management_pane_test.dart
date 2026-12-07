import 'dart:async';

import 'package:chat_frontend/data/admin_user_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/admin/admin_user_management_pane.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _MockAdminUserRepository extends Mock implements AdminUserRepository {}

class _FakeMeNotifier extends MeNotifier {
  _FakeMeNotifier(this._user);
  final AppUser _user;

  @override
  FutureOr<AppUser> build() => _user;
}

AppUser _user(
  String username, {
  UserRole role = UserRole.user,
  bool active = true,
}) => AppUser(
  id: 'u_$username',
  username: username,
  displayName: username,
  role: role,
  active: active,
);

final _me = _user('boss', role: UserRole.admin);

Widget _wrap(_MockAdminUserRepository repo) => ProviderScope(
  overrides: [
    adminUserRepositoryProvider.overrideWithValue(repo),
    meProvider.overrideWith(() => _FakeMeNotifier(_me)),
  ],
  child: const MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: AdminUserManagementPane(),
  ),
);

void main() {
  late _MockAdminUserRepository repo;

  setUpAll(() => registerFallbackValue(AdminUserStatusFilter.active));

  setUp(() {
    repo = _MockAdminUserRepository();
  });

  void stubList(List<AppUser> users, {int? total, bool hasMore = false}) {
    when(
      () => repo.listUsers(
        query: any(named: 'query'),
        status: any(named: 'status'),
        limit: any(named: 'limit'),
        offset: any(named: 'offset'),
      ),
    ).thenAnswer(
      (_) async => AdminUserPage(
        items: users,
        total: total ?? users.length,
        offset: 0,
        hasMore: hasMore,
      ),
    );
  }

  void setViewSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpPane(WidgetTester tester) async {
    // Bố cục chọn theo MediaQuery (kích thước view), không theo surface size.
    setViewSize(tester, const Size(1400, 900));
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();
  }

  testWidgets('Bảng giãn hết bề ngang khung dù ít cột dữ liệu', (tester) async {
    // given — chỉ một tài khoản, nội dung các cột rất ngắn
    stubList([_me]);

    // when
    await pumpPane(tester);

    // then — bảng rộng bằng khung chứa (1400 trừ padding 24 và viền 1px mỗi bên)
    final tableWidth = tester.getSize(find.byType(DataTable)).width;
    expect(
      tableWidth,
      moreOrLessEquals(1400 - (24 + 1) * 2, epsilon: 1),
      reason:
          'DataTable phải nhận minWidth của khung, không co lại theo nội dung',
    );
  });

  testWidgets('Hiện tổng số tài khoản do server trả về, không phải số đã tải', (
    tester,
  ) async {
    stubList([_user('alice')], total: 137, hasMore: true);

    await pumpPane(tester);

    expect(find.text('137 tài khoản'), findsOneWidget);
  });

  testWidgets('Tài khoản bị khoá hiện nhãn "Đã khoá" và không sửa được', (
    tester,
  ) async {
    stubList([_user('bob', active: false)]);

    await pumpPane(tester);

    expect(find.text('Đã khoá'), findsOneWidget);
    final editButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.edit_outlined),
    );
    expect(
      editButton.onPressed,
      isNull,
      reason: 'sửa hồ sơ người đã khoá là vô nghĩa, phải mở khoá trước',
    );
  });

  testWidgets('Tài khoản đang hoạt động hiện nhãn trạng thái tương ứng', (
    tester,
  ) async {
    stubList([_user('alice')]);

    await pumpPane(tester);

    // Tìm trong bảng: chuỗi "Đang hoạt động" cũng là nhãn của ô lọc trạng thái.
    expect(
      find.descendant(
        of: find.byType(DataTable),
        matching: find.text('Đang hoạt động'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Menu thao tác của người đã khoá có mục mở khoá', (tester) async {
    stubList([_user('bob', active: false)]);

    await pumpPane(tester);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();

    expect(find.text('Mở khoá tài khoản'), findsOneWidget);
    expect(find.text('Khoá tài khoản'), findsNothing);
  });

  testWidgets('Đặt lại mật khẩu: xác nhận xong hiện mật khẩu tạm một lần', (
    tester,
  ) async {
    stubList([_user('alice')]);
    when(
      () => repo.resetPassword('u_alice'),
    ).thenAnswer((_) async => 'Kt7m-2xQp-9RdW');

    await pumpPane(tester);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đặt lại mật khẩu').last);
    await tester.pumpAndSettle();

    // Hộp xác nhận nói rõ hệ quả trước khi gọi server
    expect(find.textContaining('mọi thiết bị bị đăng xuất'), findsOneWidget);
    verifyNever(() => repo.resetPassword(any()));

    await tester.tap(find.widgetWithText(ElevatedButton, 'Đặt lại mật khẩu'));
    await tester.pumpAndSettle();

    verify(() => repo.resetPassword('u_alice')).called(1);
    expect(find.text('Kt7m-2xQp-9RdW'), findsOneWidget);
    expect(find.textContaining('chỉ hiện một lần'), findsOneWidget);
  });

  testWidgets('Không cho đặt lại mật khẩu của tài khoản đang bị khoá', (
    tester,
  ) async {
    stubList([_user('bob', active: false)]);

    await pumpPane(tester);
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();

    // Mục bị vô hiệu hoá: chạm vào không mở hộp xác nhận và không gọi server.
    await tester.tap(find.text('Đặt lại mật khẩu').last);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('mọi thiết bị bị đăng xuất'),
      findsNothing,
      reason:
          'người đã khoá không đăng nhập được, cấp mật khẩu tạm là vô nghĩa',
    );
    verifyNever(() => repo.resetPassword(any()));
  });

  testWidgets('Admin khác hiện nhãn Admin và mục thu quyền', (tester) async {
    stubList([_user('second', role: UserRole.admin)]);

    await pumpPane(tester);
    expect(find.text('Admin'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    expect(find.text('Thu quyền quản trị'), findsOneWidget);
  });

  testWidgets('Không hiện menu thao tác trên chính tài khoản đang đăng nhập', (
    tester,
  ) async {
    stubList([_me]);

    await pumpPane(tester);

    expect(
      find.byIcon(Icons.more_horiz),
      findsNothing,
      reason: 'backend chặn tự khoá/tự thu quyền, UI không nên mời bấm',
    );
  });

  testWidgets('Đổi bộ lọc sang "Đã khoá" thì hỏi server với status tương ứng', (
    tester,
  ) async {
    stubList([_user('alice')]);

    await pumpPane(tester);
    await tester.tap(find.byType(DropdownButton<AdminUserStatusFilter>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã khoá').last);
    await tester.pumpAndSettle();

    verify(
      () => repo.listUsers(
        query: '',
        status: AdminUserStatusFilter.deactivated,
        limit: any(named: 'limit'),
        offset: 0,
      ),
    ).called(1);
  });

  testWidgets('Danh sách rỗng ở bộ lọc "Đã khoá" hiện thông báo riêng', (
    tester,
  ) async {
    stubList(const []);

    await pumpPane(tester);

    expect(find.text('Chưa có nhân viên nào'), findsOneWidget);
  });

  group('Trên điện thoại', () {
    Future<void> pumpOnPhone(WidgetTester tester) async {
      setViewSize(tester, const Size(390, 844));
      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();
    }

    testWidgets('Hiện danh sách thay cho bảng, không tràn bề ngang', (
      tester,
    ) async {
      stubList([_me, _user('alice'), _user('bob', active: false)], total: 3);

      await pumpOnPhone(tester);

      expect(find.byType(DataTable), findsNothing);
      expect(find.byType(ListTile), findsNWidgets(3));
      expect(find.text('3 tài khoản'), findsOneWidget);
      expect(find.text('Đã khoá'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Nút thêm trên AppBar mở hộp thoại tạo nhân viên', (
      tester,
    ) async {
      stubList([_me]);

      await pumpOnPhone(tester);
      await tester.tap(find.byTooltip('Thêm nhân viên mới'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
    });
  });
}
