import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/download_task.dart';
import '../models/subscription.dart';
import 'accel_service.dart';
import 'desktop_bridge.dart';
import 'github_service.dart';
import 'github_parser.dart';
import 'ghd_service.dart';
import 'notification_service.dart';
import 'post_action_service.dart';
import 'storage_service.dart';

/// 订阅链接 + 模板的实时预览结果。
class PreviewResult {
  final String? matchedName;
  final List<String> candidates;
  final String? error;

  /// 当前 Release 的 Tag 版本号（即 `{version}` 替换值来源）。
  final String? version;

  const PreviewResult({
    this.matchedName,
    this.candidates = const [],
    this.error,
    this.version,
  });
  bool get ok => error == null;
}

/// 应用全局状态：订阅列表、Token、下载器任务、查询与刷新动作。
class AppState extends ChangeNotifier {
  final StorageService _storage = StorageService();
  final PostActionService _postActions = PostActionService();
  GithubService _service;
  GhdService _ghd;

  List<Subscription> _subscriptions = [];
  List<DownloadTask> _tasks = [];
  String? _token;
  bool _loading = false;
  bool _tasksLoading = false;

  String _ghdPath = '';
  String _downloadDir = '';
  bool _autoCheck = true;
  String _sortMode = 'time';
  List<String> _customOrder = [];
  String? _tasksError;
  String? _lastPostMessage;
  bool _lastPostIsError = false;

  bool _autostart = false;
  int _checkIntervalMinutes = 60;
  bool _notifyEnabled = true;
  bool _removeTaskDeleteFile = true;
  Timer? _pollTimer;
  Timer? _taskPollTimer;
  bool _tasksPolling = false;
  Future<void>? _refreshingTasks;
  final Set<String> _sendingIds = {};
  final Set<String> _updateBaseline = {};
  bool _firstRefresh = true;

  // 下载加速源（默认关闭，由用户在设置中开启）
  bool _accelEnabled = false;
  List<String> _customAccelSources = [];
  String _activeAccelSource = defaultAccelSources.first;
  bool _accelTesting = false;
  final Map<String, AccelTestResult> _accelResults = {};

  final NotificationService _notify;
  final DesktopBridge _bridge;

  AppState({NotificationService? notify, DesktopBridge? bridge})
      : _notify = notify ?? NotificationService.instance,
        _bridge = bridge ?? DesktopBridge(),
        _service = GithubService(token: null),
        _ghd = GhdService(ghdPath: '', downloadDir: '');

  List<Subscription> get subscriptions => List.unmodifiable(_subscriptions);
  List<DownloadTask> get tasks => List.unmodifiable(_tasks);
  String? get token => _token;
  bool get loading => _loading;
  bool get tasksLoading => _tasksLoading;
  String get ghdPath => _ghdPath;
  String get downloadDir => _downloadDir;

  /// 下载器路径与保存目录是否都已配置。
  bool get downloaderConfigured =>
      _ghdPath.trim().isNotEmpty && _downloadDir.trim().isNotEmpty;

  /// 未配置时返回提示文案，已配置返回 null。
  String? get downloaderConfigError {
    final pathMissing = _ghdPath.trim().isEmpty;
    final dirMissing = _downloadDir.trim().isEmpty;
    if (pathMissing && dirMissing) {
      return '请先在设置中配置下载器路径与下载保存目录';
    }
    if (pathMissing) return '请先在设置中配置 ghd 下载器路径';
    if (dirMissing) return '请先在设置中配置下载保存目录';
    return null;
  }

  bool get autoCheck => _autoCheck;
  String get sortMode => _sortMode;
  bool get autostart => _autostart;
  int get checkIntervalMinutes => _checkIntervalMinutes;
  bool get notifyEnabled => _notifyEnabled;

  /// 移除下载任务时是否同时删除本地文件（文件不存在则忽略）。
  bool get removeTaskDeleteFile => _removeTaskDeleteFile;

  // ===== 下载加速源 =====

  /// 是否启用下载加速源。
  bool get accelEnabled => _accelEnabled;

  /// 全部可选加速源：内置默认在前，自定义在后。
  List<String> get accelSources =>
      List.unmodifiable([...defaultAccelSources, ..._customAccelSources]);

