import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../theme.dart';

/// 设置对话框：GitHub Token、Ghost Downloader (ghd) 路径与下载目录、下载加速源、自动检测。
class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key});

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _ghdCtrl;
  late final TextEditingController _dirCtrl;
  late final TextEditingController _accelCtrl;
  late bool _autoCheck;
  late bool _autostart;
  late int _intervalMinutes;
  late bool _notifyEnabled;
  bool _saving = false;
  String? _message;
  bool? _ok;
  String? _accelMessage;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _tokenCtrl = TextEditingController(text: state.token ?? '');
    _ghdCtrl = TextEditingController(text: state.ghdPath);
    _dirCtrl = TextEditingController(text: state.downloadDir);
    _accelCtrl = TextEditingController();
    _autoCheck = state.autoCheck;
    _autostart = state.autostart;
    _intervalMinutes = state.checkIntervalMinutes;
    _notifyEnabled = state.notifyEnabled;
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _ghdCtrl.dispose();
    _dirCtrl.dispose();
    _accelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return AlertDialog(
      title: const Text('设置'),
      content: SizedBox(
        width: 520,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.72,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle('GitHub Token'),
                TextField(
                  controller: _tokenCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Personal Access Token（可选）',
                    hintText: 'ghp_xxxxxxxxxxxx，用于提升 API 限额',
                  ),
                ),
                const SizedBox(height: 18),
                _sectionTitle('Ghost Downloader'),
                TextField(
                  controller: _ghdCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ghd 命令行路径',
                    hintText: 'Ghost Downloader 的 ghd.exe 完整路径',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _dirCtrl,
                  decoration: const InputDecoration(
                    labelText: '下载保存目录',
                    hintText: '下载文件保存到的本地目录',
                  ),
                ),
                const SizedBox(height: 18),
                _sectionTitle('下载加速源'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用加速源'),
                  subtitle: const Text('下载 GitHub 资源时自动替换为加速地址'),
                  value: state.accelEnabled,
                  onChanged: (v) async {
                    await context.read<AppState>().setAccelEnabled(v);
                  },
                ),
                for (final src in state.accelSources) _accelTile(state, src),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _accelCtrl,
                        decoration: const InputDecoration(
                          labelText: '添加自定义加速源',
                          hintText: 'https://example.com/{url}',
                        ),
                        onSubmitted: (_) => _addAccelSource(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _addAccelSource(),
                      child: const Text('添加'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: state.accelTesting
                          ? null
                          : () => context.read<AppState>().testAccelSources(),
                      icon: state.accelTesting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.speed, size: 18),
                      label: Text(state.accelTesting ? '测速中…' : '测试速度并选最快'),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        '使用真实 GitHub 发布附件测速（单源 20 秒超时），完成后自动选中速度最快的加速源',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_accelMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _accelMessage!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (!state.accelEnabled)
                  const Text(
                    '加速源已关闭，将直接使用 GitHub 原始下载链接',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                const SizedBox(height: 18),
                _sectionTitle('下载任务'),
                Row(
                  children: [
                    const Expanded(child: Text('移除任务时')),
                    DropdownButton<bool>(
                      value: state.removeTaskDeleteFile,
                      items: const [
                        DropdownMenuItem(
                          value: false,
                          child: Text('仅移除任务（保留已下载文件）'),
                        ),
                        DropdownMenuItem(
                          value: true,
                          child: Text('同时删除已下载文件（不存在则忽略）'),
                        ),
                      ],
                      onChanged: (v) async {
                        if (v == null) return;
                        await context
                            .read<AppState>()
                            .setRemoveTaskDeleteFile(v);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  '默认移除任务时一并删除对应的本地下载文件（包括已完成的 zip 等，ghd 自身只会删未完成文件）；文件不存在时直接忽略。',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 18),
                _sectionTitle('更新检测'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启动后自动检测订阅更新'),
                  value: _autoCheck,
                  onChanged: (v) => setState(() => _autoCheck = v),
                ),
                Row(
                  children: [
                    const Text('定时检测更新'),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: _intervalMinutes,
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('关闭')),
                        DropdownMenuItem(value: 30, child: Text('30 分钟')),
                        DropdownMenuItem(value: 60, child: Text('1 小时')),
                        DropdownMenuItem(value: 120, child: Text('2 小时')),
                      ],
                      onChanged: (v) =>
                          setState(() => _intervalMinutes = v ?? 60),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('开机自动启动（静默到托盘）'),
                  value: _autostart,
                  onChanged: (v) async {
                    setState(() => _autostart = v);
                    await context.read<AppState>().setAutostart(v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('系统通知提醒（右下角 Toast）'),
                  subtitle: const Text('关闭后仅保留应用内横幅提醒'),
                  value: _notifyEnabled,
                  onChanged: (v) async {
                    setState(() => _notifyEnabled = v);
                    await context.read<AppState>().setNotifyEnabled(v);
                  },
                ),
                const SizedBox(height: 12),
                const Center(
                  child: Text(
                    'GithubStore v${AppTheme.appVersion}',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                  ),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _message!,
                    style: TextStyle(
                      color: (_ok ?? false) ? Colors.green : Colors.redAccent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存'),
        ),
      ],
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
            fontSize: 14,
          ),
        ),
      );

  Widget _accelTile(AppState state, String src) {
    final active = state.activeAccelSource == src && state.accelEnabled;
    final selected = state.activeAccelSource == src;
    final r = state.accelResultOf(src);
    final builtin = state.isBuiltinAccelSource(src);
    String? sub;
    Color subColor = AppTheme.textSecondary;
    if (r != null) {
      if (r.ok) {
        sub = '${r.elapsedMs} ms · ${r.kbps.toStringAsFixed(0)} KB/s'
            '${selected ? ' · 当前使用' : ''}';
        subColor = AppTheme.primary;
      } else {
        sub = '测速失败：${r.error}';
        subColor = Colors.redAccent;
      }
    } else if (selected) {
      sub = '当前使用';
      subColor = AppTheme.primary;
    }
    return InkWell(
      onTap: () => context.read<AppState>().setActiveAccelSource(src),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              size: 18,
              color: selected ? AppTheme.primary : AppTheme.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    src,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      style: TextStyle(fontSize: 11, color: subColor),
                    ),
                ],
              ),
            ),
            if (!builtin)
              IconButton(
                tooltip: '删除',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                onPressed: () =>
                    context.read<AppState>().removeAccelSource(src),
              ),
            if (active)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.check_circle, size: 16, color: AppTheme.primary),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _addAccelSource() async {
    final err = await context.read<AppState>().addAccelSource(_accelCtrl.text);
    if (!mounted) return;
    setState(() {
      if (err == null) {
        _accelCtrl.clear();
        _accelMessage = null;
      } else {
        _accelMessage = err;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    final state = context.read<AppState>();

    String? tokenError;
    final token = _tokenCtrl.text.trim();
    if (token.isNotEmpty) {
      tokenError = await state.saveToken(token);
    } else {
      await state.clearToken();
    }

    await state.saveSettings(
      ghdPath: _ghdCtrl.text,
      downloadDir: _dirCtrl.text,
      autoCheck: _autoCheck,
    );
    await state.setCheckIntervalMinutes(_intervalMinutes);

    if (!mounted) return;
    setState(() {
      _saving = false;
      if (tokenError != null) {
        _ok = false;
        _message = 'Token 校验未通过：$tokenError（下载器设置已保存）';
      } else {
        _ok = true;
        _message = '设置已保存';
      }
    });
  }
}
