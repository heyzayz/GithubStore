import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/app_state.dart';
import '../theme.dart';

/// 设置对话框：GitHub Token、Ghost Downloader (ghd) 路径与下载目录、自动检测。
class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key});

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _ghdCtrl;
  late final TextEditingController _dirCtrl;
  late bool _autoCheck;
  late bool _autostart;
  late int _intervalMinutes;
  late bool _notifyEnabled;
  bool _saving = false;
  String? _message;
  bool? _ok;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _tokenCtrl = TextEditingController(text: state.token ?? '');
    _ghdCtrl = TextEditingController(text: state.ghdPath);
    _dirCtrl = TextEditingController(text: state.downloadDir);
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('设置'),
      content: SizedBox(
        width: 500,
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
            const SizedBox(height: 8),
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
