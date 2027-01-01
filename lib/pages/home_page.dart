import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/download_task.dart';
import '../models/subscription.dart';
import '../services/app_state.dart';
import '../services/banner_service.dart';
import '../services/tray_controller.dart';
import '../theme.dart';
import '../widgets/app_card.dart';
import '../widgets/banner_view.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/subscription_dialog.dart';
import 'downloads_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _searchCtrl = TextEditingController();
  String _keyword = '';
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _tab = TrayController.instance.selectedTab.value;
    TrayController.instance.selectedTab.addListener(_onTrayTab);
    _searchCtrl.addListener(() {
      setState(() => _keyword = _searchCtrl.text.trim().toLowerCase());
    });
  }

  void _onTrayTab() {
    if (mounted) {
      setState(() => _tab = TrayController.instance.selectedTab.value);
    }
  }

  @override
  void dispose() {
    TrayController.instance.selectedTab.removeListener(_onTrayTab);
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final filtered = state.sortedSubscriptions.where((s) {
      if (_keyword.isEmpty) return true;
      return s.displayName.toLowerCase().contains(_keyword) ||
          (s.lastAssetName ?? '').toLowerCase().contains(_keyword);
    }).toList();

    final okCount = state.subscriptions.where((s) => s.status == 'ok').length;
    final errorCount =
        state.subscriptions.where((s) => s.status == 'error').length;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.bgStart, AppTheme.bgEnd],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _topBar(context, state),
                  Expanded(
                    child: _tab == 0
                        ? _appsBody(context, state, filtered, okCount, errorCount)
                        : const DownloadsPage(),
                  ),
                ],
              ),
              const Positioned(top: 72, right: 24, child: BannerView()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, AppState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Image.asset(
              'assets/icons/tray_icon.png',
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 12),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('GithubStore',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary)),
              Text('GitHub 开源应用 Release 追踪',
                  style:
                      TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            ],
          ),
          const Spacer(),
          _tabSwitcher(),
          const Spacer(),
          _topAction(
            context,
            icon: Icons.settings,
            label: '设置',
            onTap: () => _openSettings(context, state),
          ),
          const SizedBox(width: 12),
          _topAction(
            context,
            icon: Icons.refresh,
            label: '检查更新',
            primary: true,
            onTap: state.loading ? null : () => state.refreshAll(),
          ),
        ],
      ),
    );
  }

  Widget _tabSwitcher() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          _tabButton(0, Icons.apps, '我的应用'),
          _tabButton(1, Icons.downloading, '下载管理'),
        ],
      ),
    );
  }

  Widget _tabButton(int index, IconData icon, String label) {
    final selected = _tab == index;
    return GestureDetector(
      onTap: () {
        setState(() => _tab = index);
        TrayController.instance.selectedTab.value = index;
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 16, color: selected ? Colors.white : AppTheme.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool primary = false,
  }) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: primary
          ? null
          : ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppTheme.textPrimary,
              side: const BorderSide(color: AppTheme.border),
            ),
    );
  }

  Widget _appsBody(
    BuildContext context,
    AppState state,
    List<Subscription> filtered,
    int okCount,
    int errorCount,
  ) {
    return CustomScrollView(
      slivers: [
        if (state.ongoingTasks.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            sliver: SliverToBoxAdapter(
              child: _downloadStrip(state, state.ongoingTasks),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          sliver: SliverToBoxAdapter(
            child: _summaryBar(context, state, filtered.length, okCount, errorCount),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          sliver: _grid(context, state, filtered),
        ),
      ],
    );
  }

  Widget _summaryBar(
    BuildContext context,
    AppState state,
    int shown,
    int okCount,
    int errorCount,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.apps, color: AppTheme.primary, size: 20),
          const SizedBox(width: 10),
          Text(
            '共 $shown 个应用',
            style: const TextStyle(
                fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
          const SizedBox(width: 16),
          Text('$okCount 个最新',
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
          const SizedBox(width: 16),
          Text('$errorCount 个待复查',
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
          const Spacer(),
          _sortSelector(state),
          const SizedBox(width: 12),
          SizedBox(
            width: 220,
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                hintText: '搜索应用名或仓库…',
                prefixIcon: Icon(Icons.search, size: 18),
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            onPressed: () => _openAdd(context, state),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('添加应用'),
          ),
        ],
      ),
    );
  }

  /// 主页下载进度条：显示进行中 / 已暂停任务的综合进度，可一键切到下载管理。
  Widget _downloadStrip(AppState state, List<DownloadTask> tasks) {
    final activeCount =
        tasks.where((t) => t.status == DownloadStatus.active).length;
    var totalSize = 0;
    var doneSize = 0.0;
    var sumProgress = 0.0;
    for (final t in tasks) {
      final p = t.progress.clamp(0, 100) / 100;
      sumProgress += p;
      if (t.fileSize > 0) {
        totalSize += t.fileSize;
        doneSize += t.fileSize * p;
      }
    }
    final overall = totalSize > 0
        ? doneSize / totalSize
        : (tasks.isEmpty ? 0.0 : sumProgress / tasks.length);
    final pct = (overall.clamp(0.0, 1.0) * 100);
    final first = tasks.first;
    final title = tasks.length == 1
        ? '${activeCount > 0 ? '正在下载' : '已暂停'}：${first.name}'
        : activeCount > 0
            ? '$activeCount 个任务下载中（共 ${tasks.length} 个）'
            : '${tasks.length} 个任务已暂停';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            activeCount > 0 ? Icons.downloading : Icons.pause_circle_outline,
            color: activeCount > 0 ? AppTheme.primary : Colors.orange,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: overall.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: AppTheme.bgStart,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${pct.toStringAsFixed(0)}%',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () {
              setState(() => _tab = 1);
              TrayController.instance.selectedTab.value = 1;
            },
            child: const Text('下载管理'),
          ),
        ],
      ),
    );
  }

  Widget _sortSelector(AppState state) {
    return SizedBox(
      width: 150,
      child: DropdownButtonFormField<String>(
        initialValue: state.sortMode,
        isDense: true,
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          border: OutlineInputBorder(),
        ),
        items: const [
          DropdownMenuItem(value: 'time', child: Text('按更新时间')),
          DropdownMenuItem(value: 'custom', child: Text('自定义排序')),
        ],
        onChanged: (v) {
          if (v != null) state.setSortMode(v);
        },
      ),
    );
  }

  Widget _grid(BuildContext context, AppState state, List<Subscription> subs) {
    if (subs.isEmpty) {
      return SliverToBoxAdapter(child: _emptyState(context, state));
    }
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final crossCount = width >= 1200
            ? 4
            : width >= 800
                ? 2
                : 1;
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossCount,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            // 卡片内需要容纳下载进度条（时间 + 百分比 + 5px 进度条），
            // 列数多时适当加高卡片，避免内容溢出。
            childAspectRatio: crossCount == 4
                ? 1.7
                : crossCount == 2
                    ? 2.0
                    : 2.1,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => _buildCard(context, state, subs[i]),
            childCount: subs.length,
          ),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, AppState state, Subscription sub) {
    final card = AppCard(
      sub: sub,
      task: state.taskOf(sub),
      onEdit: () => _openEdit(context, state, sub),
      onDelete: () => state.removeSubscription(sub.id),
      onDownload: () => _sendDownload(context, state, sub),
      onIgnore: () => state.ignoreCurrentVersion(sub.id),
    );
    if (state.sortMode != 'custom') return card;
    return LongPressDraggable<String>(
      data: sub.id,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(opacity: 0.85, child: SizedBox(width: 190, child: card)),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: DragTarget<String>(
        onAcceptWithDetails: (detail) => state.reorder(detail.data, sub.id),
        builder: (context, candidate, rejected) {
          final hovering = candidate.isNotEmpty;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: hovering
                  ? Border.all(color: AppTheme.primary, width: 2)
                  : Border.all(color: Colors.transparent, width: 2),
            ),
            child: card,
          );
        },
      ),
    );
  }

  Widget _emptyState(BuildContext context, AppState state) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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
          const Text('还没有订阅任何应用',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary)),
          const SizedBox(height: 8),
          const Text('添加 GitHub 仓库链接，自动追踪最新 Release 与下载资源',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => _openAdd(context, state),
            icon: const Icon(Icons.add),
            label: const Text('添加第一个应用'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAdd(BuildContext context, AppState state) async {
    final result = await showDialog<
        ({String url, String pattern, PostAction action, String moveDir, String runArgs, bool prerelease})>(
      context: context,
      builder: (_) => const SubscriptionDialog(),
    );
    if (result == null || !context.mounted) return;
    final error = await state.addSubscription(
      result.url,
      result.pattern,
      postAction: result.action,
      moveDir: result.moveDir,
      runArgs: result.runArgs,
      prerelease: result.prerelease,
    );
    if (!context.mounted) return;
    BannerService.instance.show(
      error ?? '订阅已添加并完成查询',
      type: error != null ? BannerType.error : BannerType.info,
    );
  }

  Future<void> _openEdit(
      BuildContext context, AppState state, Subscription sub) async {
    final result = await showDialog<
        ({String url, String pattern, PostAction action, String moveDir, String runArgs, bool prerelease})>(
      context: context,
      builder: (_) => SubscriptionDialog(initial: sub),
    );
    if (result == null || !context.mounted) return;
    final error = await state.editSubscription(
      sub.id,
      result.url,
      result.pattern,
      postAction: result.action,
      moveDir: result.moveDir,
      runArgs: result.runArgs,
      prerelease: result.prerelease,
    );
    if (!context.mounted) return;
    BannerService.instance.show(
      error ?? '订阅已更新',
      type: error != null ? BannerType.error : BannerType.info,
    );
  }

  Future<void> _sendDownload(
      BuildContext context, AppState state, Subscription sub) async {
    final error = await state.sendToDownloader(sub);
    if (!context.mounted) return;
    BannerService.instance.show(
      error ?? '已发送到 Ghost Downloader 开始下载',
      type: error != null ? BannerType.error : BannerType.info,
    );
  }

  Future<void> _openSettings(BuildContext context, AppState state) async {
    await showDialog(
      context: context,
      builder: (_) => const SettingsDialog(),
    );
  }
}
