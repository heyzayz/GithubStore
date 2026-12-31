import 'package:windows_notification/notification_message.dart';
import 'package:windows_notification/windows_notification.dart';

/// Windows 右下角 Toast 通知：有更新、下载完成时提醒。
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final WindowsNotification _win =
      WindowsNotification(applicationId: 'GithubStore');
  bool _ready = false;

  Future<void> init() async {
    try {
      await _win.init();
      await _win.initNotificationCallBack(null);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<void> show(String title, String body) async {
    if (!_ready) return;
    try {
      final msg = NotificationMessage.fromPluginTemplate(
        DateTime.now().microsecondsSinceEpoch.toString(),
        title,
        body,
      );
      await _win.showNotificationPluginTemplate(msg);
    } catch (_) {}
  }
}
