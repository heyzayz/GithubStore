import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/download_task.dart';
import '../services/app_state.dart';
import '../services/banner_service.dart';
import '../theme.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  Timer? _timer;
  static const _pollInterval = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialRefresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initialRefresh() async {
    await _refresh();
    _syncPolling();
  }

  Future<void> _poll() async {
    if (!mounted) return;
    await _refresh();
    _syncPolling();
  }

  Future<void> _refresh() async {
    final state = context.read<AppState>();
    await state.refreshTasks();
    final msg = state.takePostMessage();
    final isError = state.takePostMessageIsError();
    if (msg != null && msg.isNotEmpty && mounted) {
      BannerService.instance.show(
        msg,
        type: isError ? BannerType.error : BannerType.info,
      );
    }
  }

  /// 存在下载中的任务时持续轮询；全部完成后停止轮询。
  void _syncPolling() {
    if (!mounted) return;
    final state = context.read<AppState>();
    if (state.hasActiveTasks && _timer == null) {
      _timer = Timer.periodic(_pollInterval, (_) => _poll());
    } else if (!state.hasActiveTasks && _timer != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final tasks = state.tasks;
    // 数据变化后按需启停轮询（例如从其他页面新发送了任务）。
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncPolling());

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: _summaryBar(context, state, tasks),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: tasks.isEmpty
                ? _emptyState(context, state)
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    itemCount: tasks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _TaskCard(
                      task: tasks[i],
                      onPause: () => _taskAction(() => state.pauseTask(tasks[i].taskId)),
                      onStart: () => _taskAction(() => state.startTask(tasks[i].taskId)),
                      onRemove: () => _remove(state, tasks[i]),
                      onOpenFile: () => _openFile(state, tasks[i]),
                      onOpenFolder: () => _openFolder(state, tasks[i]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _taskAction(Future<String?> Function() action) async {
    final err = await action();
    _syncPolling();
    if (err != null && err.isNotEmpty && mounted) {
      BannerService.instance.show(err, type: BannerType.error);
    }
  }

  Future<void> _remove(AppState state, DownloadTask task) async {
    final msg = await state.removeTask(task.taskId);
    _syncPolling();
    if (msg != null && msg.isNotEmpty && mounted) {
      BannerService.instance.show(msg, type: BannerType.error);
    }
  }

  Future<void> _openFile(AppState state, DownloadTask task) async {
    final err = await state.openTaskFile(task);
    if (err != null && mounted) {
      BannerService.instance.show(err, type: BannerType.error);
    }
  }

  Future<void> _openFolder(AppState state, DownloadTask task) async {
    final err = await state.openTaskFolder(task);
    if (err != null && mounted) {
      BannerService.instance.show(err, type: BannerType.error);
    }
  }

  Widget _summaryBar(
      BuildContext context, AppState state, List<DownloadTask> tasks) {
    final active = tasks.where((t) => t.status == DownloadStatus.active).length;
    final done =
        tasks.where((t) => t.status == DownloadStatus.completed).length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.downloading, color: AppTheme.primary, size: 20),
          const SizedBox(width: 10),
          Text(
            '共 ${tasks.length} 个任务',
            style: const TextStyle(
                fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
          const SizedBox(width: 16),
          Text('$active 下载中',
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 13)),
          const SizedBox(width: 16),
          Text('$done 已完成',
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 13)),
          const Spacer(),
          if (state.tasksError != null)
            Expanded(
              child: Text(
                state.tasksError!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('刷新'),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, AppState state) {
    return ListView(
      children: [
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 60),
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Icon(Icons.inbox,
                    size: 36, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 18),
              const Text('暂无下载任务',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary)),
              const SizedBox(height: 8),
              const Text('在「我的应用」卡片上点击「下载」，任务会发送到 Ghost Downloader',
                  style:
                      TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }
}

class _TaskCard extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback onPause;
  final VoidCallback onStart;
  final VoidCallback onRemove;
  final VoidCallback onOpenFile;
  final VoidCallback onOpenFolder;

  const _TaskCard({
    required this.task,
    required this.onPause,
    required this.onStart,
    required this.onRemove,
    required this.onOpenFile,
    required this.onOpenFolder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completed = task.status == DownloadStatus.completed;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.name,
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _StatusChip(status: task.status, text: task.statusText),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (task.progress.clamp(0, 100)) / 100,
                    minHeight: 8,
                    backgroundColor: AppTheme.bgStart,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${task.progress.toStringAsFixed(0)}%',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(task.sizeText,
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  task.outputFolder ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12),
                ),
              ),
              if (task.status == DownloadStatus.active)
                TextButton.icon(
                  onPressed: onPause,
                  icon: const Icon(Icons.pause, size: 15),
                  label: const Text('暂停'),
                ),
              if (task.status == DownloadStatus.paused ||
                  task.status == DownloadStatus.failed)
                TextButton.icon(
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow, size: 15),
                  label: const Text('开始'),
                ),
              if (completed)
                TextButton.icon(
                  onPressed: onOpenFile,
                  icon: const Icon(Icons.open_in_new, size: 15),
                  label: const Text('打开文件'),
                ),
              TextButton.icon(
                onPressed: onOpenFolder,
                icon: const Icon(Icons.folder_open, size: 15),
                label: const Text('打开文件夹'),
              ),
              IconButton(
                tooltip: '移除任务（是否删除文件见设置）',
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, size: 18),
                color: AppTheme.textSecondary,
              ),
            ],
          ),
          if (task.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                task.error!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final DownloadStatus status;
  final String text;
  const _StatusChip({required this.status, required this.text});

  Color get _color {
    switch (status) {
      case DownloadStatus.active:
        return AppTheme.primary;
      case DownloadStatus.completed:
        return Colors.green;
      case DownloadStatus.paused:
        return Colors.orange;
      case DownloadStatus.failed:
        return Colors.redAccent;
      case DownloadStatus.unknown:
        return AppTheme.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
            color: _color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
