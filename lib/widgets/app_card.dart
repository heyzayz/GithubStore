import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/download_task.dart';
import '../models/subscription.dart';
import '../services/banner_service.dart';
import '../theme.dart';
import '../utils/format.dart';

class AppCard extends StatelessWidget {
  final Subscription sub;

  /// 该订阅当前对应的下载任务（用于在卡片上展示下载进度与操作）。
  final DownloadTask? task;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onDownload;
  final VoidCallback onIgnore;

  /// 是否正在查询 Release / 发送下载（发送中禁用按钮，防止重复点击）。
  final bool sending;

  /// 下载任务操作（有任务时显示在卡片底部的操作栏）。
  final VoidCallback? onPauseTask;
  final VoidCallback? onResumeTask;
  final VoidCallback? onOpenTaskFile;
  final VoidCallback? onOpenTaskFolder;
  final VoidCallback? onRemoveTask;

  const AppCard({
    super.key,
    required this.sub,
    this.task,
    this.sending = false,
    required this.onEdit,
    required this.onDelete,
    required this.onDownload,
    required this.onIgnore,
    this.onPauseTask,
    this.onResumeTask,
    this.onOpenTaskFile,
    this.onOpenTaskFolder,
    this.onRemoveTask,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasUpdate = sub.hasUpdate;
    final showDot = sub.hasNew;
    final url = sub.lastAssetUrl;
    final hasUrl = url != null && url.isNotEmpty;
    final latestColor = hasUpdate ? Colors.redAccent : AppTheme.textPrimary;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.max,
        children: [
          SizedBox(
            height: 26,
            child: Row(
              children: [
                if (showDot) ...[
                  const _RedDot(size: 9),
                  const SizedBox(width: 6),
                ],
                CircleAvatar(
                  radius: 12,
                  backgroundColor: AppTheme.primary.withOpacity(0.12),
                  child: Text(
                    sub.owner.isNotEmpty ? sub.owner[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sub.repo,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(
                  width: 26,
                  height: 26,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    tooltip: '更多操作',
                    iconSize: 16,
                    icon: const Icon(Icons.more_horiz,
                        size: 16, color: AppTheme.textSecondary),
                    onSelected: (v) {
                      if (v == 'edit') onEdit();
                      if (v == 'repo') {
                        if (sub.repoUrl.isNotEmpty) _open(sub.repoUrl);
                      }
                      if (v == 'delete') onDelete();
                      if (v == 'ignore') onIgnore();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'edit', child: Text('编辑订阅')),
                      const PopupMenuItem(value: 'ignore', child: Text('忽略当前版本')),
                      PopupMenuItem(
                        value: 'repo',
                        enabled: sub.repoUrl.isNotEmpty,
                        child: const Text('访问项目'),
                      ),
                      const PopupMenuItem(value: 'delete', child: Text('删除订阅')),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _versionBlock(
                  label: '已下载',
                  version: sub.downloadedVersion,
                  time: sub.downloadedAssetUpdatedAt,
                  color: AppTheme.textSecondary,
                  emptyText: '已安装最新版',
                ),
              ),
              Expanded(
                child: _versionBlock(
                  label: '最新',
                  version: sub.lastVersion,
                  time: sub.lastReleaseTime ?? sub.lastAssetUpdatedAt,
                  color: latestColor,
                ),
              ),
            ],
          ),
          if (sub.lastError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                sub.lastError!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.redAccent, fontSize: 10),
              ),
            ),
          if (task != null) ...[
            const SizedBox(height: 6),
            _progressBlock(task!),
          ],
          // 下载 / 任务按钮固定在卡片底部，数据区域保持在上方。
          const Spacer(),
          if (task != null)
            _taskActions(task!)
          else
            _actions(context, hasUrl, url),
        ],
      ),
    );
  }

  /// 卡片底部的下载任务操作栏：开始 / 暂停、打开文件、打开文件夹、删除任务。
  Widget _taskActions(DownloadTask task) {
    final active = task.status == DownloadStatus.active;
    final completed = task.status == DownloadStatus.completed;
    final IconData icon;
    final String label;
    final VoidCallback? primaryAction;
    if (active) {
      icon = Icons.pause;
      label = '暂停';
      primaryAction = onPauseTask;
    } else if (completed) {
      icon = Icons.download;
      label = sending ? '发送中…' : '重新下载';
      primaryAction = sending ? null : onDownload;
    } else {
      icon = Icons.play_arrow;
      label = task.status == DownloadStatus.paused ? '继续' : '开始';
      primaryAction = onResumeTask;
    }
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: primaryAction,
            icon: completed && sending
                ? const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(icon, size: 14),
            label: Text(label, style: const TextStyle(fontSize: 12)),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 6),
              minimumSize: const Size(0, 30),
            ),
          ),
        ),
        const SizedBox(width: 2),
        IconButton(
          tooltip: '打开文件',
          onPressed: onOpenTaskFile,
          icon: const Icon(Icons.open_in_new, size: 15),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        ),
        IconButton(
          tooltip: '打开文件夹',
          onPressed: onOpenTaskFolder,
          icon: const Icon(Icons.folder_open, size: 15),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        ),
        IconButton(
          tooltip: '删除任务（是否删除文件见设置）',
          onPressed: onRemoveTask,
          icon: const Icon(Icons.delete_outline, size: 15),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        ),
      ],
    );
  }

  /// 卡片内下载进度条：状态 + 百分比 + 文件大小 + 进度条。
  Widget _progressBlock(DownloadTask task) {
    final pctValue = task.progress.clamp(0, 100) / 100;
    final percent = '${task.progress.toStringAsFixed(0)}%';
    final Color color;
    final IconData icon;
    final String label;
    switch (task.status) {
      case DownloadStatus.active:
        color = AppTheme.primary;
        icon = Icons.downloading;
        label = '下载中 $percent';
      case DownloadStatus.paused:
        color = Colors.orange;
        icon = Icons.pause_circle_outline;
        label = '已暂停 $percent';
      case DownloadStatus.failed:
        color = Colors.redAccent;
        icon = Icons.error_outline;
        label = '下载失败';
      case DownloadStatus.completed:
        color = Colors.green;
        icon = Icons.check_circle;
        label = '已完成 100%';
      default:
        color = AppTheme.textSecondary;
        icon = Icons.hourglass_bottom;
        label = '${task.statusText} $percent';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: 10,
                  height: 1.2,
                ),
              ),
            ),
            if (task.fileSize > 0)
              Text(
                task.sizeText,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                  height: 1.2,
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: pctValue,
            minHeight: 5,
            color: color,
            backgroundColor: AppTheme.bgStart,
          ),
        ),
      ],
    );
  }

  Widget _versionBlock({
    required String label,
    required String? version,
    required String? time,
    required Color color,
    String? emptyText,
  }) {
    final hasVersion = version != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
              color: AppTheme.textSecondary, fontSize: 11, height: 1.2),
        ),
        const SizedBox(height: 2),
        Text(
          hasVersion ? version : (emptyText ?? '—'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: color, fontWeight: FontWeight.w600, fontSize: 12, height: 1.2),
        ),
        if (hasVersion)
          Text(
            formatBeijingTime(time),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 10, height: 1.2),
          ),
      ],
    );
  }

  Widget _actions(BuildContext context, bool hasUrl, String? url) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: hasUrl && !sending ? onDownload : null,
            icon: sending
                ? const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download, size: 14),
            label: Text(sending ? '发送中…' : '下载',
                style: const TextStyle(fontSize: 12)),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 6),
              minimumSize: const Size(0, 30),
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: '复制链接',
          onPressed: hasUrl && url != null ? () => _copy(context, url) : null,
          icon: const Icon(Icons.copy, size: 15),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        ),
        IconButton(
          tooltip: '打开 Release',
          onPressed: hasUrl && url != null ? () => _open(url) : null,
          icon: const Icon(Icons.open_in_new, size: 15),
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        ),
      ],
    );
  }

  Future<void> _copy(BuildContext context, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    BannerService.instance.show('下载链接已复制到剪贴板');
  }

  Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url));
  }
}

/// 卡片左上角小红点。
class _RedDot extends StatelessWidget {
  final double size;
  const _RedDot({this.size = 9});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Colors.redAccent,
        shape: BoxShape.circle,
      ),
    );
  }
}
