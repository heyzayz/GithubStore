import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/subscription.dart';
import '../services/app_state.dart';
import '../theme.dart';

/// 添加 / 编辑订阅对话框。
///
/// 顶部填写链接与下载完成后动作，底部依次是文件名匹配模板、版本通道与名称列表。
/// - 模板留空：自动按 Windows 资源匹配；
/// - 模板匹配不上：不自动选中任何附件，用户在名称列表中点击手动选中即可。
/// - 文件名匹配模板修改后，在输入框失去焦点（鼠标离开 / 点击其它地方）时才重新刷新。
///
/// 提交时返回 `(url, pattern, action, moveDir, runArgs, prerelease)`；取消返回 null。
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
  final FocusNode _patternFocus = FocusNode();
  late PostAction _action;
  late bool _prerelease;
  Timer? _debounce;
  bool _previewing = false;
  String? _urlError;
  String? _targetError;
  String? _selectedName;
  String? _currentVersion;
  List<String> _candidates = [];
  String? _previewError;
  bool _previewDone = false;
  String? _configError;

  bool get _isEdit => widget.initial != null;

  static const _actionOptions = <PostAction, String>{
    PostAction.none: '什么都不做',
    PostAction.run: '下载完成后直接运行',
    PostAction.move: '移动到指定目录 / 文件路径并运行（覆盖前结束占用进程）',
    PostAction.openFolder: '打开下载目录',
    PostAction.extractAll: '解压 zip 全部内容到目录（不嵌套文件夹）',
    PostAction.extractExe: '提取压缩包内单个 exe 到目录',
    PostAction.extractExeToPath: '提取压缩包内单个 exe 到指定路径（可自动改名）',
  };

  bool get _needsTarget =>
      _action == PostAction.move ||
      _action == PostAction.extractAll ||
      _action == PostAction.extractExe ||
      _action == PostAction.extractExeToPath;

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
    // 文件名匹配模板：不在输入时刷新，失去焦点（鼠标离开）后再刷新。
    _patternFocus.addListener(_onPatternFocusChanged);
    _schedulePreview();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _patternFocus.removeListener(_onPatternFocusChanged);
    _patternFocus.dispose();
    _urlCtrl.dispose();
    _patternCtrl.dispose();
    _moveDirCtrl.dispose();
    _argsCtrl.dispose();
    super.dispose();
  }

  void _onPatternFocusChanged() {
    if (!_patternFocus.hasFocus) {
      _debounce?.cancel();
      _runPreview();
    }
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
        _selectedName = null;
        _currentVersion = null;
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
      _candidates = result.candidates;
      _previewError = result.error;
      _selectedName = result.matchedName;
      _currentVersion = result.version;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? '编辑订阅' : '添加订阅'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '支持仓库链接、releases 页面或固定 Tag 链接；'
                '匹配不上时不会自动选中，点击下方列表中的文件名会填入模板。',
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
              const SizedBox(height: 16),
              const Text('下载完成后',
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                      fontSize: 13)),
              const SizedBox(height: 8),
              DropdownButtonFormField<PostAction>(
                initialValue: _action,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: _actionOptions.entries
                    .map((e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (v) => setState(() {
                  _action = v ?? PostAction.none;
                  _targetError = null;
                }),
              ),
              if (_needsTarget) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _moveDirCtrl,
                  onChanged: (_) {
                    if (_targetError != null) {
                      setState(() => _targetError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: _targetLabel,
                    hintText: _targetHint,
                    helperText: _targetHelper,
                    helperMaxLines: 3,
                    errorText: _targetError,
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
              const SizedBox(height: 16),
              _patternHelp(),
              const SizedBox(height: 8),
              TextField(
                controller: _patternCtrl,
                focusNode: _patternFocus,
                decoration: const InputDecoration(
                  labelText: '文件名匹配模板（可选）',
                  hintText: '完整文件名 / App-{version}-x64.exe / 正则 .*zip',
                ),
                onSubmitted: (_) {
                  _debounce?.cancel();
                  _runPreview();
                },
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

  String get _targetLabel => switch (_action) {
        PostAction.extractAll => '解压目标目录',
        PostAction.extractExe => '解压目标目录',
        PostAction.extractExeToPath => '解压目标文件路径（可自动改名）',
        _ => '移动目标目录 / 完整文件路径',
      };

  String get _targetHint => switch (_action) {
        PostAction.extractAll => r'目录如 D:\Software\App',
        PostAction.extractExe => r'目录如 D:\Software\App',
        PostAction.extractExeToPath => r'例如 D:\Software\App\App.exe',
        _ => r'目录如 D:\Software\App（保留原文件名）；'
            r'文件如 D:\Software\App\App.exe（直接替换该文件）',
      };

  String get _targetHelper => switch (_action) {
        PostAction.extractAll =>
          '把 zip 内全部文件解压到该目录；若压缩包只有一个顶层文件夹会自动去掉该层，避免多嵌套文件夹',
        PostAction.extractExe =>
          '要求压缩包内恰好有一个 .exe，直接解压到该目录并保留原文件名（不保留压缩包内的子文件夹）',
        PostAction.extractExeToPath =>
          '要求压缩包内恰好有一个 .exe；填完整文件路径时会自动改名为该文件名并覆盖旧文件（覆盖前结束占用进程），父目录不存在会自动创建',
        _ => '填目录：移动到该目录下；填完整文件路径：直接替换该路径的文件',
      };

  /// 文件名匹配模板上方的语法提示：{version} 变量含义与支持的匹配方式。
  Widget _patternHelp() {
    final tag = _currentVersion?.trim();
    final String versionDesc;
    if (tag == null || tag.isEmpty) {
      versionDesc = '变量，替换为当前获取到的版本号';
    } else {
      versionDesc = '变量，替换为当前获取到的版本号「$tag」';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppTheme.bgStart,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '文件名匹配模板支持以下写法：',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          _patternRule(
            '{version}',
            versionDesc,
          ),
          _patternRule(
            '完整文件名',
            '整名精确匹配（忽略大小写），如 App-1.2.3-windows-x64.exe',
          ),
          _patternRule(
            '正则表达式',
            r'按正则匹配（忽略大小写，包含即命中），如 .*zip、^reims-go-.*\.zip$',
          ),
          _patternRule(
            '留空',
            '自动按 Windows 安装包匹配（exe 优先，其次 zip/msi）',
          ),
        ],
      ),
    );
  }

  Widget _patternRule(String name, String desc) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: AppTheme.textSecondary,
          ),
          children: [
            TextSpan(
              text: '$name：',
              style: const TextStyle(
                color: AppTheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: desc),
          ],
        ),
      ),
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
    final selected = _selectedName;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.bgStart,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (selected == null && _candidates.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text(
                '未匹配到附件：点击下方文件名可把完整文件名填入模板',
                style: TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          if (_candidates.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text('该 Release 没有可下载的附件',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            ),
          for (final name in _candidates)
            _assetRow(
              name: name,
              selected: name == selected,
              onTap: () => _selectName(name),
            ),
        ],
      ),
    );
  }

  /// 点击名称列表：把完整文件名填入模板并选中（严格整名匹配，保存后即按该模板匹配）。
  void _selectName(String name) {
    setState(() {
      _selectedName = name;
      _patternCtrl.text = name;
    });
  }

  Widget _assetRow({
    required String name,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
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
    if (_needsTarget && _moveDirCtrl.text.trim().isEmpty) {
      setState(() => _targetError = '请填写目标目录 / 路径');
      return;
    }
    setState(() => _targetError = null);

    // 如果链接 / 模板 / 通道在预览之后又被改过（例如改完模板没等刷新就点按钮），
    // 让保存后的查询按新条件重新匹配。
    final pattern = _patternCtrl.text.trim();

    Navigator.of(context).pop((
      url: url,
      pattern: pattern,
      action: _action,
      moveDir: _moveDirCtrl.text.trim(),
      runArgs: _argsCtrl.text.trim(),
      prerelease: _prerelease,
    ));
  }
}
