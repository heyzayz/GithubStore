import 'package:flutter/services.dart';

/// 与 Windows runner 原生通道通信：窗口显隐、退出、开机自启注册表读写。
class DesktopBridge {
  static const MethodChannel _channel = MethodChannel('github_store/desktop');

  Future<void> showWindow() async {
    try {
      await _channel.invokeMethod('showWindow');
    } catch (_) {}
  }

  Future<void> hideWindow() async {
    try {
      await _channel.invokeMethod('hideWindow');
    } catch (_) {}
  }

  Future<void> quitApp() async {
    try {
      await _channel.invokeMethod('quitApp');
    } catch (_) {}
  }

  Future<bool> readAutostart() async {
    try {
      final v = await _channel.invokeMethod<bool>('readAutostart');
      return v ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutostart(bool enabled) async {
    try {
      await _channel.invokeMethod('setAutostart', {'enabled': enabled});
    } catch (_) {}
  }
}
