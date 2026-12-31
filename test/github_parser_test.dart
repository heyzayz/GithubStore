import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/services/github_parser.dart';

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

    test('模板未指定架构时兜底优先 x64 而非 arm64', () {
      final bili = [
        'BiliSail-1.3.4+7-windows-arm64.exe',
        'BiliSail-1.3.4+7-windows-x64.exe',
      ];
      final hit = matchAssetName(
        assetNames: bili,
        pattern: 'BiliSail-{version}-windows.exe',
        version: '1.3.4+7',
      );
      expect(hit, 'BiliSail-1.3.4+7-windows-x64.exe');
    });
  });
}
