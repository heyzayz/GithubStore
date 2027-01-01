import 'dart:async';
import 'dart:io';

import '../models/download_task.dart';
import '../models/subscription.dart';

/// 后续动作执行结果：message 用于提示，ok=false 时按错误样式展示。
class PostActionResult {
  final String message;
  final bool ok;
  const PostActionResult(this.message, {this.ok = true});

  bool get isEmpty => message.isEmpty;
}

/// 下载完成后的后续动作执行。
class PostActionService {
  /// 按订阅配置执行动作；返回可展示的结果消息（成功/失败说明）。
  Future<PostActionResult> execute(Subscription sub, DownloadTask task) async {
    try {
      switch (sub.postAction) {
        case PostAction.none:
          return const PostActionResult('');
        case PostAction.openFolder:
          return await _openFolder(task.outputFolder ?? '');
        case PostAction.run:
          return await _run(task, sub.runArgs);
        case PostAction.move:
          return await _killAndMove(sub, task);
      }
    } on FileSystemException catch (e) {
      return PostActionResult('操作文件失败：${_reason(e)}', ok: false);
    } catch (e) {
      return PostActionResult('执行后续动作失败：$e', ok: false);
    }
  }

  Future<PostActionResult> _openFolder(String dir) async {
    final target = dir.trim();
    if (target.isEmpty || !Directory(target).existsSync()) {
      return PostActionResult('目录不存在：$target', ok: false);
    }
    await Process.run('explorer', [target]);
    return const PostActionResult('已打开下载目录');
  }

  Future<PostActionResult> _run(DownloadTask task, String argsRaw) async {
    final path = task.fullPath;
    if (path == null || !File(path).existsSync()) {
      return const PostActionResult('找不到已下载文件，无法运行', ok: false);
    }
    final err = await _runPath(path, argsRaw);
    return err == null ? const PostActionResult('已启动程序') : PostActionResult(err, ok: false);
  }

  /// 返回 null 表示启动成功；否则返回可展示的错误说明。
  Future<String?> _runPath(String path, String argsRaw) async {
    final args = argsRaw.trim().isEmpty
        ? const <String>[]
        : argsRaw.trim().split(RegExp(r'\s+'));
    final isExe = path.toLowerCase().endsWith('.exe');
    try {
      if (isExe) {
        await Process.start(path, args);
      } else {
        // 非 exe（msi/zip 等）交给系统默认关联程序打开。
        await Process.run('explorer', [path]);
      }
    } on ProcessException catch (e) {
      return '启动失败（可能是架构不兼容，如在 x64 上运行 arm64 程序）：$e';
    }
    return null;
  }

  Future<PostActionResult> _killAndMove(Subscription sub, DownloadTask task) async {
    final src = task.fullPath;
    if (src == null || !File(src).existsSync()) {
      return const PostActionResult('找不到已下载文件，无法移动', ok: false);
    }
    final targetDir = sub.moveDir.trim();
    if (targetDir.isEmpty) {
      return const PostActionResult('未设置移动目标目录', ok: false);
    }

    final srcFile = File(src);
    final fileName = srcFile.basename;
    final resolved = _resolveTarget(targetDir, fileName);
    if (resolved == null) {
      return const PostActionResult('移动目标路径无效', ok: false);
    }
    final target = resolved.targetPath;
    final targetFile = File(target);
    final isFileTarget = resolved.isFile;

    try {
      final parent = Directory(targetFile.parent.path);
      if (!parent.existsSync()) parent.createSync(recursive: true);
    } on FileSystemException catch (e) {
      return PostActionResult('创建目标目录失败：$targetDir（${_reason(e)}）', ok: false);
    }

    // 源文件与目标已经是同一个文件：无需移动，直接运行。
    if (_samePath(srcFile.path, target)) {
      final err = await _runPath(target, sub.runArgs);
      return err == null
          ? PostActionResult('文件已在 $target，已运行')
          : PostActionResult(err, ok: false);
    }

    if (targetFile.existsSync()) {
      // 移动 / 替换前先结束占用目标文件的进程（按可执行文件名匹配），并等待句柄释放。
      final targetName = targetFile.basename;
      await _killByName(targetName);
      if (!_sameFileName(targetName, fileName)) {
        await _killByName(fileName);
      }
      if (!await _deleteWithRetry(targetFile)) {
        // 仍被占用（例如旧版本以管理员权限运行、taskkill 无权结束）：
        // Windows 允许重命名正在运行的程序，把旧文件改名让位后再放入新文件。
        final backup = '$target.old.${DateTime.now().millisecondsSinceEpoch}';
        try {
          targetFile.renameSync(backup);
        } on FileSystemException catch (e) {
          return PostActionResult(
            '移动失败：目标文件 $target 正被占用，无法覆盖（${_reason(e)}）。请先关闭正在运行的旧版本程序后重试。',
            ok: false,
          );
        }
        _deleteQuietly(backup);
      }
    }

    try {
      await _moveFile(srcFile, targetFile);
    } on FileSystemException catch (e) {
      return PostActionResult('移动到 $target 失败（${_reason(e)}）', ok: false);
    }

    // 移动完成后运行移动后的程序（附带参数）。
    final err = await _runPath(target, sub.runArgs);
    if (err != null) return PostActionResult(err, ok: false);
    return PostActionResult(
      isFileTarget ? '已替换为 $target 并运行' : '已移动到 $target 并运行',
    );
  }