  /// 当前选中的加速源模板。
  String get activeAccelSource => _activeAccelSource;

  /// 正在测速中。
  bool get accelTesting => _accelTesting;

  /// 某个加速源最近一次测速结果（未测速为 null）。
  AccelTestResult? accelResultOf(String template) => _accelResults[template];

  /// 是否为内置加速源（内置不可删除）。
  bool isBuiltinAccelSource(String template) =>
      defaultAccelSources.contains(template);

  /// 把原始 GitHub 下载链接按当前配置转换成实际下载链接。
  String resolveDownloadUrl(String originalUrl) {
    if (!_accelEnabled) return originalUrl;
    final src = _activeAccelSource.trim();
    if (src.isEmpty) return originalUrl;
    return buildAccelUrl(src, originalUrl);
  }

  Future<void> setAccelEnabled(bool value) async {
    _accelEnabled = value;
    await _storage.setAccelEnabled(value);
    notifyListeners();
  }

  /// 添加自定义加速源；返回错误信息，null 表示成功。
  Future<String?> addAccelSource(String raw) async {
    final t = raw.trim();
    if (t.isEmpty) return '请输入加速源地址';
    if (!t.startsWith('http://') && !t.startsWith('https://')) {
      return '加速源需以 http:// 或 https:// 开头';
    }
    final check = Uri.tryParse(t.replaceAll('{url}', 'https://github.com'));
    if (check == null || check.host.isEmpty) return '加速源格式无效';
    if (accelSources.contains(t)) return '该加速源已存在';
    _customAccelSources = [..._customAccelSources, t];
    await _storage.setCustomAccelSources(_customAccelSources);
    notifyListeners();
    return null;
  }

  Future<void> removeAccelSource(String template) async {
    if (isBuiltinAccelSource(template)) return;
    _customAccelSources =
        _customAccelSources.where((e) => e != template).toList();
    _accelResults.remove(template);
    await _storage.setCustomAccelSources(_customAccelSources);
    if (_activeAccelSource == template) {
      _activeAccelSource = accelSources.first;
      await _storage.setActiveAccelSource(_activeAccelSource);
    }
    notifyListeners();
  }

  Future<void> setActiveAccelSource(String template) async {
    if (!accelSources.contains(template)) return;
    _activeAccelSource = template;
    await _storage.setActiveAccelSource(template);
    notifyListeners();
  }

  /// 对全部加速源并发测速，测速完成后自动选中速度最快的一个。
  Future<void> testAccelSources() async {
    if (_accelTesting) return;
    _accelTesting = true;
    _accelResults.clear();
    notifyListeners();

    final sources = accelSources;
    await Future.wait(sources.map((s) async {
      final r = await AccelService.test(s);
      _accelResults[s] = r;
      notifyListeners();
    }));

    String? fastest;
    double bestKbps = -1;
    int bestMs = 1 << 30;
    for (final s in sources) {
      final r = _accelResults[s];
      if (r == null || !r.ok) continue;
      if (r.kbps > bestKbps ||
          (r.kbps == bestKbps && r.elapsedMs < bestMs)) {
        bestKbps = r.kbps;
        bestMs = r.elapsedMs;
        fastest = s;
      }
    }
    if (fastest != null) {
      _activeAccelSource = fastest;
      await _storage.setActiveAccelSource(fastest);
    }
    _accelTesting = false;
    notifyListeners();
  }

  /// 按当前排序模式返回展示列表：时间序（updated_at 倒序）或自定义顺序。
  List<Subscription> get sortedSubscriptions {
    if (_sortMode == 'custom') {
      final byId = {for (final s in _subscriptions) s.id: s};
      final ordered = _customOrder
          .where(byId.containsKey)
          .map((id) => byId[id]!)
          .toList();
      ordered.addAll(_subscriptions.where((s) => !_customOrder.contains(s.id)));
      return ordered;
    }
    final list = List.of(_subscriptions);
    list.sort((a, b) =>
        _updatedAt(b).compareTo(_updatedAt(a)));
    return list;
  }

  static DateTime _updatedAt(Subscription s) =>
      DateTime.tryParse(s.lastReleaseTime ?? s.lastAssetUpdatedAt ?? '') ??
      DateTime(1970);

