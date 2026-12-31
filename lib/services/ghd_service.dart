import 'dart:convert';
import 'dart:io';

import '../models/download_task.dart';

/// 调用 Ghost-Downloader 的 `ghd` 命令行工具。
///
/// 协议（来自 ghd --help）：
/// - 成功输出 `{"result": ...}`，失败输出 `{"error": {"code", "message"}}`
/// - 退出码 0 成功，1 操作失败，2 用法错误
class GhdService {
  String ghdPath;
  String downloadDir;

  GhdService({required this.ghdPath, required this.downloadDir});

  Future<Map<String, dynamic>> _run(List<String> args) async {
    final exe = ghdPath.trim();
    if (exe.isEmpty || !File(exe).existsSync()) {
      throw GhdException('未找到 ghd 可执行文件，请在设置中检查路径：$exe');
    }
    final ProcessResult result;
    try {
      result = await Process.run(
        exe,
        args,
        runInShell: false,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 30));
    } catch (e) {
      throw GhdException('无法启动 ghd：$e');
    }

    final stdout = (result.stdout as String).trim();
    final stderr = (result.stderr as String).trim();
    if (result.exitCode == 2) {
      throw GhdException('ghd 参数错误：$stderr $stdout');
    }

    Map<String, dynamic>? json;
    if (stdout.isNotEmpty) {
      try {
        json = jsonDecode(stdout) as Map<String, dynamic>;
      } catch (_) {
        throw GhdException('ghd 输出解析失败：$stdout');
      }
    }

    if (json == null) {
      throw GhdException(stderr.isEmpty ? 'ghd 无输出' : stderr);
    }
    if (json.containsKey('error')) {
      final err = json['error'];
      final msg = err is Map ? (err['message'] ?? err['code']).toString() : '$err';
      throw GhdException(msg);
    }
    return json;
  }

  /// 列出全部下载任务。
  Future<List<DownloadTask>> listTasks() async {
    final json = await _run(['tasks']);
    final raw = json['result'];
    if (raw == null) return [];
    if (raw is List) {
      return raw
          .map((e) => DownloadTask.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
    if (raw is Map) {
      return [DownloadTask.fromJson(Map<String, dynamic>.from(raw))];
    }
    return [];
  }

  /// 预览链接，不添加任务；返回匹配到的文件名。
  Future<String?> probe(String url) async {
    final json = await _run(['probe', url]);
    final result = json['result'];
    if (result is Map) return (result['name'] ?? '').toString();
    return null;
  }

  /// 添加并开始下载任务，返回任务 ID。
  Future<String> addTask({required String url, String? name}) async {
    final args = <String>['add', url];
    final dir = downloadDir.trim();
    if (dir.isNotEmpty) {
      args.addAll(['-o', dir]);
    }
    if (name != null && name.isNotEmpty) {
      args.addAll(['--name', name]);
    }
    final json = await _run(args);
    final result = json['result'];
    Map<String, dynamic>? first;
    if (result is List && result.isNotEmpty) {
      first = Map<String, dynamic>.from(result.first as Map);
    } else if (result is Map) {
      first = Map<String, dynamic>.from(result);
    }
    final taskId = first?['taskId'] ?? first?['task_id'] ?? first?['id'];
    if (taskId == null) throw GhdException('ghd 未返回任务 ID');
    return taskId.toString();
  }

  Future<void> pause(String taskId) => _run(['pause', taskId]);
  Future<void> start(String taskId) => _run(['start', taskId]);
  Future<void> remove(String taskId) => _run(['remove', taskId]);
}

class GhdException implements Exception {
  final String message;
  GhdException(this.message);
  @override
  String toString() => message;
}
