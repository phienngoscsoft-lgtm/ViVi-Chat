import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/account_scoped_prefs.dart';

/// Service quản lý mã PIN cho tính năng Ẩn cuộc trò chuyện.
/// Mã PIN 4 chữ số được băm SHA-256 kèm salt trước khi lưu vào SharedPreferences.
///
/// Mọi hàm nhận `accountId` của người đang đăng nhập: PIN thuộc về **một tài
/// khoản**, không phải một máy. Trước đây khoá lưu là chung cho cả máy nên trên
/// máy dùng chung, PIN của người đăng nhập trước mở được kho chat ẩn của người
/// đăng nhập sau. `accountId == null` (chưa đăng nhập) → coi như chưa có PIN và
/// không ghi gì.
class HiddenChatPinService {
  /// Khoá dùng chung của bản cũ — nay chỉ là điểm xuất phát để
  /// [AccountScopedPrefs] di trú sang khoá có id người dùng.
  static const String _kPinHashKey = 'hidden_chat_pin_hash';

  /// Băm SHA-256 mã PIN kèm salt cố định
  static String hashPin(String pin) {
    final bytes = utf8.encode('app_chat_hidden_pin_salt_$pin');
    return sha256.convert(bytes).toString();
  }

  static Future<String?> _scopedKey(String? accountId) async {
    if (accountId == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return AccountScopedPrefs.resolveKey(prefs, _kPinHashKey, accountId);
  }

  /// Kiểm tra tài khoản này đã cài mã PIN hay chưa
  static Future<bool> hasPin(String? accountId) async {
    try {
      final key = await _scopedKey(accountId);
      if (key == null) return false;
      final prefs = await SharedPreferences.getInstance();
      final hash = prefs.getString(key);
      return hash != null && hash.isNotEmpty;
    } catch (e) {
      debugPrint('Failed to check hasPin: $e');
      return false;
    }
  }

  /// Thiết lập / Lưu mã PIN mới
  static Future<bool> savePin(String? accountId, String pin) async {
    try {
      final key = await _scopedKey(accountId);
      if (key == null) return false;
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(key, hashPin(pin));
    } catch (e) {
      debugPrint('Failed to save PIN: $e');
      return false;
    }
  }

  /// Xác thực mã PIN người dùng nhập vào
  static Future<bool> verifyPin(String? accountId, String inputPin) async {
    try {
      final key = await _scopedKey(accountId);
      if (key == null) return false;
      final prefs = await SharedPreferences.getInstance();
      final hash = prefs.getString(key);
      if (hash == null || hash.isEmpty) return false;
      return hashPin(inputPin) == hash;
    } catch (e) {
      debugPrint('Failed to verify PIN: $e');
      return false;
    }
  }

  /// Xóa mã PIN (Dùng khi bỏ bảo vệ)
  static Future<bool> clearPin(String? accountId) async {
    try {
      final key = await _scopedKey(accountId);
      if (key == null) return false;
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove(key);
    } catch (e) {
      debugPrint('Failed to clear PIN: $e');
      return false;
    }
  }
}