  /// 解析移动目标：
  /// - 已是存在的目录、或路径以分隔符结尾、或不带扩展名：视为目录，移动到该目录下并保留原文件名；
  /// - 已是存在的文件、或最后一段带扩展名（如 `D:\Software\LaunchStar\LaunchStar.exe`）：
  ///   视为完整文件路径，目标文件用该路径直接替换（文件名可与下载文件不同）。
  _ResolvedTarget? _resolveTarget(String raw, String srcFileName) {
    final path = raw.trim().replaceAll('"', '').trim();
    if (path.isEmpty) return null;
    final sep = Platform.pathSeparator;

    if (Directory(path).existsSync()) {
      final normalized = path.endsWith(sep) || path.endsWith('/') || path.endsWith('\\')
          ? path.replaceAll(RegExp(r'[/\\]+$'), '')
          : path;
      return _ResolvedTarget('$normalized$sep$srcFileName', isFile: false);
    }
    if (File(path).existsSync()) {
      return _ResolvedTarget(path, isFile: true);
    }
    if (path.endsWith(sep) || path.endsWith('/') || path.endsWith('\\')) {
      final normalized = path.replaceAll(RegExp(r'[/\\]+$'), '');
      return _ResolvedTarget('$normalized$sep$srcFileName', isFile: false);
    }
    final last = path.split(RegExp(r'[/\\]')).last;
    final dot = last.lastIndexOf('.');
    if (dot > 0 && dot < last.length - 1) {
      return _ResolvedTarget(path, isFile: true);
    }
    return _ResolvedTarget('$path$sep$srcFileName', isFile: false);
  }

  bool _sameFileName(String a, String b) =>
      a.toLowerCase() == b.toLowerCase();

  /// 结束占用同名可执行文件的进程；非 exe 忽略。
  Future<void> _killByName(String exeName) async {
    if (!exeName.toLowerCase().endsWith('.exe')) return;
    try {
      await Process.run('taskkill', ['/IM', exeName, '/T', '/F']);
    } catch (_) {
      // taskkill 不可用或无权结束进程时交由后续重试 / 改名让位处理。
    }
  }

  /// 等待占用句柄释放后删除目标文件，失败返回 false。
  Future<bool> _deleteWithRetry(File file) async {
    for (var i = 0; i < 12; i++) {
      try {
        if (!file.existsSync()) return true;
        file.deleteSync();
        return true;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    return !file.existsSync();
  }

  void _deleteQuietly(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {
      // 旧进程仍在运行时备份文件无法删除，忽略即可。
    }
  }

  /// 优先 rename（同盘瞬时完成）；跨盘符等失败场景退化为复制后删除源文件。
  Future<void> _moveFile(File src, File target) async {
    try {
      src.renameSync(target.path);
    } on FileSystemException {
      src.copySync(target.path);
      try {
        src.deleteSync();
      } on FileSystemException {
        // 源文件暂时被占用时保留，不视为移动失败。
      }
    }
  }

  bool _samePath(String a, String b) {
    String norm(String p) =>
        p.replaceAll('/', Platform.pathSeparator).toLowerCase();
    return norm(File(a).absolute.path) == norm(File(b).absolute.path);
  }

  String _reason(FileSystemException e) {
    final os = e.osError?.message;
    if (os != null && os.isNotEmpty) return os;
    return e.message.isNotEmpty ? e.message : e.toString();
  }
}

extension _FileBasename on File {
  String get basename =>
      path.split(RegExp(Platform.isWindows ? r'[/\\]' : '/')).last;
}

class _ResolvedTarget {
  final String targetPath;
  final bool isFile;
  const _ResolvedTarget(this.targetPath, {required this.isFile});
}
