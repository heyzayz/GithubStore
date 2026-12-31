import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/models/github_asset.dart';
import 'package:github_store/services/github_service.dart';

void main() {
  test('普通 Release：展示 Release 发布时间，忽略后来编辑说明导致的 updated_at', () {
    final release = ReleaseResult(
      version: 'v1.3.5+0',
      publishedAt: '2026-12-30T14:49:20Z',
      updatedAt: '2026-12-31T03:44:53Z',
      assets: const [],
      releaseUrl: null,
    );
    const asset = GithubAsset(
      id: '1',
      name: 'BiliSail-1.3.5+0-windows-x64.exe',
      updatedAt: '2026-12-30T14:33:08Z',
    );
    expect(resolveReleaseDisplayTime(release, asset), '2026-12-30T14:49:20Z');
  });

  test('滚动 Tag：published_at 过期时取附件与 Release updated_at 中较晚者', () {
    final release = ReleaseResult(
      version: 'pre-release',
      publishedAt: '2023-11-11T14:20:52Z',
      updatedAt: '2026-12-31T03:27:13Z',
      assets: const [],
      releaseUrl: null,
    );
    const asset = GithubAsset(
      id: '2',
      name: 'Clash.Nyanpasu_2.1.0_fixed-webview-x64-setup.exe',
      updatedAt: '2026-12-30T02:01:30Z',
    );
    expect(resolveReleaseDisplayTime(release, asset), '2026-12-31T03:27:13Z');
  });

  test('滚动 Tag 但附件时间更晚时取附件时间', () {
    final release = ReleaseResult(
      version: 'pre-release',
      publishedAt: '2023-11-11T14:20:52Z',
      updatedAt: '2026-12-30T02:01:30Z',
      assets: const [],
      releaseUrl: null,
    );
    const asset = GithubAsset(
      id: '3',
      name: 'Clash.Nyanpasu_2.1.0_fixed-webview-x64-setup.exe',
      updatedAt: '2026-12-31T01:00:00Z',
    );
    expect(resolveReleaseDisplayTime(release, asset), '2026-12-31T01:00:00Z');
  });

  test('没有匹配附件时回退到 Release 发布时间', () {
    final release = ReleaseResult(
      version: 'v1.0.0',
      publishedAt: '2026-12-30T14:49:20Z',
      updatedAt: '2026-12-31T03:44:53Z',
      assets: const [],
      releaseUrl: null,
    );
    expect(resolveReleaseDisplayTime(release, null), '2026-12-30T14:49:20Z');
  });

  test('未匹配到附件且为滚动 Tag（published 远早于 updated）时取 updated_at', () {
    final release = ReleaseResult(
      version: 'pre-release',
      publishedAt: '2023-11-11T14:20:52Z',
      updatedAt: '2026-12-31T03:27:13Z',
      assets: const [],
      releaseUrl: null,
    );
    expect(resolveReleaseDisplayTime(release, null), '2026-12-31T03:27:13Z');
  });
}
