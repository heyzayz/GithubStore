import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
        // 卡片尺寸固定（宽高不随窗口变大而拉伸）：窗口越宽自动排更多列。
        return SliverGrid(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 300,
            mainAxisExtent: 166,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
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
    final task = state.taskOf(sub);
    final card = AppCard(
      sub: sub,
      task: task,
      sending: state.isSending(sub.id),
      onEdit: () => _openEdit(context, state, sub),
      onDelete: () => state.removeSubscription(sub.id),
      onDownload: () => _sendDownload(context, state, sub),
      onIgnore: () => state.ignoreCurrentVersion(sub.id),
      onPauseTask: task == null
          ? null
          : () => _taskAction(context, () => state.pauseTask(task.taskId)),
      onResumeTask: task == null
          ? null
          : () => _taskAction(context, () => state.startTask(task.taskId)),
      onOpenTaskFile: task == null
          ? null
          : () => _taskAction(context, () => state.openTaskFile(task)),
      onOpenTaskFolder: task == null
          ? null
          : () => _taskAction(context, () => state.openTaskFolder(task)),
      onRemoveTask: task == null
          ? null
          : () async {
              final msg = await state.removeTask(task.taskId);
              if (msg != null && msg.isNotEmpty && context.mounted) {
                BannerService.instance.show(msg, type: BannerType.error);
              }
            },
    );
    if (state.sortMode != 'custom') return card;
    return LongPressDraggable<String>(
      data: sub.id,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: 0.85,
          child: SizedBox(width: 290, height: 166, child: card),
        ),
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

  /// 执行下载任务操作（主页卡片上的暂停 / 继续 / 打开 / 删除），失败用红色横幅提示。
  Future<void> _taskAction(
      BuildContext context, Future<String?> Function() action) async {
    final msg = await action();
    if (msg != null && msg.isNotEmpty && context.mounted) {
      BannerService.instance.show(msg, type: BannerType.error);
    }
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