  /// 是否还有处于下载中的任务（用于决定是否继续轮询）。
  bool get hasActiveTasks =>
      _tasks.any((t) => t.status == DownloadStatus.active);

  /// 订阅最近一次发送的下载任务（若仍在任务列表中）。
  /// 优先使用持久化的 lastTaskId（任务完成后仍保留，用于继续展示进度与操作），
  /// 兼容旧数据回退到 sentTaskId。
  DownloadTask? taskOf(Subscription sub) {
    final id = sub.lastTaskId ?? sub.sentTaskId;
    if (id == null) return null;
    for (final t in _tasks) {
      if (t.taskId == id) return t;
    }
    return null;
  }

  /// 主页 / 托盘场景下的任务轮询：有已发送任务或下载中的任务时每 2 秒刷新一次。
  void _syncTaskPolling() {
    final configured =
        _ghdPath.trim().isNotEmpty && _downloadDir.trim().isNotEmpty;
    final need = configured &&
        (_subscriptions.any((s) => s.sentTaskId != null) ||
            _tasks.any((t) => t.status == DownloadStatus.active));
    if (need) {
      _taskPollTimer ??= Timer.periodic(const Duration(seconds: 2), (_) async {
        if (_tasksPolling) return;
        _tasksPolling = true;
        try {
          await refreshTasks();
        } finally {
          _tasksPolling = false;
        }
        _syncTaskPolling();
      });
    } else {
      _taskPollTimer?.cancel();
      _taskPollTimer = null;
    }
  }

  Future<void> init() async {
    _token = await _storage.getToken();
    _ghdPath = await _storage.getGhdPath();
    _downloadDir = await _storage.getDownloadDir();
    _autoCheck = await _storage.getAutoCheck();
    _sortMode = await _storage.getSortMode();
    _customOrder = await _storage.getCustomOrder();
    _autostart = await _storage.getAutostart();
    _checkIntervalMinutes = await _storage.getCheckIntervalMinutes();
    _notifyEnabled = await _storage.getNotifyEnabled();
    _removeTaskDeleteFile = await _storage.getRemoveTaskDeleteFile();
    _accelEnabled = await _storage.getAccelEnabled();
    _customAccelSources = await _storage.getCustomAccelSources();
    final storedActive = await _storage.getActiveAccelSource();
    _activeAccelSource =
        accelSources.contains(storedActive) ? storedActive : defaultAccelSources.first;
    _service = GithubService(token: _token);
    _ghd = GhdService(ghdPath: _ghdPath, downloadDir: _downloadDir);
    _subscriptions = await _storage.loadSubscriptions();
    notifyListeners();

    // 有历史任务关联时先拉取一次任务列表，主页卡片才能恢复显示已完成任务的进度与操作。
    if (_subscriptions.any(
        (s) => s.lastTaskId != null || s.sentTaskId != null)) {
      await refreshTasks();
    }

    // 注册表自启项与本地偏好保持一致。
    await _bridge.setAutostart(_autostart);

    // 启动后自动检测订阅更新。
    if (_autoCheck && _subscriptions.isNotEmpty) {
      await refreshAll();
    }
    _firstRefresh = false;
    _startPollTimer();
    _syncTaskPolling();
  }

  /// 取出并清空最近一次下载完成后的动作提示。
  String? takePostMessage() {
    final m = _lastPostMessage;
    _lastPostMessage = null;
    return m;
  }

  /// 最近一次后续动作提示是否为错误（读取后不清空，由 takePostMessage 负责清空）。
  bool takePostMessageIsError() {
    final e = _lastPostIsError;
    _lastPostIsError = false;
    return e;
  }

  /// 校验并保存 Token；返回错误信息，null 表示成功。
  Future<String?> saveToken(String token) async {
    final svc = GithubService(token: token);
    final error = await svc.validateToken(token);
    if (error != null) return error;
    _token = token.trim();
    _service = GithubService(token: _token);
    await _storage.setToken(_token!);
    notifyListeners();
    return null;
  }

  Future<void> clearToken() async {
    _token = null;
    _service = GithubService(token: null);
    await _storage.setToken('');
    notifyListeners();
  }

