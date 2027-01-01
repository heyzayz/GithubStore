import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/services/post_action_service.dart';

void main() {
  test('识别静默安装调用：安装包文件名 + /S 参数', () {
    expect(
      isSilentInstallInvocation(
          'Clash.Nyanpasu_2.1.1-alpha+938ab17_x64-installer.exe', ['/S', '/R', '/NS']),
      isTrue,
    );
    expect(isSilentInstallInvocation('Clash.Verge_2.6.0_x64-setup.exe', ['/S']), isTrue);
    // 便携版单文件程序即使带 /S 也不按静默安装流程处理
    expect(isSilentInstallInvocation('BiliSail-v1.3.5-windows-x64.exe', ['/S']), isFalse);
    expect(isSilentInstallInvocation('setup.exe', []), isFalse);
  });

  test('解析卸载注册表 JSON（单个对象 / 数组 / BOM）', () {
    const single = '\uFEFF{"key":"HKEY_LOCAL_MACHINE\\\\...\\\\Uninstall\\\\Clash Nyanpasu",'
        '"displayName":"Clash Nyanpasu","displayVersion":"2.1.1-alpha+938ab17",'
        '"installLocation":"\\"D:\\\\Software\\\\LaunchStartup\\\\VPN\\\\Clash Nyanpasu\\"",'
        '"displayIcon":"\\"D:\\\\Software\\\\LaunchStartup\\\\VPN\\\\Clash Nyanpasu\\\\Clash Nyanpasu.exe\\"",'
        '"uninstallString":"\\"D:\\\\Software\\\\LaunchStartup\\\\VPN\\\\Clash Nyanpasu\\\\uninstall.exe\\""}';
    final entries = parseUninstallEntries(single);
    expect(entries, hasLength(1));
    expect(entries.first.displayName, 'Clash Nyanpasu');
    expect(entries.first.displayVersion, '2.1.1-alpha+938ab17');
    expect(parseUninstallEntries('[]'), isEmpty);
    expect(parseUninstallEntries('not json'), isEmpty);
  });

  test('解析 DisplayIcon 路径（引号、逗号图标编号）', () {
    expect(parseIconExePath('"D:\\App\\Clash Nyanpasu.exe",0'),
        'D:\\App\\Clash Nyanpasu.exe');
    expect(parseIconExePath('D:\\App\\app.exe,0'), 'D:\\App\\app.exe');
    expect(parseIconExePath('D:\\App\\app.dll,0'), isNull);
    expect(parseIconExePath(''), isNull);
  });

  test('安装前后对比：挑出本次新增/更新的 Clash Nyanpasu，忽略其它无关变化', () {
    const oldEntry = InstalledAppEntry(
      key: r'HKEY_LOCAL_MACHINE\Software\...\Uninstall\Clash Nyanpasu',
      displayName: 'Clash Nyanpasu',
      displayVersion: '2.1.0',
      installLocation: r'"D:\Software\LaunchStartup\VPN\Clash Nyanpasu"',
      displayIcon: r'"D:\Software\LaunchStartup\VPN\Clash Nyanpasu\Clash Nyanpasu.exe"',
      uninstallString: r'"D:\Software\LaunchStartup\VPN\Clash Nyanpasu\uninstall.exe"',
    );
    const newEntry = InstalledAppEntry(
      key: r'HKEY_LOCAL_MACHINE\Software\...\Uninstall\Clash Nyanpasu',
      displayName: 'Clash Nyanpasu',
      displayVersion: '2.1.1-alpha+938ab17',
      installLocation: r'"D:\Software\LaunchStartup\VPN\Clash Nyanpasu"',
      displayIcon: r'"D:\Software\LaunchStartup\VPN\Clash Nyanpasu\Clash Nyanpasu.exe"',
      uninstallString: r'"D:\Software\LaunchStartup\VPN\Clash Nyanpasu\uninstall.exe"',
    );
    const unrelated = InstalledAppEntry(
      key: r'HKEY_LOCAL_MACHINE\Software\...\Uninstall\WebView2',
      displayName: 'Microsoft Edge WebView2 Runtime',
      displayVersion: '120.0',
      installLocation: r'C:\Program Files (x86)\Microsoft\EdgeWebView',
      displayIcon: '',
      uninstallString: '',
    );
    final picked = pickInstalledEntry(
      before: const [oldEntry],
      after: const [newEntry, unrelated],
      installerFileName:
          'Clash.Nyanpasu_2.1.1-alpha+938ab17_x64-installer.exe',
    );
    expect(picked, isNotNull);
    expect(picked!.displayName, 'Clash Nyanpasu');
    expect(picked.displayVersion, '2.1.1-alpha+938ab17');
  });

  test('同版本覆盖安装（注册表无变化）也能按名称找到条目', () {
    const entry = InstalledAppEntry(
      key: r'HKEY_LOCAL_MACHINE\Software\...\Uninstall\Clash Nyanpasu',
      displayName: 'Clash Nyanpasu',
      displayVersion: '2.1.1',
      installLocation: r'D:\Software\LaunchStartup\VPN\Clash Nyanpasu',
      displayIcon: '',
      uninstallString: '',
    );
    final picked = pickInstalledEntry(
      before: const [entry],
      after: const [entry],
      installerFileName: 'Clash.Nyanpasu_2.1.1_x64-installer.exe',
    );
    expect(picked, isNotNull);
    expect(picked!.displayName, 'Clash Nyanpasu');
  });

  test('解析安装后的主程序：优先 DisplayIcon，其次安装目录内按名称匹配', () {
    final root = Directory.systemTemp.createTempSync('ghs_install_');
    addTearDown(() => root.deleteSync(recursive: true));
    final dir = '${root.path}${Platform.pathSeparator}Clash Nyanpasu';
    Directory(dir).createSync();
    File('${dir}${Platform.pathSeparator}uninstall.exe').writeAsStringSync('x');
    File('${dir}${Platform.pathSeparator}update.exe').writeAsStringSync('x');
    File('${dir}${Platform.pathSeparator}Clash Nyanpasu.exe').writeAsStringSync('x');

    final entry = InstalledAppEntry(
      key: 'k',
      displayName: 'Clash Nyanpasu',
      displayVersion: '2.1.1',
      installLocation: '"$dir"',
      displayIcon: r'"D:\not\exists\old.exe",0',
      uninstallString: '"$dir\\uninstall.exe"',
    );
    final exe = resolveLaunchExe(entry);
    expect(exe, '${dir}${Platform.pathSeparator}Clash Nyanpasu.exe');
  });
}
