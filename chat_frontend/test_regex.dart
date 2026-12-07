void main() {
  const mentionNameChars =
      r'a-zA-Z0-9_'
      r'a-zàáảãạâầấẩẫậăằắẳẵặe-zèéẻẽẹêềếểễệi-zìíỉĩịo-zòóỏõọôồốổỗộơờớởỡợu-zùúủũụưừứửữựy-zỳýỷỹỵđ'
      r'A-ZÀÁẢÃẠÂẦẤẨẪẬĂẰẮẲẴẶE-ZÈÉẺẼẸÊỀẾỂỄỆI-ZÌÍỈĨỊO-ZÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢU-ZÙÚỦŨỤƯỪỨỬỮỰY-ZỲÝỶỸỴĐ';

  bool textMentionsName(String text, String name) {
    final pattern = '(?<![$mentionNameChars])@$name(?![$mentionNameChars])';
    print('Pattern: $pattern');
    return RegExp(pattern).hasMatch(text);
  }

  String text = '@Ngô Văn Phiên 1 ppp';
  String name = 'Ngô Văn Phiên 1';
  bool matches = textMentionsName(text, name);
  print('Matches: $matches');
  
  if (matches) {
    String processed = text.replaceAll('@$name', '<@u_123>');
    print('Processed: $processed');
  }
}