  /// 保存下载器 / 偏好设置。
  Future<void> saveSettings({
    required String ghdPath,
    required String downloadDir,
    required bool autoCheck,
  }) async {
    _ghdPath = ghdPath.trim();
    _downloadDir = downloadDir.trim();
    _autoCheck = autoCheck;
    _ghd = GhdService(ghdPath: _ghdPath, downloadDir: _downloadDir);
    await _storage.setGhdPath(_ghdPath);
    await _storage.setDownloadDir(_downloadDir);
    await _storage.setAutoCheck(_autoCheck);
    _startPollTimer();
    _syncTaskPolling();
    notifyListeners();
  }

  /// 开关开机自启：写本地偏好并同步注册表。
  Future<void> setAutostart(bool value) async {
    _autostart = value;
    await _storage.setAutostart(value);
    await _bridge.setAutostart(value);
    notifyListeners();
  }

  /// 开关系统右下角 Toast 通知（应用内横幅提醒不受此开关影响）。
  Future<void> setNotifyEnabled(bool value) async {
    _notifyEnabled = value;
    await _storage.setNotifyEnabled(value);
    notifyListeners();
  }

  /// 设置「移除任务时同时删除已下载文件」。
  Future<void> setRemoveTaskDeleteFile(bool value) async {
    _removeTaskDeleteFile = value;
    await _storage.setRemoveTaskDeleteFile(value);
    notifyListeners();
  }

  /// 定时检测更新间隔（分钟），0 表示关闭定时检测。
  Future<void> setCheckIntervalMinutes(int minutes) async {
    _checkIntervalMinutes = minutes;
    await _storage.setCheckIntervalMinutes(minutes);
    _startPollTimer();
    notifyListeners();
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (!_autoCheck || _checkIntervalMinutes <= 0) return;
    _pollTimer = Timer.periodic(
      Duration(minutes: _checkIntervalMinutes),
      (_) => refreshAll(),
    );
  }

  /// 对比上一轮基线，出现新的待关注更新时弹出通知。
  void _detectNewUpdates() {
    final current = _subscriptions.where((s) => s.hasNew).map((s) => s.id).toSet();
    if (!_firstRefresh) {
      final fresh = current.difference(_updateBaseline);
      for (final id in fresh) {
        final sub = _subscriptions.firstWhere((e) => e.id == id);
        if (_notifyEnabled) {
          _notify.show(
            '发现新版本',
            '${sub.displayName} 已有新版本 ${sub.lastVersion ?? ''}'.trim(),
          );
        }
      }
    }
    _updateBaseline
      ..clear()
      ..addAll(current);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _taskPollTimer?.cancel();
    super.dispose();
  }

  /// 解析链接并实时预览匹配的附件名（多个取第一个）。
  Future<PreviewResult> previewMatch(String sourceUrl, String pattern,
      {required bool prerelease}) async {
    final parsed = parseGithubUrl(sourceUrl);
    if (parsed == null) {
      return const PreviewResult(error: '无法解析链接，请输入 owner/repo 或完整 GitHub 链接');
    }
    final probe = Subscription(
      id: 'preview',
      sourceUrl: sourceUrl,
      owner: parsed.owner,
      repo: parsed.repo,
      tag: parsed.tag,
      pattern: pattern.trim(),
      prerelease: prerelease,
    );
    try {
      final release = await _service.fetchRelease(probe);
      final asset = _service.pickAsset(release, pattern.trim());
      final candidates = release.assets.map((a) => a.name).toList();
      return PreviewResult(
        matchedName: asset?.name,
        candidates: candidates,
        error: asset == null ? '未匹配到附件' : null,
        version: release.version,
      );
    } catch (e) {
      return PreviewResult(error: e.toString());
    }
  }

