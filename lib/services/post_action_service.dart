import 'dart:async';
import 'dart:convert';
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
    final args = _splitArgs(argsRaw);
    final fileName = path.split(RegExp(r'[/\\]')).last;
    if (isSilentInstallInvocation(fileName, args)) {
      return _silentInstallAndLaunch(path, args);
    }
    final err = await _runPath(path, argsRaw);
    return err == null ? const PostActionResult('已启动程序') : PostActionResult(err, ok: false);
  }

  List<String> _splitArgs(String argsRaw) => argsRaw.trim().isEmpty
      ? const <String>[]
      : argsRaw.trim().split(RegExp(r'\s+'));

  /// 返回 null 表示启动成功；否则返回可展示的错误说明。
  Future<String?> _runPath(String path, String argsRaw) async {
    final args = _splitArgs(argsRaw);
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

  /// 静默安装流程：等待安装程序退出，通过卸载注册表项定位安装后的主程序并启动。
  /// NSIS（如 Tauri 打包的 `-installer.exe` / `-setup.exe`）在 /S 静默模式下
  /// 默认不会自动运行程序，需要安装完成后由本程序拉起。
  Future<PostActionResult> _silentInstallAndLaunch(
      String installerPath, List<String> args) async {
    final before = await _queryUninstallEntries();
    final Process proc;
    try {
      proc = await Process.start(installerPath, args);
    } on ProcessException catch (e) {
      return PostActionResult('启动安装程序失败：${e.message}', ok: false);
    }
    // 释放子进程输出管道，避免缓冲区写满导致安装程序卡住。
    unawaited(proc.stdout.drain<void>().catchError((_) {}));
    unawaited(proc.stderr.drain<void>().catchError((_) {}));
    int code;
    try {
      code = await proc.exitCode.timeout(const Duration(minutes: 5));
    } on TimeoutException {
      return const PostActionResult('静默安装超过 5 分钟仍未结束，请稍后手动确认安装结果', ok: false);
    }
    if (code != 0) {
      return PostActionResult('静默安装失败（安装程序退出码 $code）', ok: false);
    }
    final installerName = installerPath.split(RegExp(r'[/\\]')).last;

    // 部分安装器退出后仍由子进程继续写入，轮询等待卸载注册表项更新。
    InstalledAppEntry? entry;
    for (var i = 0; i < 20; i++) {
      final after = await _queryUninstallEntries();
      entry = pickInstalledEntry(
        before: before,
        after: after,
        installerFileName: installerName,
      );
      if (entry != null) break;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (entry == null) {
      return const PostActionResult('静默安装完成，但未找到安装后的程序启动路径，请手动启动', ok: false);
    }
    final exe = resolveLaunchExe(entry);
    if (exe == null) {
      final name = entry.displayName.isEmpty ? entry.installLocation : entry.displayName;
      return PostActionResult('静默安装完成，但未找到 $name 的可执行文件，请检查安装目录', ok: false);
    }
    // 安装程序若已自行启动，避免重复拉起。
    final exeName = exe.split(RegExp(r'[/\\]')).last;
    if (await _isProcessRunning(exeName)) {
      return PostActionResult('静默安装完成，程序已启动：$exe');
    }
    try {
      await Process.start(exe, const [], mode: ProcessStartMode.detached);
    } on ProcessException catch (e) {
      return PostActionResult('静默安装完成，但启动失败：${e.message}', ok: false);
    }
    return PostActionResult('静默安装完成并已启动：$exe');
  }

  Future<bool> _isProcessRunning(String exeName) async {
    try {
      final r = await Process.run('tasklist', ['/FI', 'IMAGENAME eq $exeName', '/NH']);
      final out = (r.stdout as String? ?? '').toLowerCase();
      return out.contains(exeName.toLowerCase());
    } catch (_) {
      return false;
    }
  }

  /// 读取 HKCU / HKLM（含 WOW6432Node）的卸载注册表项。
  Future<List<InstalledAppEntry>> _queryUninstallEntries() async {
    const script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$roots = @(
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKCU:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$items = foreach ($r in $roots) {
  Get-ItemProperty -Path $r -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -or $_.InstallLocation } | ForEach-Object {
    [pscustomobject]@{
      key = [string]$_.PSPath
      displayName = [string]$_.DisplayName
      displayVersion = [string]$_.DisplayVersion
      installLocation = [string]$_.InstallLocation
      displayIcon = [string]$_.DisplayIcon
      uninstallString = [string]$_.UninstallString
    }
  }
}
if ($null -eq $items) { '[]' } else { ConvertTo-Json -InputObject @($items) -Depth 3 -Compress }
''';
    try {
      const fullPs =
          r'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe';
      final psExe = File(fullPs).existsSync() ? fullPs : 'powershell';
      final r = await Process.run(
        psExe,
        ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', script],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (r.exitCode != 0) return const [];
      return parseUninstallEntries(r.stdout as String? ?? '');
    } catch (_) {
      return const [];
    }
  }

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

/// 卸载注册表项的精简信息。
class InstalledAppEntry {
  final String key;
  final String displayName;
  final String displayVersion;
  final String installLocation;
  final String displayIcon;
  final String uninstallString;

  const InstalledAppEntry({
    required this.key,
    required this.displayName,
    required this.displayVersion,
    required this.installLocation,
    required this.displayIcon,
    required this.uninstallString,
  });
}

const _silentFlags = {
  '/s',
  '/silent',
  '/verysilent',
  '/quiet',
  '/qn',
  '/q',
  '/passive',
  '-s',
  '-q',
  '--silent',
  '--quiet',
};

/// 是否为「安装程序的静默安装」调用：文件名像安装包，且参数含常见静默开关。
bool isSilentInstallInvocation(String fileName, List<String> args) {
  final lower = fileName.toLowerCase();
  final looksInstaller = lower.contains('install') ||
      lower.contains('setup') ||
      lower.contains('安装');
  if (!looksInstaller) return false;
  return args.any((a) => _silentFlags.contains(a.trim().toLowerCase()));
}

String _normalizeName(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// 解析 PowerShell 输出的卸载项 JSON。
List<InstalledAppEntry> parseUninstallEntries(String raw) {
  var text = raw.trim();
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  if (text.isEmpty) return const [];
  try {
    final data = jsonDecode(text);
    final list = data is List ? data : [data];
    return list
        .whereType<Map>()
        .map((m) => InstalledAppEntry(
              key: (m['key'] ?? '').toString(),
              displayName: (m['displayName'] ?? '').toString(),
              displayVersion: (m['displayVersion'] ?? '').toString(),
              installLocation: (m['installLocation'] ?? '').toString(),
              displayIcon: (m['displayIcon'] ?? '').toString(),
              uninstallString: (m['uninstallString'] ?? '').toString(),
            ))
        .toList();
  } catch (_) {
    return const [];
  }
}

/// 从 DisplayIcon 字段解析可执行文件路径（去掉引号与 `,0` 图标编号）。
String? parseIconExePath(String displayIcon) {
  var s = displayIcon.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('"')) {
    final end = s.indexOf('"', 1);
    s = end > 1 ? s.substring(1, end) : s.substring(1);
  } else {
    final m = RegExp(r',\s*-?\d+\s*$').firstMatch(s);
    if (m != null) s = s.substring(0, m.start);
  }
  s = s.trim();
  return s.toLowerCase().endsWith('.exe') ? s : null;
}

/// 安装前后对比卸载注册表，挑选本次安装 / 更新的应用条目。
/// 优先：本次新增或有变化、且 DisplayName 与安装包文件名对应的条目；
/// 其次：名称对应的既有条目（同版本覆盖安装时注册表可能无变化）；
/// 最后：若只有一个变化条目则直接采用。
InstalledAppEntry? pickInstalledEntry({
  required List<InstalledAppEntry> before,
  required List<InstalledAppEntry> after,
  required String installerFileName,
}) {
  final beforeByKey = {for (final e in before) e.key: e};
  final changed = after.where((e) {
    final b = beforeByKey[e.key];
    return b == null ||
        b.displayVersion != e.displayVersion ||
        b.installLocation != e.installLocation ||
        b.displayIcon != e.displayIcon;
  }).toList();

  var stem = installerFileName;
  final dot = stem.lastIndexOf('.');
  if (dot > 0) stem = stem.substring(0, dot);
  final installerNorm = _normalizeName(stem);

  int score(InstalledAppEntry e) {
    final n = _normalizeName(e.displayName);
    if (n.isEmpty) return 0;
    if (installerNorm == n) return 100;
    if (installerNorm.startsWith(n)) return 80;
    if (installerNorm.contains(n)) return 70;
    if (n.length >= 4 && n.contains(installerNorm)) return 60;
    return 0;
  }

  List<InstalledAppEntry> sorted(List<InstalledAppEntry> list) {
    final l = [...list]..sort((a, b) => score(b).compareTo(score(a)));
    return l;
  }

  if (changed.isNotEmpty) {
    final c = sorted(changed);
    if (score(c.first) > 0) return c.first;
  }
  for (final e in sorted(after)) {
    if (score(e) > 0) return e;
  }
  if (changed.length == 1) return changed.first;
  return null;
}

/// 根据卸载项解析安装后的主程序 exe 路径。
String? resolveLaunchExe(InstalledAppEntry entry) {
  bool existsExe(String p) =>
      p.toLowerCase().endsWith('.exe') && File(p).existsSync();

  final iconPath = parseIconExePath(entry.displayIcon);
  if (iconPath != null && existsExe(iconPath)) return iconPath;

  final dir = entry.installLocation.trim().replaceAll('"', '').trim();
  if (dir.isNotEmpty) {
    final found = _findMainExeInDir(dir, entry.displayName);
    if (found != null) return found;
  }

  // 从卸载程序路径推断安装目录。
  final uninstall = entry.uninstallString.trim();
  if (uninstall.isNotEmpty) {
    String? exePath;
    if (uninstall.startsWith('"')) {
      final parts = uninstall.split('"');
      if (parts.length > 1 && parts[1].trim().isNotEmpty) {
        exePath = parts[1].trim();
      }
    } else {
      exePath = uninstall.split(RegExp(r'\s+')).first;
    }
    if (exePath != null && exePath.toLowerCase().endsWith('.exe')) {
      final parent = File(exePath).parent.path;
      final found = _findMainExeInDir(parent, entry.displayName);
      if (found != null) return found;
    }
  }
  return null;
}

String? _findMainExeInDir(String dirPath, String displayName) {
  final Directory dir;
  try {
    dir = Directory(dirPath);
    if (!dir.existsSync()) return null;
  } catch (_) {
    return null;
  }
  final List<File> exes;
  try {
    exes = dir
        .listSync(recursive: false)
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.exe'))
        .toList();
  } catch (_) {
    return null;
  }
  final target = _normalizeName(displayName);
  int score(File f) {
    final name = f.path.split(RegExp(r'[/\\]')).last.toLowerCase();
    if (name.startsWith('unins') ||
        name.contains('uninstall') ||
        name.contains('update') ||
        name.contains('upgrade') ||
        name.contains('setup') ||
        name.contains('installer')) {
      return -1;
    }
    final stem = name.substring(0, name.length - 4);
    final n = _normalizeName(stem);
    if (target.isNotEmpty && n == target) return 100;
    if (target.isNotEmpty && (n.contains(target) || target.contains(n))) return 80;
    return 10;
  }

  File? best;
  var bestScore = -1;
  for (final f in exes) {
    final s = score(f);
    if (s > bestScore) {
      bestScore = s;
      best = f;
    }
  }
  if (best == null || bestScore <= 0) return null;
  return best.path;
}
