import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/models/download_task.dart';
import 'package:github_store/models/subscription.dart';
import 'package:github_store/services/post_action_service.dart';

void main() {
  test('移动到指定目录：覆盖同名旧文件并完成移动', () async {
    final root = Directory.systemTemp.createTempSync('ghs_move_');
    addTearDown(() => root.deleteSync(recursive: true));
    final srcDir = Directory('${root.path}${Platform.pathSeparator}dl')..createSync();
    final dstDir = Directory('${root.path}${Platform.pathSeparator}dst')..createSync();
    final srcPath = '${srcDir.path}${Platform.pathSeparator}demo.exe';
    final dstPath = '${dstDir.path}${Platform.pathSeparator}demo.exe';
    File(srcPath).writeAsStringSync('NEW');
    File(dstPath).writeAsStringSync('OLD');

    final sub = Subscription(
      id: 's1',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      postAction: PostAction.move,
      moveDir: dstDir.path,
    );
    final task = DownloadTask(
      taskId: 't1',
      name: 'demo.exe',
      rawStatus: 'completed',
      outputFolder: srcDir.path,
      files: [srcPath],
    );

    final result = await PostActionService().execute(sub, task);
    expect(File(srcPath).existsSync(), isFalse);
    expect(File(dstPath).readAsStringSync(), 'NEW');
    // 假 exe 无法启动，但移动本身已经成功，错误说明应指向启动失败。
    expect(result.message, contains('启动失败'));
  });

  test('填完整文件路径：直接替换该路径的文件（文件名可不同）', () async {
    final root = Directory.systemTemp.createTempSync('ghs_move_file_');
    addTearDown(() => root.deleteSync(recursive: true));
    final srcDir = Directory('${root.path}${Platform.pathSeparator}dl')..createSync();
    final dstDir = Directory('${root.path}${Platform.pathSeparator}app')..createSync();
    final srcPath = '${srcDir.path}${Platform.pathSeparator}demo-v2-windows-x64.exe';
    final dstPath = '${dstDir.path}${Platform.pathSeparator}LaunchStar.exe';
    File(srcPath).writeAsStringSync('NEW');
    File(dstPath).writeAsStringSync('OLD');

    final sub = Subscription(
      id: 's3',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      postAction: PostAction.move,
      moveDir: dstPath,
    );
    final task = DownloadTask(
      taskId: 't3',
      name: 'demo-v2-windows-x64.exe',
      rawStatus: 'completed',
      outputFolder: srcDir.path,
      files: [srcPath],
    );

    await PostActionService().execute(sub, task);
    expect(File(srcPath).existsSync(), isFalse);
    expect(File(dstPath).readAsStringSync(), 'NEW');
    // 不应在目标目录下产生按下载文件名命名的文件。
    expect(
      File('${dstDir.path}${Platform.pathSeparator}demo-v2-windows-x64.exe')
          .existsSync(),
      isFalse,
    );
  });

  test('填不存在的完整文件路径（带扩展名）：创建父目录并替换为新文件名', () async {
    final root = Directory.systemTemp.createTempSync('ghs_move_file_new_');
    addTearDown(() => root.deleteSync(recursive: true));
    final srcDir = Directory('${root.path}${Platform.pathSeparator}dl')..createSync();
    final srcPath = '${srcDir.path}${Platform.pathSeparator}demo.exe';
    File(srcPath).writeAsStringSync('NEW');
    final dstPath =
        '${root.path}${Platform.pathSeparator}newdir${Platform.pathSeparator}App.exe';

    final sub = Subscription(
      id: 's4',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      postAction: PostAction.move,
      moveDir: dstPath,
    );
    final task = DownloadTask(
      taskId: 't4',
      name: 'demo.exe',
      rawStatus: 'completed',
      outputFolder: srcDir.path,
      files: [srcPath],
    );

    await PostActionService().execute(sub, task);
    expect(File(dstPath).readAsStringSync(), 'NEW');
  });

  test('下载目录与移动目录相同：不删除文件', () async {
    final root = Directory.systemTemp.createTempSync('ghs_move_same_');
    addTearDown(() => root.deleteSync(recursive: true));
    final path = '${root.path}${Platform.pathSeparator}note.exe';
    File(path).writeAsStringSync('DATA');
    final sub = Subscription(
      id: 's2',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      postAction: PostAction.move,
      moveDir: root.path,
    );
    final task = DownloadTask(
      taskId: 't2',
      name: 'note.exe',
      rawStatus: 'completed',
      outputFolder: root.path,
      files: [path],
    );
    await PostActionService().execute(sub, task);
    expect(File(path).existsSync(), isTrue);
  });
}
