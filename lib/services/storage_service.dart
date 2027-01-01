import 'dart:convert';
import 'dart:io';

import '../models/subscription.dart';

/// 本地持久化：所有设置与订阅保存在软件运行目录下的 `config.json`。
class StorageService {
  static const _configName = 'config.json';

  Map<String, dynamic> _data = {};
  bool _loaded = false;

  File get _configFile => File(
        '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$_configName',
      );

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      if (_configFile.existsSync()) {
        final raw = await _configFile.readAsString();
        if (raw.trim().isNotEmpty) {
          _data = jsonDecode(raw) as Map<String, dynamic>;
        }
      }
    } catch (_) {
      _data = {};
    }
  }

  Future<void> _persist() async {
    await _configFile.writeAsString(
      jsonEncode(_data),
      flush: true,
    );
  }

  Future<String?> getToken() async {
    await _ensureLoaded();
    return _data['token'] as String?;
  }

  Future<void> setToken(String token) async {
    await _ensureLoaded();
    _data['token'] = token.trim();
    await _persist();
  }

  Future<String> getGhdPath() async {
    await _ensureLoaded();
    return (_data['ghd_path'] as String?)?.trim() ?? '';
  }

  Future<void> setGhdPath(String value) async {
    await _ensureLoaded();
    _data['ghd_path'] = value.trim();
    await _persist();
  }

  Future<String> getDownloadDir() async {
    await _ensureLoaded();
    return (_data['download_dir'] as String?)?.trim() ?? '';
  }

  Future<void> setDownloadDir(String value) async {
    await _ensureLoaded();
    _data['download_dir'] = value.trim();
    await _persist();
  }

  Future<bool> getAutoCheck() async {
    await _ensureLoaded();
    return _data['auto_check'] as bool? ?? true;
  }

  Future<void> setAutoCheck(bool value) async {
    await _ensureLoaded();
    _data['auto_check'] = value;
    await _persist();
  }

  Future<String> getSortMode() async {
    await _ensureLoaded();
    final v = _data['sort_mode'];
    return v == 'custom' ? 'custom' : 'time';
  }

  Future<void> setSortMode(String value) async {
    await _ensureLoaded();
    _data['sort_mode'] = value;
    await _persist();
  }

  Future<List<String>> getCustomOrder() async {
    await _ensureLoaded();
    final raw = _data['custom_order'];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    return [];
  }

  Future<void> setCustomOrder(List<String> value) async {
    await _ensureLoaded();
    _data['custom_order'] = value;
    await _persist();
  }

  Future<bool> getAutostart() async {
    await _ensureLoaded();
    return _data['autostart'] as bool? ?? false;
  }

  Future<void> setAutostart(bool value) async {
    await _ensureLoaded();
    _data['autostart'] = value;
    await _persist();
  }

  /// 系统右下角 Toast 通知开关（默认开启）。
  Future<bool> getNotifyEnabled() async {
    await _ensureLoaded();
    return _data['notify_enabled'] as bool? ?? true;
  }

  Future<void> setNotifyEnabled(bool value) async {
    await _ensureLoaded();
    _data['notify_enabled'] = value;
    await _persist();
  }

  /// 移除下载任务时是否同时删除本地文件（默认开启；ghd remove 只会删除未完成文件，已完成文件需由本程序删除）。
  Future<bool> getRemoveTaskDeleteFile() async {
    await _ensureLoaded();
    return _data['remove_task_delete_file'] as bool? ?? true;
  }

  Future<void> setRemoveTaskDeleteFile(bool value) async {
    await _ensureLoaded();
    _data['remove_task_delete_file'] = value;
    await _persist();
  }

  /// 定时检测更新间隔（分钟）；0 表示关闭定时检测。
  Future<int> getCheckIntervalMinutes() async {
    await _ensureLoaded();
    final v = _data['check_interval_minutes'];
    if (v is int) return v;
    return 60;
  }

  Future<void> setCheckIntervalMinutes(int value) async {
    await _ensureLoaded();
    _data['check_interval_minutes'] = value;
    await _persist();
  }

  /// 是否启用下载加速源（默认关闭）。
  Future<bool> getAccelEnabled() async {
    await _ensureLoaded();
    return _data['accel_enabled'] as bool? ?? false;
  }

  Future<void> setAccelEnabled(bool value) async {
    await _ensureLoaded();
    _data['accel_enabled'] = value;
    await _persist();
  }

  /// 用户自定义添加的加速源模板列表。
  Future<List<String>> getCustomAccelSources() async {
    await _ensureLoaded();
    final raw = _data['accel_custom_sources'];
    if (raw is List) {
      return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    return [];
  }

  Future<void> setCustomAccelSources(List<String> value) async {
    await _ensureLoaded();
    _data['accel_custom_sources'] = value;
    await _persist();
  }

  /// 当前选中的加速源模板（空串表示未设置，使用内置第一个）。
  Future<String> getActiveAccelSource() async {
    await _ensureLoaded();
    return (_data['accel_active'] as String?)?.trim() ?? '';
  }

  Future<void> setActiveAccelSource(String value) async {
    await _ensureLoaded();
    _data['accel_active'] = value.trim();
    await _persist();
  }

  Future<List<Subscription>> loadSubscriptions() async {
    await _ensureLoaded();
    final raw = _data['subscriptions'];
    if (raw == null) return [];
    try {
      final list = raw as List<dynamic>;
      return list
          .map((e) => Subscription.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSubscriptions(List<Subscription> items) async {
    await _ensureLoaded();
    _data['subscriptions'] = items.map((e) => e.toJson()).toList();
    await _persist();
  }
}
