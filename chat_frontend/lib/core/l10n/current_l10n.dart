import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';

/// Khoá SharedPreferences lưu ngôn ngữ giao diện ('vi' | 'en').
const String languagePrefsKey = 'settings_language';

const String _defaultLanguage = 'vi';

String _currentLanguage = _defaultLanguage;

/// Bản dịch theo ngôn ngữ người dùng chọn, cho code KHÔNG có `BuildContext`:
/// model dựng chuỗi xem trước, service thông báo, handler push chạy nền.
/// Widget vẫn dùng `AppLocalizations.of(context)!` như bình thường.
///
/// Vì sao là trạng thái tĩnh: các nơi này nằm ngoài cây widget (có nơi chạy
/// trong isolate nền của FCM) nên không đọc được Localizations lẫn Riverpod.
AppLocalizations currentL10n() =>
    lookupAppLocalizations(Locale(_currentLanguage));

/// Cài đặt gọi khi nạp và khi người dùng đổi ngôn ngữ.
void setCurrentLanguage(String languageCode) {
  _currentLanguage = languageCode;
}

/// Isolate nền của FCM không chạy qua màn Cài đặt → tự đọc ngôn ngữ đã lưu.
Future<void> loadCurrentLanguageFromPrefs() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    setCurrentLanguage(prefs.getString(languagePrefsKey) ?? _defaultLanguage);
  } catch (_) {
    // Không đọc được thì giữ tiếng Việt mặc định — thông báo vẫn phải hiện.
  }
}
