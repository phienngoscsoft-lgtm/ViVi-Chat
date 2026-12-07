import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/features/chat/text/inline_markdown_parser.dart';

void main() {
  test('mention parsing', () {
    final spans = parseInlineMarkdown(
      '@Ngô Văn Phiên xin hcaof',
      base: const TextStyle(),
      mentionNames: ['Ngô Văn Phiên'],
    );

    for (var span in spans) {
      if (span is TextSpan) {
        print('Text: "${span.text}", Style: ${span.style}');
      }
    }
  });
}
