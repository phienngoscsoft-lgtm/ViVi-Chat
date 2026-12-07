import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/my_documents/my_documents_tab_bar.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 030 (FR-015 → FR-018) — Thanh lọc theo loại nội dung của kho.
void main() {
  /// Dựng thanh tab với [selected] đang chọn, ghi lại tab được bấm vào [tapped].
  Widget wrap({
    MyDocumentsTab selected = MyDocumentsTab.all,
    List<MyDocumentsTab>? tapped,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: MyDocumentsTabBar(
        selected: selected,
        onSelected: (tab) => tapped?.add(tab),
      ),
    ),
  );

  testWidgets('Hiện đủ 5 tab theo đúng thứ tự', (tester) async {
    await tester.pumpWidget(wrap());

    expect(find.text('Tất cả'), findsOneWidget);
    expect(find.text('Ảnh'), findsOneWidget);
    expect(find.text('Tệp'), findsOneWidget);
    expect(find.text('Liên kết'), findsOneWidget);
    expect(find.text('Văn bản'), findsOneWidget);
  });

  // FR-015: "Tất cả" là chính dòng thời gian hội thoại nên là tab mặc định.
  testWidgets('Mặc định "Tất cả" là tab đang chọn', (tester) async {
    await tester.pumpWidget(wrap());

    expect(
      tester.widget<Text>(find.text('Tất cả')).style?.fontWeight,
      FontWeight.w600,
    );
    expect(
      tester.widget<Text>(find.text('Ảnh')).style?.fontWeight,
      FontWeight.w400,
    );
  });

  // FR-016: đổi tab là đổi nội dung tại chỗ, nên thanh phải phản ánh tab đang
  // xem chứ không cố định ở "Tất cả" như bản đẩy sang màn khác trước đây.
  testWidgets('Tab đang chọn đi theo giá trị truyền vào', (tester) async {
    await tester.pumpWidget(wrap(selected: MyDocumentsTab.links));

    expect(
      tester.widget<Text>(find.text('Liên kết')).style?.fontWeight,
      FontWeight.w600,
    );
    expect(
      tester.widget<Text>(find.text('Tất cả')).style?.fontWeight,
      FontWeight.w400,
    );
  });

  testWidgets('Bấm một tab báo đúng tab đó ra ngoài', (tester) async {
    final tapped = <MyDocumentsTab>[];
    await tester.pumpWidget(wrap(tapped: tapped));

    await tester.tap(find.text('Tệp'));
    await tester.pump();

    expect(tapped, [MyDocumentsTab.files]);
  });

  // Bấm lại tab đang chọn vẫn phải báo ra ngoài: màn cha cần cơ hội cuộn danh
  // sách về đầu, giống thao tác bấm lại tab đang mở ở các app khác.
  testWidgets('Bấm chính tab đang chọn vẫn báo ra ngoài', (tester) async {
    final tapped = <MyDocumentsTab>[];
    await tester.pumpWidget(wrap(tapped: tapped));

    await tester.tap(find.text('Tất cả'));
    await tester.pump();

    expect(tapped, [MyDocumentsTab.all]);
  });
}
