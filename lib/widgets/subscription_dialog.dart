import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/subscription.dart';
import '../services/app_state.dart';
import '../theme.dart';

/// 添加 / 编辑订阅对话框。
///
/// 填入链接与匹配模板后，实时查询并在下方展示命中的文件名（多个取第一个）。
/// 提交时返回 `(url, pattern, action, moveDir)`；取消返回 null。
class SubscriptionDialog extends StatefulWidget {
  final Subscription? initial;
  const SubscriptionDialog({super.key, this.initial});

  @override
  State<SubscriptionDialog> createState() => _SubscriptionDialogState();
}

class _SubscriptionDialogState extends State<SubscriptionDialog> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _patternCtrl;
  late final TextEditingController _moveDirCtrl;
  late final TextEditingController _argsCtrl;
  late PostAction _action;
  late bool _prerelease;
  Timer? _debounce;
  bool _previewing = false;
  String? _urlError;
  String? _previewName;
  List<String> _candidates = [];
  String? _previewError;
  bool _previewDone = false;
  String? _configError;

  bool get _isEdit => widget.initial != null;

  static const _actionOptions = <PostAction, String>{
    PostAction.none: '什么都不做',
    PostAction.run: '下载完成后直接运行',
    PostAction.move: '移动到指定目录并运行（移动前结束同名进程）',
    PostAction.openFolder: '打开下载目录',
  };

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.initial?.sourceUrl ?? '');
    _patternCtrl = TextEditingController(text: widget.initial?.pattern ?? '');
    _moveDirCtrl = TextEditingController(text: widget.initial?.moveDir ?? '');
    _argsCtrl = TextEditingController(text: widget.initial?.runArgs ?? '');
    _action = widget.initial?.postAction ?? PostAction.none;
    _prerelease = widget.initial?.prerelease ?? false;
    _urlCtrl.addListener(_schedulePreview);
    _patternCtrl.addListener(_schedulePreview);
    _schedulePreview();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _urlCtrl.dispose();
    _patternCtrl.dispose();
    _moveDirCtrl.dispose();
    _argsCtrl.dispose();
    super.dispose();
  }

  void _schedulePreview() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _runPreview);
  }

  Future<void> _runPreview() async {
    final url = _urlCtrl.text.trim();
    final pattern = _patternCtrl.text.trim();
    if (url.isEmpty) {
      if (!mounted) return;
      setState(() {
        _previewing = false;
        _previewDone = false;
        _previewName = null;
        _candidates = [];
        _previewError = null;
      });
      return;
    }
    setState(() {
      _previewing = true;
      _previewDone = false;
    });
    final state = context.read<AppState>();
    final result = await state.previewMatch(url, pattern, prerelease: _prerelease);
    if (!mounted) return;
    setState(() {
      _previewing = false;
      _previewDone = true;
      _previewName = result.matchedName;
      _candidates = result.candidates;
      _previewError = result.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? '编辑订阅' : '添加订阅'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '支持仓库链接、releases 页面或固定 Tag 链接；'
                '留空模板时自动按 Windows 资源匹配，多个结果取第一个。',
                style: TextStyle(color: Color(0xFF6B7280), fontSize: 13),
              ),
              const SizedBox(height: 16),
              if (_configError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning, color: Colors.redAccent, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_configError!,
                            style: const TextStyle(
                                color: Colors.redAccent, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _urlCtrl,
                decoration: InputDecoration(
                  labelText: 'GitHub 链接',
                  hintText: 'https://github.com/owner/repo 或 .../releases/tag/v1.0',
                  errorText: _urlError,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _patternCtrl,
                decoration: const InputDecoration(
                  labelText: '文件名匹配模板（可选）',
                  hintText: 'App-{version}-windows-x64.exe 或完整文件名',
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<bool>(
                initialValue: _prerelease,
                decoration: const InputDecoration(
                    isDense: true, labelText: '版本通道'),
                items: const [
                  DropdownMenuItem(value: false, child: Text('最新稳定版')),
                  DropdownMenuItem(value: true, child: Text('最新预览版（Pre-release）')),
                ],
                onChanged: (v) {
                  setState(() => _prerelease = v ?? false);
                  _schedulePreview();
                },
              ),
              const SizedBox(height: 16),
              const Text('下载完成后',
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                      fontSize: 13)),
              const SizedBox(height: 8),
              DropdownButtonFormField<PostAction>(
                initialValue: _action,
                decoration: const InputDecoration(isDense: true),
                items: _actionOptions.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _action = v ?? PostAction.none),
              ),
              if (_action == PostAction.move) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _moveDirCtrl,
                  decoration: const InputDecoration(
                    labelText: '移动目标目录',
                    hintText: '移动到的本地目录',
                  ),
                ),
              ],
              if (_action == PostAction.run || _action == PostAction.move) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _argsCtrl,
                  decoration: const InputDecoration(
                    labelText: '运行参数（可选）',
                    hintText: r'例如 /S /R /NS',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _previewBox(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(_isEdit ? '保存并查询' : '添加并查询'),
        ),
      ],
    );
  }

  Widget _previewBox() {
    if (_previewing) {
      return _previewRow(
        leading: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        text: '正在匹配资源…',
        color: AppTheme.textSecondary,
      );
    }
    if (!_previewDone) {
      return const SizedBox(height: 20);
    }
    if (_previewError != null && _candidates.isEmpty) {
      return _previewRow(
        leading: const Icon(Icons.error_outline,
            size: 16, color: Colors.redAccent),
        text: _previewError!,
        color: Colors.redAccent,
      );
    }
    final matched = _previewName;
    final others = _candidates.where((n) => n != matched).toList();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.bgStart,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (matched != null)
            _assetRow(
              name: matched,
              selected: true,
            ),
          if (matched == null && _candidates.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text('未匹配到附件',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            ),
          for (final name in others) _assetRow(name: name, selected: false),
        ],
      ),
    );
  }

  Widget _assetRow({required String name, required bool selected}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: selected
            ? Colors.green.withOpacity(0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            selected ? Icons.check_circle : Icons.circle_outlined,
            size: 15,
            color: selected ? Colors.green : AppTheme.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewRow(
      {required Widget leading, required String text, required Color color}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.bgStart,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  void _submit() {
    final cfgError = context.read<AppState>().downloaderConfigError;
    if (cfgError != null) {
      setState(() => _configError = cfgError);
      return;
    }
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      setState(() => _urlError = '请填写 GitHub 链接');
      return;
    }
    setState(() => _urlError = null);
    Navigator.of(context).pop((
      url: url,
      pattern: _patternCtrl.text.trim(),
      action: _action,
      moveDir: _moveDirCtrl.text.trim(),
      runArgs: _argsCtrl.text.trim(),
      prerelease: _prerelease,
    ));
  }
}
