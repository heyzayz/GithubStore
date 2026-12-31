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
    expect(DownloadTask.fromJson({'status': 'paused'}).status,
        DownloadStatus.paused);
    expect(DownloadTask.fromJson({'status': 'failed'}).status,
        DownloadStatus.failed);
    expect(DownloadTask.fromJson({'status': 'weird'}).status,
        DownloadStatus.unknown);
  });
}
