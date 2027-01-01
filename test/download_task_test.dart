import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/models/download_task.dart';

void main() {
  test('解析 ghd tasks 真实输出字段', () {
    final task = DownloadTask.fromJson({
      'taskId': 'tsk_44f6129d77ac4da3a3842b048304f3f0',
      'name': 'Clash.Nyanpasu_2.1.0_x64-setup.exe',
      'status': 'completed',
      'progress': 100.0,
      'fileSize': 161125100,
      'outputFolder': 'C:\\Users\\user\\Downloads',
      'error': null,
      'files': [],
    });

    expect(task.taskId, 'tsk_44f6129d77ac4da3a3842b048304f3f0');
    expect(task.name, 'Clash.Nyanpasu_2.1.0_x64-setup.exe');
    expect(task.status, DownloadStatus.completed);
    expect(task.progress, 100.0);
    expect(task.statusText, '已完成');
    expect(task.sizeText, contains('MB'));
  });

  test('状态枚举映射：下载中 / 暂停 / 失败', () {
    expect(DownloadTask.fromJson({'status': 'downloading'}).status,
        DownloadStatus.active);
    expect(DownloadTask.fromJson({'status': 'running'}).status,
        DownloadStatus.active);
    expect(DownloadTask.fromJson({'status': 'waiting'}).status,
        DownloadStatus.active);
    expect(DownloadTask.fromJson({'status': 'paused'}).status,
        DownloadStatus.paused);
    expect(DownloadTask.fromJson({'status': 'failed'}).status,
        DownloadStatus.failed);
    expect(DownloadTask.fromJson({'status': 'weird'}).status,
        DownloadStatus.unknown);
  });

  test('fullPath：ghd tasks 无 files 时用 outputFolder + name；相对路径按目录拼接', () {
    final zip = DownloadTask.fromJson({
      'taskId': 't1',
      'name': 'reims-go-v0.3.2-alpha.2-windows-amd64(1).zip',
      'status': 'completed',
      'progress': 100.0,
      'fileSize': 10547442,
      'outputFolder': r'D:\Downloads',
    });
    expect(zip.fullPath, r'D:\Downloads\reims-go-v0.3.2-alpha.2-windows-amd64(1).zip');

    final rel = DownloadTask.fromJson({
      'taskId': 't2',
      'name': 'a.zip',
      'status': 'completed',
      'outputFolder': r'D:\Downloads',
      'files': ['sub\\a.zip'],
    });
    expect(rel.fullPath, r'D:\Downloads\sub\a.zip');

    final abs = DownloadTask.fromJson({
      'taskId': 't3',
      'name': 'a.zip',
      'status': 'completed',
      'outputFolder': r'D:\Downloads',
      'files': [r'E:\other\a.zip'],
    });
    expect(abs.fullPath, r'E:\other\a.zip');
  });
}
