/// 订阅类型：按固定 Tag、按最新 Release，或仓库默认（自动回退 releases）。
enum ReleaseMode { tag, latest, releases }

/// 下载完成后的后续动作。
enum PostAction {
  /// 什么都不做。
  none,

  /// 直接运行下载到的程序。
  run,

  /// 移动到指定目录（保留原文件名）或直接替换指定的完整文件路径；
  /// 覆盖前先结束占用目标文件的进程。
  move,

  /// 打开下载所在目录。
  openFolder,

  /// 将 zip 压缩包整体解压到目标目录（单层顶层文件夹会自动去掉，避免多余嵌套）。
  extractAll,

  /// 将压缩包内唯一的 exe 解压到目标目录（保留原文件名）。
  extractExe,

  /// 将压缩包内唯一的 exe 解压到指定文件路径（可自动改名为目标文件名）。
  extractExeToPath,
}

extension PostActionX on PostAction {
  String get id => switch (this) {
        PostAction.none => 'none',
        PostAction.run => 'run',
        PostAction.move => 'move',
        PostAction.openFolder => 'openFolder',
        PostAction.extractAll => 'extractAll',
        PostAction.extractExe => 'extractExe',
        PostAction.extractExeToPath => 'extractExeToPath',
      };

  static PostAction fromId(String? value) => switch (value) {
        'run' => PostAction.run,
        'move' => PostAction.move,
        'openFolder' => PostAction.openFolder,
        'extractAll' => PostAction.extractAll,
        'extractExe' => PostAction.extractExe,
        'extractExeToPath' => PostAction.extractExeToPath,
        _ => PostAction.none,
      };
}

/// 一条订阅配置：GitHub 仓库地址（可选固定 tag）+ 文件名匹配规则。
class Subscription {
  final String id;

  /// 原始填写链接，例如：
  /// https://github.com/libnyanpasu/clash-nyanpasu/releases/tag/pre-release
  /// https://github.com/CKopoer/BiliSail
  /// https://github.com/clash-verge-rev/clash-verge-rev/releases
  final String sourceUrl;

  /// 解析出的 owner / repo。
  final String owner;
  final String repo;

  /// 固定 tag，为空表示跟随最新 Release。
  final String? tag;

  /// 文件名匹配模板，例如：
  /// `BiliSail-{version}-windows-x64.exe`
  /// 或具体文件名 `Clash.Nyanpasu_2.1.0_x64-setup.exe`。
  final String pattern;

  /// 下载完成后的动作。
  final PostAction postAction;

  /// 后续动作的目标路径：移动动作的目标目录 / 完整文件路径，
  /// 或 zip 解压动作的目标目录 / 完整 exe 文件路径。
  final String moveDir;

  /// 运行程序时附加的命令行参数，例如 `/S /R`。
  final String runArgs;

  /// 是否追踪预发布版（Pre-release）；false 只取最新稳定版。
  final bool prerelease;

  /// 最近一次查询到的版本号（tag_name）。
  final String? lastVersion;

  /// 最近一次查询到的 Release 发布时间 / 资源更新时间（UTC ISO）。
  final String? lastCheckedAt;

  /// 最近命中的附件名称。
  final String? lastAssetName;

  /// 最近命中附件的下载链接。
  final String? lastAssetUrl;

  /// 最近命中附件的更新时间（UTC ISO）。用于更新检测（与已下载基线比较）。
  final String? lastAssetUpdatedAt;

  /// 卡片「最新」处展示的更新时间（UTC ISO）：
  /// 普通发布取 Release 发布时间，滚动 Tag 取附件 / Release 更新时间中较晚者。
  final String? lastReleaseTime;

  /// 最近一次查询错误信息。
  final String? lastError;

  /// 查询状态：loading / ok / error。
  final String status;

  /// 上次成功发送到下载器并已完成的版本号（红点基线）。
  final String? downloadedVersion;

  /// 上次已下载资源的 GitHub 更新时间（UTC ISO）。
  final String? downloadedAssetUpdatedAt;

  /// 已发送到下载器、尚未确认完成的任务 ID（ghd taskId）。
  final String? sentTaskId;

  /// 最近一次发送到下载器的任务 ID（持久化）。任务完成后仍保留，
  /// 用于主页卡片继续展示 100% 进度条与任务操作（打开 / 打开文件夹 / 删除等）。
  final String? lastTaskId;

  const Subscription({
    required this.id,
    required this.sourceUrl,
    required this.owner,
    required this.repo,
    required this.pattern,
    this.tag,
    this.postAction = PostAction.none,
    this.moveDir = '',
    this.runArgs = '',
    this.prerelease = false,
    this.lastVersion,
    this.lastCheckedAt,
    this.lastAssetName,
    this.lastAssetUrl,
    this.lastAssetUpdatedAt,
    this.lastReleaseTime,
    this.lastError,
    this.status = 'idle',
    this.downloadedVersion,
    this.downloadedAssetUpdatedAt,
    this.sentTaskId,
    this.lastTaskId,
  });

  ReleaseMode get mode =>
      tag != null && tag!.isNotEmpty ? ReleaseMode.tag : ReleaseMode.latest;