  /// 添加一条订阅；[sourceUrl] 为仓库 / tag 链接，[pattern] 为文件名模板。
  /// 返回错误信息，null 表示成功。
  Future<String?> addSubscription(
    String sourceUrl,
    String pattern, {
    required PostAction postAction,
    required String moveDir,
    required String runArgs,
    required bool prerelease,
  }) async {
    final cfgError = downloaderConfigError;
    if (cfgError != null) return cfgError;
    final parsed = parseGithubUrl(sourceUrl);
    if (parsed == null) return '无法解析链接，请输入 owner/repo 或完整 GitHub 链接';

    final id = '${parsed.owner}/${parsed.repo}/${parsed.tag ?? 'latest'}'
        '_${DateTime.now().microsecondsSinceEpoch}';

    final sub = Subscription(
      id: id,
      sourceUrl: sourceUrl.trim(),
      owner: parsed.owner,
      repo: parsed.repo,
      tag: parsed.tag,
      pattern: pattern.trim(),
      postAction: postAction,
      moveDir: moveDir.trim(),
      runArgs: runArgs.trim(),
      prerelease: prerelease,
      status: 'idle',
    );
    _subscriptions = [..._subscriptions, sub];
    _customOrder = [..._customOrder, id];
    await _storage.setCustomOrder(_customOrder);
    await _persist();
    notifyListeners();
    await refreshOne(sub);
    return null;
  }

  /// 编辑已有订阅的链接、匹配模板与下载完成后动作。
  Future<String?> editSubscription(
    String id,
    String sourceUrl,
    String pattern, {
    required PostAction postAction,
    required String moveDir,
    required String runArgs,
    required bool prerelease,
  }) async {
    final parsed = parseGithubUrl(sourceUrl);
    if (parsed == null) return '无法解析链接，请输入 owner/repo 或完整 GitHub 链接';
    final idx = _subscriptions.indexWhere((e) => e.id == id);
    if (idx < 0) return '订阅不存在';
    final old = _subscriptions[idx];
    final rebuilt = Subscription(
      id: old.id,
      sourceUrl: sourceUrl.trim(),
      owner: parsed.owner,
      repo: parsed.repo,
      tag: parsed.tag,
      pattern: pattern.trim(),
      postAction: postAction,
      moveDir: moveDir.trim(),
      runArgs: runArgs.trim(),
      prerelease: prerelease,
      lastVersion: old.lastVersion,
      lastCheckedAt: old.lastCheckedAt,
      lastAssetName: old.lastAssetName,
      lastAssetUrl: old.lastAssetUrl,
      lastAssetUpdatedAt: old.lastAssetUpdatedAt,
      lastReleaseTime: old.lastReleaseTime,
      lastError: old.lastError,
      status: old.status,
      downloadedVersion: old.downloadedVersion,
      downloadedAssetUpdatedAt: old.downloadedAssetUpdatedAt,
      sentTaskId: old.sentTaskId,
    );
    _subscriptions = [..._subscriptions]..[idx] = rebuilt;
    await _persist();
    notifyListeners();
    await refreshOne(rebuilt);
    return null;
  }

  Future<void> removeSubscription(String id) async {
    _subscriptions = _subscriptions.where((e) => e.id != id).toList();
    _customOrder = _customOrder.where((e) => e != id).toList();
    await _storage.setCustomOrder(_customOrder);
    await _persist();
    notifyListeners();
  }

  /// 忽略当前版本：把最新版本记为已确认基线，不再显示更新红点。
  void ignoreCurrentVersion(String id) {
    final idx = _subscriptions.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final old = _subscriptions[idx];
    final updated = old.copyWith(
      downloadedVersion: old.lastVersion,
      downloadedAssetUpdatedAt: old.lastAssetUpdatedAt,
      clearSentTask: true,
    );
    _subscriptions = [..._subscriptions]..[idx] = updated;
    _persist();
    notifyListeners();
  }

  /// 切换排序模式：`time` 按更新时间，`custom` 自定义拖拽顺序。
  Future<void> setSortMode(String mode) async {
    _sortMode = mode == 'custom' ? 'custom' : 'time';
    await _storage.setSortMode(_sortMode);
    notifyListeners();
  }

  /// 自定义排序：把 [draggedId] 拖动到 [targetId] 所在位置。
  Future<void> reorder(String draggedId, String targetId) async {
    if (draggedId == targetId) return;
    final order = List.of(_customOrder);
    if (!order.contains(draggedId)) order.add(draggedId);
    order.remove(draggedId);
    final targetIdx = order.indexOf(targetId);
    order.insert(targetIdx < 0 ? order.length : targetIdx, draggedId);
    _customOrder = order;
    await _storage.setCustomOrder(_customOrder);
    notifyListeners();
  }

