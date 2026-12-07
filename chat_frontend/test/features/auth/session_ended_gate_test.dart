import 'package:chat_frontend/core/router.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/auth_repository.dart';
import 'package:chat_frontend/features/auth/session_ended_gate.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

const _deactivatedMessage =
    'Tài khoản đã bị khoá. Vui lòng liên hệ quản trị viên.';
const _revokedMessage =
    'Mật khẩu đã được đặt lại nên phiên đăng nhập này đã kết thúc. Vui lòng đăng nhập lại.';

const _deactivatedNotice = SessionEndedNotice(
  SessionEndedReason.accountDeactivated,
  _deactivatedMessage,
);
const _revokedNotice = SessionEndedNotice(
  SessionEndedReason.sessionRevoked,
  _revokedMessage,
);

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository authRepository;

  setUp(() {
    sessionEndedNotice.value = null;
    authRepository = _MockAuthRepository();
    when(() => authRepository.logout()).thenAnswer((_) async {});
  });

  tearDown(() => sessionEndedNotice.value = null);

  /// [accountId] là tài khoản đang đăng nhập; `null` = chưa ai. Gate dùng nó
  /// làm mốc "phiên mới" để mở lại cờ chặn đăng xuất lặp.
  Widget wrap({String? accountId}) {
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(
          path: '/chat',
          builder: (_, _) =>
              const Scaffold(body: Center(child: Text('màn hình chat'))),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) =>
              const Scaffold(body: Center(child: Text('màn đăng nhập'))),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepository),
        routerProvider.overrideWithValue(router),
        currentAccountIdProvider.overrideWithValue(accountId),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        routerConfig: router,
        builder: (context, child) =>
            SessionEndedGate(child: child ?? const SizedBox.shrink()),
      ),
    );
  }

  group('SessionEndedGate — tài khoản bị khoá', () {
    testWidgets('Tài khoản bình thường → không lớp phủ, không đăng xuất', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.text('màn hình chat'), findsOneWidget);
      expect(find.text('Tài khoản đã bị khoá'), findsNothing);
      verifyNever(() => authRepository.logout());
    });

    testWidgets('Máy chủ báo tài khoản bị khoá → hiện lớp phủ kèm lý do', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      sessionEndedNotice.value = _deactivatedNotice;
      await tester.pumpAndSettle();

      expect(find.text('Tài khoản đã bị khoá'), findsOneWidget);
      expect(find.text(_deactivatedMessage), findsOneWidget);
    });

    testWidgets(
      'Máy chủ báo tài khoản bị khoá → dọn phiên ngay, không chờ bấm',
      (tester) async {
        await tester.pumpWidget(wrap());
        sessionEndedNotice.value = _deactivatedNotice;
        await tester.pumpAndSettle();

        verify(() => authRepository.logout()).called(1);
      },
    );

    testWidgets('Nhiều request cùng trả 403 → chỉ đăng xuất một lần', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      sessionEndedNotice.value = _deactivatedNotice;
      await tester.pump();
      sessionEndedNotice.value = const SessionEndedNotice(
        SessionEndedReason.accountDeactivated,
        'Tài khoản đã bị khoá (lời gọi khác).',
      );
      await tester.pumpAndSettle();

      verify(() => authRepository.logout()).called(1);
    });

    testWidgets('Bấm "Về màn đăng nhập" → gỡ lớp phủ và chuyển màn', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      sessionEndedNotice.value = _deactivatedNotice;
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Về màn đăng nhập'));
      await tester.pumpAndSettle();

      expect(find.text('màn đăng nhập'), findsOneWidget);
      expect(find.text('Tài khoản đã bị khoá'), findsNothing);
      expect(sessionEndedNotice.value, isNull);
    });

    testWidgets(
      'Request muộn của phiên đã chết trả 403 sau khi đóng → KHÔNG dựng lại lớp phủ',
      (tester) async {
        // given — người dùng đã bấm nút và đang ở màn đăng nhập
        await tester.pumpWidget(wrap(accountId: 'u_alice'));
        sessionEndedNotice.value = _deactivatedNotice;
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Về màn đăng nhập'));
        await tester.pumpAndSettle();

        // when — một lời gọi còn bay của phiên cũ mới trả về
        sessionEndedNotice.value = const SessionEndedNotice(
          SessionEndedReason.accountDeactivated,
          'Tài khoản đã bị khoá (lời gọi về muộn).',
        );
        await tester.pumpAndSettle();

        // then — lớp phủ không được đè lên màn đăng nhập lần nữa
        expect(find.text('màn đăng nhập'), findsOneWidget);
        verify(() => authRepository.logout()).called(1);
      },
    );

    testWidgets('Đăng nhập lại → gate làm việc trở lại cho phiên mới', (
      tester,
    ) async {
      // given — phiên của Alice đã bị chấm dứt và đóng lại
      await tester.pumpWidget(wrap(accountId: 'u_alice'));
      sessionEndedNotice.value = _deactivatedNotice;
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Về màn đăng nhập'));
      await tester.pumpAndSettle();

      // when — Bình đăng nhập trên cùng phiên chạy app, rồi cũng bị khoá
      await tester.pumpWidget(wrap(accountId: 'u_binh'));
      await tester.pumpAndSettle();
      sessionEndedNotice.value = _deactivatedNotice;
      await tester.pumpAndSettle();

      // then — phiên mới được dọn đúng như phiên đầu, không bị cờ cũ chặn
      expect(find.text('Tài khoản đã bị khoá'), findsOneWidget);
      verify(() => authRepository.logout()).called(2);
    });
  });

  group('SessionEndedGate — phiên bị thu hồi sau khi đặt lại mật khẩu', () {
    testWidgets('Hiện lớp phủ với tiêu đề riêng, không phải "bị khoá"', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      sessionEndedNotice.value = _revokedNotice;
      await tester.pumpAndSettle();

      expect(find.text('Phiên đăng nhập đã kết thúc'), findsOneWidget);
      expect(find.text('Tài khoản đã bị khoá'), findsNothing);
      expect(find.text(_revokedMessage), findsOneWidget);
    });

    testWidgets('Nút mời đăng nhập lại chứ không chỉ "về màn đăng nhập"', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      sessionEndedNotice.value = _revokedNotice;
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(FilledButton, 'Đăng nhập lại'),
        findsOneWidget,
      );
    });

    testWidgets('Dọn phiên ngay rồi bấm nút → về màn đăng nhập', (
      tester,
    ) async {
      await tester.pumpWidget(wrap());
      sessionEndedNotice.value = _revokedNotice;
      await tester.pumpAndSettle();
      verify(() => authRepository.logout()).called(1);

      await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập lại'));
      await tester.pumpAndSettle();

      expect(find.text('màn đăng nhập'), findsOneWidget);
      expect(sessionEndedNotice.value, isNull);
    });
  });

  group('SessionEndedGate — nói rõ vì sao phiên bị thu hồi', () {
    final revokedAt = DateTime.utc(2026, 9, 24, 7, 32);

    testWidgets(
      'Mật khẩu bị đổi trên máy khác → tiêu đề "Mật khẩu đã được thay đổi" '
      'kèm thời điểm',
      (tester) async {
        await tester.pumpWidget(wrap());
        sessionEndedNotice.value = SessionEndedNotice(
          SessionEndedReason.sessionRevoked,
          'Mật khẩu tài khoản vừa được đổi. Nếu không phải bạn đổi, hãy báo '
          'quản trị viên ngay.',
          revocationCause: SessionRevocationCause.passwordChanged,
          revokedAt: revokedAt,
        );
        await tester.pumpAndSettle();

        expect(find.text('Mật khẩu đã được thay đổi'), findsOneWidget);
        expect(
          find.text(
            'Thời điểm: '
            '${DateFormat('HH:mm, dd/MM/yyyy').format(revokedAt.toLocal())}',
          ),
          findsOneWidget,
          reason: 'giờ hiển thị theo múi giờ của máy người dùng',
        );
      },
    );

    testWidgets(
      'Quản trị viên đặt lại mật khẩu → tiêu đề "Mật khẩu đã được đặt lại"',
      (tester) async {
        await tester.pumpWidget(wrap());
        sessionEndedNotice.value = SessionEndedNotice(
          SessionEndedReason.sessionRevoked,
          'Quản trị viên đã đặt lại mật khẩu của bạn.',
          revocationCause: SessionRevocationCause.passwordReset,
          revokedAt: revokedAt,
        );
        await tester.pumpAndSettle();

        expect(find.text('Mật khẩu đã được đặt lại'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Đăng nhập lại'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Bị máy khác đẩy ra (vượt giới hạn thiết bị) → tiêu đề "Đã đăng nhập trên '
      'thiết bị khác" và nút đăng nhập lại',
      (tester) async {
        await tester.pumpWidget(wrap());
        sessionEndedNotice.value = SessionEndedNotice(
          SessionEndedReason.sessionRevoked,
          'Tài khoản của bạn vừa đăng nhập trên một thiết bị khác, vượt quá số '
          'thiết bị được dùng cùng lúc, nên thiết bị này đã bị đăng xuất.',
          revocationCause: SessionRevocationCause.deviceLimitReached,
          revokedAt: revokedAt,
        );
        await tester.pumpAndSettle();

        expect(find.text('Đã đăng nhập trên thiết bị khác'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Đăng nhập lại'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Máy chủ không gửi lý do và thời điểm → tiêu đề chung, không dòng thời điểm',
      (tester) async {
        await tester.pumpWidget(wrap());
        sessionEndedNotice.value = _revokedNotice;
        await tester.pumpAndSettle();

        expect(find.text('Phiên đăng nhập đã kết thúc'), findsOneWidget);
        expect(find.textContaining('Thời điểm:'), findsNothing);
      },
    );
  });
}
