// Hợp đồng giữa Dart và phần native của plugin app_icon_badge (Android: Kotlin,
// iOS: Swift): tên method và tham số phải khớp đúng từng chữ, sai là số trên
// icon app lặng lẽ không đổi.

import 'package:app_icon_badge/app_icon_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final nativeCalls = <MethodCall>[];

  setUp(() {
    nativeCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppIconBadge.channel, (call) async {
          nativeCalls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppIconBadge.channel, null);
  });

  test('Đặt số 5 → native nhận setCount với count = 5', () async {
    await AppIconBadge.setCount(5);

    expect(nativeCalls.single.method, 'setCount');
    expect(nativeCalls.single.arguments, {'count': 5});
  });

  test('Đặt số 0 → native nhận count = 0 để gỡ số khỏi icon', () async {
    await AppIconBadge.setCount(0);

    expect(nativeCalls.single.arguments, {'count': 0});
  });

  test('Số âm → coi như 0, không đưa số vô nghĩa xuống launcher', () async {
    await AppIconBadge.setCount(-3);

    expect(nativeCalls.single.arguments, {'count': 0});
  });
}