  Future<void> _persist() => _storage.saveSubscriptions(_subscriptions);

  /// 刷新单条订阅：查询 Release -> 按模板匹配附件 -> 写回状态。
  Future<void> refreshOne(Subscription sub) async {
    _updateStatus(sub.id, status: 'loading');
    try {
      final release = await _service.fetchRelease(sub);
      final asset = pickAssetForSubscription(release, sub.pattern);
      // 更新检测用附件更新时间（与已下载基线同一口径）；
      // 卡片展示时间用 GitHub 页面的发布时间（滚动 Tag 则取较晚的更新时间）。
      final assetTime = asset?.updatedAt ?? release.updatedAt;
      final displayTime = resolveReleaseDisplayTime(release, asset) ?? assetTime;
      final matched = asset != null;
      final updated = sub.copyWith(
        lastVersion: release.version,
        lastCheckedAt: DateTime.now().toUtc().toIso8601String(),
        lastAssetName: asset?.name,
        lastAssetUrl: asset?.downloadUrl,
        lastAssetUpdatedAt: assetTime,
        lastReleaseTime: displayTime,
        lastError: matched
            ? null
            : '未匹配到附件：模板「${sub.pattern}」在版本 ${release.version} 中没有同名文件，请编辑订阅修改模板',
        clearError: matched,
        // 匹配失败时清空旧附件，卡片不选中任何资源，避免误下载旧链接。
        clearAsset: !matched,
        status: 'ok',
      );
      _replace(updated);
    } catch (e) {
      _replace(sub.copyWith(status: 'error', lastError: e.toString()));
    }
    await _persist();
    notifyListeners();
  }

  /// 批量刷新全部订阅。
  Future<void> refreshAll() async {
    _loading = true;
    notifyListeners();
    for (final sub in List.of(_subscriptions)) {
      await refreshOne(sub);
    }
    _loading = false;
    _detectNewUpdates();
    notifyListeners();
  }

  /// 把订阅的命中资源发送到 Ghost Downloader 下载。
  /// 每次点击下载都会重新查询最新 Release 并按文件名模板重新匹配附件；
  /// 匹配不到附件时直接返回错误，不会下载旧链接。
  /// 返回错误信息，null 表示已发送。
  Future<String?> sendToDownloader(Subscription sub) async {
    final cfgError = downloaderConfigError;
    if (cfgError != null) return cfgError;
    // 防止重复点击：同一订阅正在查询 Release / 发送到下载器时，忽略后续点击。
    if (_sendingIds.contains(sub.id)) return null;
    _sendingIds.add(sub.id);
    notifyListeners();
    try {
    final current = _subscriptions.firstWhere(
      (e) => e.id == sub.id,
      orElse: () => sub,
    );

    // 1. 每次下载前重新查询最新 Release。
    final ReleaseResult release;
    try {
      release = await _service.fetchRelease(current);
    } catch (e) {
      final failed = current.copyWith(
        status: 'error',
        lastError: '下载前查询 Release 失败：$e',
      );
      _replace(failed);
      await _persist();
      notifyListeners();
      return '查询最新版本失败，无法下载：$e';
    }

    // 2. 严格按文件名模板重新匹配附件。
    final asset = pickAssetForSubscription(release, current.pattern);
    final assetTime = asset?.updatedAt ?? release.updatedAt;
    final displayTime = resolveReleaseDisplayTime(release, asset) ?? assetTime;

    if (asset == null || asset.downloadUrl == null || asset.downloadUrl!.isEmpty) {
      final failed = current.copyWith(
        lastVersion: release.version,
        lastCheckedAt: DateTime.now().toUtc().toIso8601String(),
        lastAssetUpdatedAt: assetTime,
        lastReleaseTime: displayTime,
        clearAsset: true,
        status: 'error',
        lastError: '未匹配到附件：模板「${current.pattern}」在版本 ${release.version} 中没有可下载的文件',
      );
      _replace(failed);
      await _persist();
      notifyListeners();
      return '文件名匹配失败：版本 ${release.version} 中没有匹配「${current.pattern}」的附件，请编辑订阅修改模板或手动选择文件名';
    }

    // 3. 写回最新匹配结果（卡片上的版本、资源、时间同步更新）。
    final matched = current.copyWith(
      lastVersion: release.version,
      lastCheckedAt: DateTime.now().toUtc().toIso8601String(),
      lastAssetName: asset.name,
      lastAssetUrl: asset.downloadUrl,
      lastAssetUpdatedAt: assetTime,
      lastReleaseTime: displayTime,
      status: 'ok',
      clearError: true,
    );
    _replace(matched);
    await _persist();
    notifyListeners();

    // 4. 发送到 ghd 下载。
    final url = resolveDownloadUrl(asset.downloadUrl!);
    try {
      final taskId = await _ghd.addTask(url: url, name: asset.name);
      final updated = matched.copyWith(sentTaskId: taskId, lastTaskId: taskId);
      _replace(updated);
      await _persist();
      notifyListeners();
      await refreshTasks();
      _syncTaskPolling();
      return null;
    } on GhdException catch (e) {
      return e.message;
    } catch (e) {
      return '发送失败：$e';
    }
    } finally {
      _sendingIds.remove(sub.id);
      notifyListeners();
    }
  }

