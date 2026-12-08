import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:system_tray/system_tray.dart';
import 'package:window_manager/window_manager.dart';
import '../core/l10n/current_l10n.dart';

class DesktopTrayManager {
  static final SystemTray _systemTray = SystemTray();

  static Future<void> initialize() async {
    if (kIsWeb) return;
    if (!io.Platform.isMacOS &&
        !io.Platform.isWindows &&
        !io.Platform.isLinux) {
      return;
    }

    try {
      // Determine correct icon format depending on OS
      final String iconPath = io.Platform.isWindows
          ? 'assets/app_icon.ico'
          : 'assets/tray_icon.png';

      await _systemTray.initSystemTray(
        title: "",
        iconPath: iconPath,
        toolTip: "ViVi Chat",
      );

      // Handle events: Clicking tray icon restores window, right-clicking opens menu
      _systemTray.registerSystemTrayEventHandler((eventName) async {
        if (eventName == "leftMouseUp") {
          await windowManager.show();
          await windowManager.focus();
        } else if (eventName == "rightMouseUp") {
          await _systemTray.popUpContextMenu();
        }
      });

      final menu = [
        MenuItem(
          label: currentL10n().openAppTitle,
          onClicked: () async {
            await windowManager.show();
            await windowManager.focus();
          },
        ),
        MenuSeparator(),
        MenuItem(
          label: currentL10n().exit,
          onClicked: () async {
            // Terminate app completely, bypassing preventClose
            io.exit(0);
          },
        ),
      ];

      await _systemTray.setContextMenu(menu);
    } catch (e) {
      debugPrint('Failed to initialize System Tray: $e');
    }
  }
}
