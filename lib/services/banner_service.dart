import 'dart:async';

import 'package:flutter/foundation.dart';

/// 横幅提醒类型：普通信息用主题色，错误用红色。
enum BannerType { info, error }

class BannerMessage {
  final String text;
  final BannerType type;
  BannerMessage(this.text, this.type);
}

/// 应用内顶部横幅提醒：替代底部 SnackBar，自动关闭、可手动关闭。
/// 全局单例，界面侧监听 [current] 渲染。
class BannerService extends ChangeNotifier {
  BannerService._();
  static final BannerService instance = BannerService._();

  BannerMessage? current;
  Timer? _timer;

  /// 弹出一条横幅；[type] 决定配色，普通为主题色，错误为红色。
  void show(String text, {BannerType type = BannerType.info}) {
    _timer?.cancel();
    current = BannerMessage(text, type);
    notifyListeners();
    _timer = Timer(const Duration(seconds: 4), hide);
  }

  void hide() {
    _timer?.cancel();
    current = null;
    notifyListeners();
  }
}
