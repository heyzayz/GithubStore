import 'dart:io';

import '../models/download_task.dart';
import '../models/subscription.dart';

/// 下载完成后的后续动作执行。
class PostActionService {
  /// 按订阅配置执行动作；返回可展示的结果消息（成功/失败说明）。
  Future<String> execute(Subscription sub, DownloadTask task) async {
    switch (sub.postAction) {
      case PostAction.none:
        return '';
      case PostAction.openFolder:
        return await _openFolder(task.outputFolder ?? '');
      case PostAction.run:
        return await _run(task, sub.runArgs);
      case PostAction.move:
        return await _killAndMove(sub, task);
    }
  }

  Future<String> _openFolder(String dir) async {
    final target = dir.trim();
    if (target.isEmpty || !Directory(target).existsSync()) {
      return '目录不存在：$target';
    }
    await Process.run('explorer', [target]);
    return '已打开下载目录';
  }

  Future<String> _run(DownloadTask task, String argsRaw) async {
    final path = task.fullPath;
    if (path == null || !File(path).existsSync()) {
      return '找不到已下载文件，无法运行';
    }
    final err = await _runPath(path, argsRaw);
    return err ?? '已启动程序';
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

  Future<String> _killAndMove(Subscription sub, DownloadTask task) async {
    final src = task.fullPath;
    if (src == null || !File(src).existsSync()) {
      return '找不到已下载文件，无法移动';
    }
    final targetDir = sub.moveDir.trim();
    if (targetDir.isEmpty) return '未设置移动目标目录';

    // 移动前先 kill 同名进程（按可执行文件名匹配）。
    final exeName = File(src).basename;
    await Process.run('taskkill', ['/IM', exeName, '/F']);

    final dir = Directory(targetDir);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final target = '${dir.path}${Platform.pathSeparator}${File(src).basename}';
    final targetFile = File(target);
    if (targetFile.existsSync()) targetFile.deleteSync();

    File(src).renameSync(target);
    // 移动完成后运行移动后的程序（附带参数）。
    final err = await _runPath(target, sub.runArgs);
    return err ?? '已移动到 $targetDir 并运行';
  }
}

extension _FileBasename on File {
  String get basename => path.split(Platform.pathSeparator).last;
}
