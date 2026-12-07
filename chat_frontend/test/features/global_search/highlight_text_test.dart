import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/global_search/widgets/highlight_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Test [HighlightText] focus vào shape của TextSpan tree — vì đó là điểm
/// observable cho UI: phần khớp PHẢI dùng brand-blue, phần còn lại dùng base.

Future<Text> _pumpAndGetRichText(
  WidgetTester tester, {
  required String text,
  required String query,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: HighlightText(text: text, query: query),
      ),
    ),
  );
  return tester.widget<Text>(find.byType(Text));
}

List<TextSpan> _flatten(TextSpan span) {
  final out = <TextSpan>[];
  if (span.children == null) return [span];
  for (final c in span.children!) {
    if (c is TextSpan) out.add(c);
  }
  return out;
}

void main() {
  group('HighlightText', () {
    testWidgets('Query rỗng → render full text 1 span, không highlight', (
      tester,
    ) async {
      final widget = await _pumpAndGetRichText(
        tester,
        text: 'Khang Dân',
        query: '',
      );
      final root = widget.textSpan! as TextSpan;
      final spans = _flatten(root);
      expect(spans, hasLength(1));
      expect(spans.first.text, 'Khang Dân');
      expect(spans.first.style?.color, isNot(AppColors.brandBlue));
    });

    testWidgets(
      'Query khớp 1 substring (case-insensitive) → tách thành 3 span: before/match/after',
      (tester) async {
        final widget = await _pumpAndGetRichText(
          tester,
          text: 'Khang Dân',
          query: 'dân',
        );
        final spans = _flatten(widget.textSpan! as TextSpan);
        expect(spans.map((s) => s.text), ['Khang ', 'Dân']);
        // Span "Dân" phải tô brand-blue (server lower-case match nên client
        // highlight giữ nguyên ký tự gốc trong text).
        expect(spans[1].style?.color, AppColors.brandBlue);
        expect(spans[1].style?.fontWeight, FontWeight.w600);
        expect(spans[0].style?.color, isNot(AppColors.brandBlue));
      },
    );

    testWidgets('Query khớp nhiều lần → mọi occurrence đều được highlight', (
      tester,
    ) async {
      final widget = await _pumpAndGetRichText(
        tester,
        text: 'ko ai ko gì',
        query: 'ko',
      );
      final spans = _flatten(widget.textSpan! as TextSpan);
      // Tách thành: "ko", " ai ", "ko", " gì"
      expect(spans.map((s) => s.text), ['ko', ' ai ', 'ko', ' gì']);
      expect(spans[0].style?.color, AppColors.brandBlue);
      expect(spans[2].style?.color, AppColors.brandBlue);
      expect(spans[1].style?.color, isNot(AppColors.brandBlue));
    });

    testWidgets('Query không khớp → render full text, không highlight', (
      tester,
    ) async {
      final widget = await _pumpAndGetRichText(
        tester,
        text: 'Khang Dân',
        query: 'xyz',
      );
      final spans = _flatten(widget.textSpan! as TextSpan);
      expect(spans, hasLength(1));
      expect(spans.first.text, 'Khang Dân');
    });
  });
}
