void main() {
  final name = 'Ngô Văn Phiên 1';
  var processedText = '@Ngô Văn Phiên 1 ppp';
  final mentionNameChars =
    r'a-zA-Z0-9_'
    'ÀÁÂÃÈÉÊÌÍÒÓÔÕÙÚĂĐĨŨƠ'
    'àáâãèéêìíòóôõùúăđĩũơ'
    'ƯĂÂÊÔƠưăâêôơ'
    'ÝỲỶỸỴýỳỷỹỵ'
    'ẠẢẤẦẨẪẬẮẰẲẴẶẸẺẼẾỀỂỄỆ'
    'ạảấầẩẫậắằẳẵặẹẻẽếềểễệ'
    'ỈỊỌỎỐỒỔỖỘỚỜỞỠỢỤỦỨỪỬỮỰ'
    'ỉịọỏốồổỗộớờởỡợụủứừửữự';

  final pattern = '(?<![$mentionNameChars])@$name(?![$mentionNameChars])';
  print(RegExp(pattern).hasMatch(processedText));
}
