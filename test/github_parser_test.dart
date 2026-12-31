import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/models/github_asset.dart';
import 'package:github_store/services/github_parser.dart';
import 'package:github_store/services/github_service.dart';

void main() {
  group('parseGithubUrl', () {
    test('解析纯 owner/repo', () {
      final r = parseGithubUrl('CKopoer/BiliSail');
      expect(r?.owner, 'CKopoer');
      expect(r?.repo, 'BiliSail');
      expect(r?.tag, isNull);
    });

    test('解析仓库主页链接', () {
      final r = parseGithubUrl('https://github.com/CKopoer/BiliSail');
      expect(r?.owner, 'CKopoer');
      expect(r?.repo, 'BiliSail');
    });

    test('解析固定 Tag 链接', () {
      final r = parseGithubUrl(
          'https://github.com/libnyanpasu/clash-nyanpasu/releases/tag/pre-release');
      expect(r?.owner, 'libnyanpasu');
      expect(r?.repo, 'clash-nyanpasu');
      expect(r?.tag, 'pre-release');
    });

    test('解析 releases 页面链接（无 tag）', () {
      final r = parseGithubUrl(
          'https://github.com/clash-verge-rev/clash-verge-rev/releases');
      expect(r?.repo, 'clash-verge-rev');
      expect(r?.tag, isNull);
    });
  });

  group('matchAssetName', () {
    final assets = [
      'Clash.Nyanpasu_2.1.0_x64-setup.exe',
      'Clash.Nyanpasu_2.1.0_x64_en-US.msi',
      'Clash.Nyanpasu_2.1.0_arm64-setup.exe',
      'Clash.Nyanpasu_2.1.0_x64-setup.exe.sha256',
    ];

    test('按完整文件名精确匹配', () {
      final hit = matchAssetName(
        assetNames: assets,
        pattern: 'Clash.Nyanpasu_2.1.0_x64-setup.exe',
        version: '2.1.0',
      );
      expect(hit, 'Clash.Nyanpasu_2.1.0_x64-setup.exe');
    });

    test('按 {version} 模板匹配', () {
      final hit = matchAssetName(
        assetNames: assets,
        pattern: 'Clash.Nyanpasu_{version}_x64-setup.exe',
        version: '2.1.0',
      );
      expect(hit, 'Clash.Nyanpasu_2.1.0_x64-setup.exe');
    });

    test('版本号变化时模板仍能匹配', () {
      final hit = matchAssetName(
        assetNames: ['BiliSail-1.4.2-windows-x64.exe', 'BiliSail-1.4.2.zip'],
        pattern: 'BiliSail-{version}-windows-x64.exe',
        version: '1.4.2',
      );
      expect(hit, 'BiliSail-1.4.2-windows-x64.exe');
    });

    test('空模板回退到 Windows exe 优先', () {
      final hit = matchAssetName(
        assetNames: assets,
        pattern: '',
        version: '2.1.0',
      );
      expect(hit, isNotNull);
      expect(hit!.endsWith('.exe'), isTrue);
    });

    test('版本号带前导 v 时仍能匹配，且选中 x64 包', () {
      final bili = [
        'BiliSail-1.3.4+7-windows-arm64.exe',
        'BiliSail-1.3.4+7-windows-x64.exe',
        'BiliSail-1.3.4+7-windows-arm64.msi',
      ];
      final hit = matchAssetName(
        assetNames: bili,
        pattern: 'BiliSail-{version}-windows-x64.exe',
        version: 'v1.3.4+7',
      );
      expect(hit, 'BiliSail-1.3.4+7-windows-x64.exe');
    });

    test('模板匹配不上时不自动兜底，返回 null', () {
      final bili = [
        'BiliSail-1.3.4+7-windows-arm64.exe',
        'BiliSail-1.3.4+7-windows-x64.exe',
      ];
      final hit = matchAssetName(
        assetNames: bili,
        pattern: 'BiliSail-{version}-windows.exe',
        version: '1.3.4+7',
      );
      expect(hit, isNull);
    });

    test('模板写了片段时按包含匹配', () {
      final hit = matchAssetName(
        assetNames: assets,
        pattern: 'x64-setup',
        version: '2.1.0',
      );
      expect(hit, 'Clash.Nyanpasu_2.1.0_x64-setup.exe');
    });

    test('模板与任何附件都不匹配时返回 null', () {
      final hit = matchAssetName(
        assetNames: assets,
        pattern: 'Clash.Nyanpasu_2.1.0_x64-setup.exe.extra',
        version: '2.1.0',
      );
      expect(hit, isNull);
    });
  });

  group('pickAssetForSubscription', () {
    final release = ReleaseResult(
      version: 'v1.3.4+7',
      assets: const [
        GithubAsset(
          id: '1',
          name: 'BiliSail-1.3.4+7-windows-arm64.exe',
          downloadUrl: 'https://github.com/o/r/releases/download/v1.3.4+7/arm64.exe',
        ),
        GithubAsset(
          id: '2',
          name: 'BiliSail-1.3.4+7-windows-x64.exe',
          downloadUrl: 'https://github.com/o/r/releases/download/v1.3.4+7/x64.exe',
        ),
      ],
    );

    test('模板匹配成功时直接用匹配结果', () {
      final a = pickAssetForSubscription(
          release, 'BiliSail-{version}-windows-x64.exe', null);
      expect(a?.name, 'BiliSail-1.3.4+7-windows-x64.exe');
    });

    test('模板匹配失败时不选中任何附件', () {
      final a = pickAssetForSubscription(release, 'not-exist-{version}.exe', null);
      expect(a, isNull);
    });

    test('手动选中的文件名优先于模板', () {
      final a = pickAssetForSubscription(
          release, 'BiliSail-{version}-windows-x64.exe', 'BiliSail-1.3.4+7-windows-arm64.exe');
      expect(a?.name, 'BiliSail-1.3.4+7-windows-arm64.exe');
    });

    test('手动选中的文件在当前 Release 中不存在时回退按模板匹配', () {
      final a = pickAssetForSubscription(
          release, 'BiliSail-{version}-windows-x64.exe', 'old-name.exe');
      expect(a?.name, 'BiliSail-1.3.4+7-windows-x64.exe');
    });
  });
}
