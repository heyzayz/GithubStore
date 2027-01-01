import 'dart:io';

/// Ghost Downloader 任务状态。
enum DownloadStatus { active, paused, completed, failed, unknown }

/// 一条 ghd 下载任务（对应 `ghd tasks` 输出）。
class DownloadTask {
  final String taskId;
  final String name;
  final String rawStatus;
  final double progress;
  final int fileSize;
  final String? outputFolder;
  final String? error;
  final List<String> files;

  const DownloadTask({
    required this.taskId,
    required this.name,
    required this.rawStatus,
    this.progress = 0,
    this.fileSize = 0,
    this.outputFolder,
    this.error,
    this.files = const [],
  });

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
        taskId: (json['taskId'] ?? json['task_id'] ?? json['id'] ?? '').toString(),
        name: (json['name'] ?? '未知任务').toString(),
        rawStatus: (json['status'] ?? 'unknown').toString(),
        progress: (json['progress'] as num?)?.toDouble() ?? 0,
        fileSize: ((json['fileSize'] ?? json['file_size'] ?? 0) as num).toInt(),
        outputFolder: json['outputFolder'] ?? json['output_folder'],
        error: json['error'],
        files: ((json['files'] as List<dynamic>?) ?? [])
            .map((e) => e.toString())
            .toList(),
      );

  DownloadStatus get status {
    final s = rawStatus.toLowerCase();
    if (s == 'completed' || s == 'done' || s == 'finished' || s == 'complete') {
      return DownloadStatus.completed;
    }
    if (s == 'paused' || s == 'hold' || s == 'stopped') {
      return DownloadStatus.paused;
    }
    if (s == 'failed' || s == 'error' || s == 'canceled' || s == 'cancelled') {
      return DownloadStatus.failed;
    }
    if (s == 'downloading' ||
        s == 'active' ||
        s == 'working' ||
        s == 'queue' ||
        s == 'queued' ||
        s == 'waiting' ||
        s == 'running') {
      return DownloadStatus.active;
    }
    return DownloadStatus.unknown;
  }

  /// 优先使用 ghd 返回的文件路径；相对路径按输出目录拼接；否则按 outputFolder + name 拼接。
  String? get fullPath {
    final dir = outputFolder?.trim();
    if (files.isNotEmpty && files.first.trim().isNotEmpty) {
      final f = files.first.trim();
      final isAbs = f.startsWith('/') ||
          f.startsWith('\\') ||
          RegExp(r'^[A-Za-z]:[\\/]').hasMatch(f);
      if (isAbs) return f;
      if (dir != null && dir.isNotEmpty) {
        return '$dir${Platform.pathSeparator}$f';
      }
      return f;
    }
    if (dir == null || dir.isEmpty) return null;
    return '$dir${Platform.pathSeparator}$name';
  }

  String get sizeText {
    if (fileSize <= 0) return '未知大小';
    final mb = fileSize / 1024 / 1024;
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(2)} GB';
    return '${mb.toStringAsFixed(2)} MB';
  }

  String get statusText {
    switch (status) {
      case DownloadStatus.active:
        return '下载中';
      case DownloadStatus.paused:
        return '已暂停';
      case DownloadStatus.completed:
        return '已完成';
      case DownloadStatus.failed:
        return '失败';
      case DownloadStatus.unknown:
        return rawStatus.isEmpty ? '未知' : rawStatus;
    }
  }
}