  /// 该订阅是否正在查询 Release / 发送下载（用于禁用按钮并显示「发送中…」）。
  bool isSending(String id) => _sendingIds.contains(id);

  /// 拉取 Ghost Downloader 任务列表，并回填已完成任务的下载基线。
  /// 后台静默刷新，不触发按钮置灰/闪烁；并发调用共享同一次请求。
  Future<void> refreshTasks() {
    final ongoing = _refreshingTasks;
    if (ongoing != null) return ongoing;
    final future = _doRefreshTasks().whenComplete(() {
      _refreshingTasks = null;
    });
    _refreshingTasks = future;
    return future;
  }

  Future<void> _doRefreshTasks() async {
    try {
      _tasks = await _ghd.listTasks();
      _tasksError = null;
      await _markCompletedBaseline();
    } on GhdException catch (e) {
      _tasks = [];
      _tasksError = e.message;
    } catch (e) {
      _tasks = [];
      _tasksError = e.toString();
    }
    _tasksLoading = false;
    _syncTaskPolling();
    notifyListeners();
  }

  String? get tasksError => _tasksError;

  /// 已发送任务完成后，记录当前 GitHub 资源版本 / 更新时间作为红点基线，
  /// 并按订阅配置执行下载完成后的动作。
  Future<void> _markCompletedBaseline() async {
    final byId = {for (final t in _tasks) t.taskId: t};
    bool changed = false;
    for (final sub in _subscriptions) {
      final sentId = sub.sentTaskId;
      if (sentId == null) continue;
      final task = byId[sentId];
      if (task == null) continue;
      if (task.status == DownloadStatus.completed) {
        final updated = sub.copyWith(
          downloadedVersion: sub.lastVersion,
          downloadedAssetUpdatedAt: sub.lastAssetUpdatedAt,
          clearSentTask: true,
        );
        _replace(updated);
        changed = true;
        PostActionResult result = const PostActionResult('');
        try {
          result = await _postActions.execute(updated, task);
        } catch (e) {
          result = PostActionResult('执行后续动作失败：$e', ok: false);
        }
        if (result.message.isNotEmpty) {
          _lastPostMessage = result.message;
          _lastPostIsError = !result.ok;
        }
        if (_notifyEnabled) {
          _notify.show(
            '下载完成',
            result.ok ? '${updated.displayName} 已下载完成' : '${updated.displayName}：${result.message}',
          );
        }
      } else if (task.status == DownloadStatus.failed) {
        final updated = sub.copyWith(clearSentTask: true);
        _replace(updated);
        changed = true;
      }
    }
    if (changed) {
      await _persist();
      notifyListeners();
    }
  }

  /// 暂停任务；返回错误信息，null 表示成功。
  Future<String?> pauseTask(String id) async {
    try {
      await _ghd.pause(id);
    } on GhdException catch (e) {
      return e.message;
    }
    await refreshTasks();
    return null;
  }

