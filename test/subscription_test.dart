import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/models/subscription.dart';

Subscription _sub({
  String? lastVersion,
  String? lastAssetUpdatedAt,
  String? downloadedVersion,
  String? downloadedAssetUpdatedAt,
}) {
  return Subscription(
    id: 'libnyanpasu/clash-nyanpasu/pre-release_1',
    sourceUrl:
        'https://github.com/libnyanpasu/clash-nyanpasu/releases/tag/pre-release',
    owner: 'libnyanpasu',
    repo: 'clash-nyanpasu',
    tag: 'pre-release',
    pattern: 'Clash.Nyanpasu_2.1.0_x64-setup.exe',
    lastVersion: lastVersion,
    lastAssetUpdatedAt: lastAssetUpdatedAt,
    downloadedVersion: downloadedVersion,
    downloadedAssetUpdatedAt: downloadedAssetUpdatedAt,
  );
}

void main() {
  test('版本号变化时判定为有更新', () {
    final s = _sub(
      lastVersion: 'v1.0.1',
      lastAssetUpdatedAt: '2026-12-31T03:27:13Z',
      downloadedVersion: 'v1.0.0',
      downloadedAssetUpdatedAt: '2026-12-30T03:27:13Z',
    );
    expect(s.hasUpdate, isTrue);
    expect(s.hasNew, isTrue);
  });

  test('滚动 Tag 版本号不变但更新时间变晚，也判定为有更新', () {
    final s = _sub(
      lastVersion: 'pre-release',
      lastAssetUpdatedAt: '2026-12-31T03:27:13Z',
      downloadedVersion: 'pre-release',
      downloadedAssetUpdatedAt: '2026-12-30T02:01:30Z',
    );
    expect(s.hasUpdate, isTrue);
    expect(s.hasNew, isTrue);
  });

  test('版本号与更新时间都一致时无更新', () {
    final s = _sub(
      lastVersion: 'pre-release',
      lastAssetUpdatedAt: '2026-12-31T03:27:13Z',
      downloadedVersion: 'pre-release',
      downloadedAssetUpdatedAt: '2026-12-31T03:27:13Z',
    );
    expect(s.hasUpdate, isFalse);
    expect(s.hasNew, isFalse);
  });

  test('从未下载过时展示红点', () {
    final s = _sub(
      lastVersion: 'pre-release',
      lastAssetUpdatedAt: '2026-12-31T03:27:13Z',
    );
    expect(s.hasUpdate, isFalse);
    expect(s.hasNew, isTrue);
  });

  test('lastTaskId 持久化与清除：任务完成后仍保留，用于主页卡片进度与操作', () {
    const s = Subscription(
      id: 'x',
      sourceUrl: 'https://github.com/a/b',
      owner: 'a',
      repo: 'b',
      pattern: '',
      lastTaskId: 'tsk_1',
    );
    final json = s.toJson();
    expect(json['last_task_id'], 'tsk_1');
    final back = Subscription.fromJson(json);
    expect(back.lastTaskId, 'tsk_1');
    // 清除 sentTaskId 不影响 lastTaskId
    final cleared = back.copyWith(clearSentTask: true);
    expect(cleared.lastTaskId, 'tsk_1');
    // 删除任务时一并清除
    final removed = back.copyWith(clearSentTask: true, clearLastTaskId: true);
    expect(removed.lastTaskId, isNull);
    expect(removed.sentTaskId, isNull);
  });
}
