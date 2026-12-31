import 'package:flutter/foundation.dart';

/// 托盘菜单与主界面页签之间的共享状态。
class TrayController extends ChangeNotifier {
  TrayController._();
  static final TrayController instance = TrayController._();

  /// 当前主界面页签：0 我的应用，1 下载管理。
  final ValueNotifier<int> selectedTab = ValueNotifier(0);

  void showApps() => selectedTab.value = 0;

  void showDownloads() => selectedTab.value = 1;
}
