import 'package:chat_frontend/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App khởi động và render được', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: ChatApp()));
    await tester.pump();
  });
}