  /// 解析 ISO 时间字符串为 UTC DateTime，失败返回 null。
  static DateTime? _parseUtc(String? iso) {
    if (iso == null) return null;
    final s = iso.trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s)?.toUtc();
  }

  /// 当前最新资源时间是否晚于上次已下载基线时间。
  /// 用于滚动 Tag（如 pre-release / latest）只刷新构建、版本号不变的场景。
  bool get _latestTimeNewer {
    final latest = _parseUtc(lastAssetUpdatedAt);
    final base = _parseUtc(downloadedAssetUpdatedAt);
    if (latest == null || base == null) return false;
    return latest.isAfter(base);
  }

  /// 相对已下载基线，当前是否有新的版本更新（用于最新版本标红）。
  bool get hasUpdate =>
      downloadedVersion != null &&
      lastVersion != null &&
      (lastVersion != downloadedVersion || _latestTimeNewer);

  /// 是否需要展示红点：从未下载过，或已下载基线之后又有新版本（版本号或更新时间变化）。
  bool get hasNew =>
      lastVersion != null &&
      (downloadedVersion == null ||
          downloadedVersion != lastVersion ||
          _latestTimeNewer);

  Subscription copyWith({
    String? lastVersion,
    String? lastCheckedAt,
    String? lastAssetName,
    String? lastAssetUrl,
    String? lastAssetUpdatedAt,
    String? lastReleaseTime,
    String? lastError,
    bool clearError = false,
    bool clearAsset = false,
    String? status,
    String? downloadedVersion,
    String? downloadedAssetUpdatedAt,
    String? sentTaskId,
    bool clearSentTask = false,
    String? lastTaskId,
    bool clearLastTaskId = false,
    PostAction? postAction,
    String? moveDir,
    String? runArgs,
    bool? prerelease,
  }) {
    return Subscription(
      id: id,
      sourceUrl: sourceUrl,
      owner: owner,
      repo: repo,
      tag: tag,
      pattern: pattern,
      postAction: postAction ?? this.postAction,
      moveDir: moveDir ?? this.moveDir,
      runArgs: runArgs ?? this.runArgs,
      prerelease: prerelease ?? this.prerelease,
      lastVersion: lastVersion ?? this.lastVersion,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      lastAssetName: clearAsset ? null : (lastAssetName ?? this.lastAssetName),
      lastAssetUrl: clearAsset ? null : (lastAssetUrl ?? this.lastAssetUrl),
      lastAssetUpdatedAt: lastAssetUpdatedAt ?? this.lastAssetUpdatedAt,
      lastReleaseTime: lastReleaseTime ?? this.lastReleaseTime,
      lastError: clearError ? null : (lastError ?? this.lastError),
      status: status ?? this.status,
      downloadedVersion: downloadedVersion ?? this.downloadedVersion,
      downloadedAssetUpdatedAt:
          downloadedAssetUpdatedAt ?? this.downloadedAssetUpdatedAt,
      sentTaskId: clearSentTask ? null : (sentTaskId ?? this.sentTaskId),
      lastTaskId: clearLastTaskId ? null : (lastTaskId ?? this.lastTaskId),
    );
  }

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
        id: json['id'] ?? '',
        sourceUrl: json['source_url'] ?? '',
        owner: json['owner'] ?? '',
        repo: json['repo'] ?? '',
        tag: json['tag'],
        pattern: json['pattern'] ?? '',
        postAction: PostActionX.fromId(json['post_action']),
        moveDir: json['move_dir'] ?? '',
        runArgs: json['run_args'] ?? '',
        prerelease: json['prerelease'] == true,
        lastVersion: json['last_version'],
        lastCheckedAt: json['last_checked_at'],
        lastAssetName: json['last_asset_name'],
        lastAssetUrl: json['last_asset_url'],
        lastAssetUpdatedAt: json['last_asset_updated_at'],
        lastReleaseTime: json['last_release_time'],
        lastError: json['last_error'],
        status: json['status'] ?? 'idle',
        downloadedVersion: json['downloaded_version'],
        downloadedAssetUpdatedAt: json['downloaded_asset_updated_at'],
        sentTaskId: json['sent_task_id'],
        lastTaskId: json['last_task_id'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'source_url': sourceUrl,
        'owner': owner,
        'repo': repo,
        'tag': tag,
        'pattern': pattern,
        'post_action': postAction.id,
        'move_dir': moveDir,
        'run_args': runArgs,
        'prerelease': prerelease,
        'last_version': lastVersion,
        'last_checked_at': lastCheckedAt,
        'last_asset_name': lastAssetName,
        'last_asset_url': lastAssetUrl,
        'last_asset_updated_at': lastAssetUpdatedAt,
        'last_release_time': lastReleaseTime,
        'last_error': lastError,
        'status': status,
        'downloaded_version': downloadedVersion,
        'downloaded_asset_updated_at': downloadedAssetUpdatedAt,
        'sent_task_id': sentTaskId,
        'last_task_id': lastTaskId,
      };

  String get displayName => '$owner/$repo';

  /// 项目主页地址（GitHub 仓库）。
  String get repoUrl =>
      owner.isEmpty || repo.isEmpty ? '' : 'https://github.com/$owner/$repo';
}
