import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/models/download_task.dart';
import 'package:github_store/models/subscription.dart';
import 'package:github_store/services/post_action_service.dart';

String _p(String dir, String name) => '$dir${Platform.pathSeparator}$name';

File _makeZip(Directory dir, String name, Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((path, bytes) {
    archive.addFile(ArchiveFile.bytes(path, bytes));
  });
  final zip = File(_p(dir.path, name));
  zip.writeAsBytesSync(ZipEncoder().encodeBytes(archive));
  return zip;
}

DownloadTask _task(String path, String name, String outputFolder) =>
    DownloadTask(
      taskId: 't',
      name: name,
      rawStatus: 'completed',
      outputFolder: outputFolder,
      files: [path],
    );

Subscription _sub(PostAction action, String target) => Subscription(
      id: 's',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      postAction: action,
      moveDir: target,
    );

void main() {
  test('解压 zip 整体到目录：自动去掉唯一的顶层文件夹，不产生多余嵌套', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dst = _p(root.path, 'app');
    final zip = _makeZip(dl, 'app.zip', {
      'app-1.0/app.exe': [1, 2, 3],
      'app-1.0/lib/foo.dll': [4, 5],
      '__MACOSX/._app.exe': [9],
    });

    final result = await PostActionService().execute(
      _sub(PostAction.extractAll, dst),
      _task(zip.path, 'app.zip', dl.path),
    );

    expect(result.ok, isTrue, reason: result.message);
    expect(File(_p(dst, 'app.exe')).readAsBytesSync(), [1, 2, 3]);
    expect(File(_p(_p(dst, 'lib'), 'foo.dll')).readAsBytesSync(), [4, 5]);
    // 不出现 dst/app-1.0 这样的多余嵌套，也不解压 __MACOSX。
    expect(Directory(_p(dst, 'app-1.0')).existsSync(), isFalse);
    expect(Directory(_p(dst, '__MACOSX')).existsSync(), isFalse);
    // 原 zip 保留。
    expect(File(zip.path).existsSync(), isTrue);
  });

  test('解压 zip 整体到目录：多个顶层条目时原样解压', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_multi_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dst = _p(root.path, 'out');
    final zip = _makeZip(dl, 'flat.zip', {
      'readme.txt': [65],
      'bin/tool.exe': [66],
    });

    final result = await PostActionService().execute(
      _sub(PostAction.extractAll, dst),
      _task(zip.path, 'flat.zip', dl.path),
    );

    expect(result.ok, isTrue, reason: result.message);
    expect(File(_p(dst, 'readme.txt')).readAsBytesSync(), [65]);
    expect(File(_p(_p(dst, 'bin'), 'tool.exe')).readAsBytesSync(), [66]);
  });

  test('解压 zip 整体到目录：拒绝 Zip Slip 越权路径', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_slip_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dst = _p(root.path, 'out');
    final zip = _makeZip(dl, 'evil.zip', {
      '../evil.txt': [1],
    });

    final result = await PostActionService().execute(
      _sub(PostAction.extractAll, dst),
      _task(zip.path, 'evil.zip', dl.path),
    );

    expect(result.ok, isFalse);
    expect(result.message, contains('非法路径'));
    expect(File(_p(root.path, 'evil.txt')).existsSync(), isFalse);
  });

  test('提取压缩包内单个 exe 到目录：保留原文件名、不保留 zip 内子目录', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_exe_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dst = _p(root.path, 'app');
    final zip = _makeZip(dl, 'tool.zip', {
      'pkg/sub/tool.exe': [7, 8, 9],
      'pkg/readme.txt': [1],
    });

    final result = await PostActionService().execute(
      _sub(PostAction.extractExe, dst),
      _task(zip.path, 'tool.zip', dl.path),
    );

    expect(result.ok, isTrue, reason: result.message);
    expect(File(_p(dst, 'tool.exe')).readAsBytesSync(), [7, 8, 9]);
    expect(Directory(_p(dst, 'pkg')).existsSync(), isFalse);
    expect(File(_p(dst, 'readme.txt')).existsSync(), isFalse);
  });

  test('提取压缩包内单个 exe 到指定路径：自动改名为目标文件名并覆盖旧文件', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_exe_path_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dstDir = Directory(_p(root.path, 'app'))..createSync();
    final dstPath = _p(dstDir.path, 'Clash Nyanpasu.exe');
    File(dstPath).writeAsBytesSync([0]);
    final zip = _makeZip(dl, 'clash.zip', {
      'Clash.Nyanpasu_2.1.1_x64/Clash.Nyanpasu_2.1.1_x64.exe': [1, 2, 3],
      'Clash.Nyanpasu_2.1.1_x64/READ ME.txt': [4],
    });

    final result = await PostActionService().execute(
      _sub(PostAction.extractExeToPath, dstPath),
      _task(zip.path, 'clash.zip', dl.path),
    );

    expect(result.ok, isTrue, reason: result.message);
    expect(File(dstPath).readAsBytesSync(), [1, 2, 3]);
    // 不应按压缩包内原文件名生成文件。
    expect(
      File(_p(dstDir.path, 'Clash.Nyanpasu_2.1.1_x64.exe')).existsSync(),
      isFalse,
    );
    expect(result.message, contains('改名'));
  });

  test('提取压缩包内单个 exe 到指定路径：父目录不存在时自动创建', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_exe_new_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dstPath = _p(_p(root.path, 'newdir'), 'Renamed.exe');
    final zip = _makeZip(dl, 'tool.zip', {'orig.exe': [5, 6]});

    final result = await PostActionService().execute(
      _sub(PostAction.extractExeToPath, dstPath),
      _task(zip.path, 'tool.zip', dl.path),
    );

    expect(result.ok, isTrue, reason: result.message);
    expect(File(dstPath).readAsBytesSync(), [5, 6]);
  });

  test('提取压缩包内单个 exe：存在多个 exe 时报错', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_exe_multi_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dst = _p(root.path, 'app');
    final zip = _makeZip(dl, 'multi.zip', {
      'a.exe': [1],
      'b.exe': [2],
    });

    final result = await PostActionService().execute(
      _sub(PostAction.extractExe, dst),
      _task(zip.path, 'multi.zip', dl.path),
    );

    expect(result.ok, isFalse);
    expect(result.message, contains('多个 .exe'));
    expect(result.message, contains('a.exe'));
    expect(result.message, contains('b.exe'));
    expect(Directory(dst).existsSync(), isFalse);
  });

  test('提取压缩包内单个 exe：压缩包没有 exe 时报错', () async {
    final root = Directory.systemTemp.createTempSync('ghs_unzip_exe_none_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dl = Directory(_p(root.path, 'dl'))..createSync();
    final dst = _p(root.path, 'app');
    final zip = _makeZip(dl, 'none.zip', {'readme.txt': [1]});

    final result = await PostActionService().execute(
      _sub(PostAction.extractExe, dst),
      _task(zip.path, 'none.zip', dl.path),
    );

    expect(result.ok, isFalse);
    expect(result.message, contains('没有找到 .exe'));
  });

  test('新增解压动作的 id 序列化与持久化', () {
    expect(PostActionX.fromId('extractAll'), PostAction.extractAll);
    expect(PostActionX.fromId('extractExe'), PostAction.extractExe);
    expect(PostActionX.fromId('extractExeToPath'), PostAction.extractExeToPath);
    const s = Subscription(
      id: 's',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      postAction: PostAction.extractExeToPath,
      moveDir: r'D:\Software\App\App.exe',
    );
    final back = Subscription.fromJson(s.toJson());
    expect(back.postAction, PostAction.extractExeToPath);
    expect(back.moveDir, r'D:\Software\App\App.exe');
  });
}
