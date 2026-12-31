import 'package:tray_manager/tray_manager.dart';

import 'desktop_bridge.dart';
import 'tray_controller.dart';

/// 初始化系统托盘图标与右键菜单：我的应用 / 下载管理 / 退出。
class TrayService {
  TrayService._();
  static final TrayService instance = TrayService._();

  TrayIcon? _tray;
  final DesktopBridge _bridge = DesktopBridge();

  /// 托盘图标句柄，保留以避免 Dart 侧包装对象被回收。
  TrayIcon? get tray => _tray;

  Future<void> init() async {
    final tray = TrayIcon.create();
    if (tray == null) return;
    _tray = tray;

    tray.icon = ImageAsset.fromAsset('assets/icons/tray_icon.png');
    tray.setTooltip('GithubStore');

    tray.addListener((event) {
      if (event is TrayIconClickedEvent) {
        _bridge.showWindow();
      }
    });

    final menu = Menu.create();
    if (menu != null) {
      final apps = MenuItem.createWithLabelAndType('我的应用', MenuItemType.normal);
      apps?.addListener((event) {
        if (event is MenuItemClickedEvent) {
          TrayController.instance.showApps();
          _bridge.showWindow();
        }
      });

      final downloads =
          MenuItem.createWithLabelAndType('下载管理', MenuItemType.normal);
      downloads?.addListener((event) {
        if (event is MenuItemClickedEvent) {
          TrayController.instance.showDownloads();
          _bridge.showWindow();
        }
      });

      final exit = MenuItem.createWithLabelAndType('退出', MenuItemType.normal);
      exit?.addListener((event) {
        if (event is MenuItemClickedEvent) _bridge.quitApp();
      });

      if (apps != null) menu.addItem(apps);
      if (downloads != null) menu.addItem(downloads);
      menu.addSeparator();
      if (exit != null) menu.addItem(exit);

      tray.setContextMenu(menu);
    }

    tray.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
    tray.setVisible(true);
  }
}