  /// 开始 / 继续任务；返回错误信息，null 表示成功。
  Future<String?> startTask(String id) async {
    try {
      await _ghd.start(id);
    } on GhdException catch (e) {
      return e.message;
    }
    // 失败任务此前已清除 sentTaskId，重新开始后重新挂上，确保完成后能触发后续动作。
    var subChanged = false;
    for (final s in List.of(_subscriptions)) {
      if (s.lastTaskId == id && s.sentTaskId == null) {
        _replace(s.copyWith(sentTaskId: id));
        subChanged = true;
      }
    }
    if (subChanged) await _persist();
    await refreshTasks();
    return null;
  }

  /// 移除 ghd 任务；开启「同时删除已下载文件」时一并删除本地文件，
  /// 文件不存在则忽略。返回需要提示的失败说明，null 表示成功。
  Future<String?> removeTask(String id) async {
    DownloadTask? target;
    for (final t in _tasks) {
      if (t.taskId == id) {
        target = t;
        break;
      }
    }
    try {
      await _ghd.remove(id);
    } on GhdException catch (e) {
      return e.message;
    }
    String? warning;
    if (_removeTaskDeleteFile) {
      final path = target?.fullPath;
      if (path != null && path.trim().isNotEmpty) {
        warning = await _deleteLocalFile(path);
      }
    }
    // 清理订阅上指向已移除任务的 sentTaskId，避免卡片继续显示旧任务、轮询不停。
    var subChanged = false;
    for (final s in List.of(_subscriptions)) {
      if (s.sentTaskId == id || s.lastTaskId == id) {
        _replace(s.copyWith(clearSentTask: true, clearLastTaskId: true));
        subChanged = true;
      }
    }
    if (subChanged) await _persist();
    await refreshTasks();
    return warning;
  }

  /// 删除本地已下载文件：不存在直接忽略；存在则先结束同名进程并重试删除。
  /// 返回失败说明，null 表示删除成功或文件本就不存在。
  Future<String?> _deleteLocalFile(String rawPath) async {
    final path = rawPath.trim();
    final f = File(path);
    if (!f.existsSync()) return null;
    if (path.toLowerCase().endsWith('.exe')) {
      final name = path.split(RegExp(Platform.isWindows ? r'[/\\]' : '/')).last;
      try {
        await Process.run('taskkill', ['/IM', name, '/T', '/F']);
      } catch (_) {
        // 结束进程失败时由后续删除重试兜底并给出提示。
      }
    }
    for (var i = 0; i < 8; i++) {
      try {
        if (!f.existsSync()) return null;
        f.deleteSync();
        return null;
      } on FileSystemException catch (e) {
        if (i == 7) {
          final reason = e.osError?.message ?? e.message;
          return '任务已移除，但删除本地文件失败：$path（$reason）';
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    return null;
  }

  /// 直接打开已下载的文件。返回错误信息，null 表示成功。
  Future<String?> openTaskFile(DownloadTask task) async {
    final path = task.fullPath;
    if (path == null || !File(path).existsSync()) return '找不到已下载文件';
    try {
      if (path.toLowerCase().endsWith('.exe')) {
        await Process.start(path, const []);
      } else {
        await Process.run('explorer', [path]);
      }
    } catch (e) {
      return '打开文件失败：$e';
    }
    return null;
  }

  /// 在资源管理器中打开文件所在目录，并选中已下载文件。返回错误信息，null 表示成功。
  Future<String?> openTaskFolder(DownloadTask task) async {
    try {
      final path = task.fullPath;
      if (path != null && File(path).existsSync()) {
        await Process.run('explorer', ['/select,$path']);
        return null;
      }
      final dir = task.outputFolder ?? '';
      if (dir.isEmpty) return '找不到下载目录';
      await Process.run('explorer', [dir]);
    } catch (e) {
      return '打开文件夹失败：$e';
    }
    return null;
  }

  void _updateStatus(String id, {required String status}) {
    _subscriptions = _subscriptions
        .map((e) => e.id == id ? e.copyWith(status: status) : e)
        .toList();
  }

  void _replace(Subscription updated) {
    _subscriptions = _subscriptions
        .map((e) => e.id == updated.id ? updated : e)
        .toList();
  }
}
