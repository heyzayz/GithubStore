import 'package:flutter_test/flutter_test.dart';
import 'package:github_store/services/accel_service.dart';
import 'package:github_store/services/app_state.dart';

void main() {
  const original = 'https://github.com/owner/repo/releases/download/v1/a.exe';

  test('内置默认加速源包含三个指定地址', () {
    expect(defaultAccelSources, [
      'https://gh-proxy.com/{url}',
      'https://cdn.gh-proxy.org/{url}',
      'https://ghproxy.053000.xyz/{url}',
    ]);
  });

  test('{url} 占位符被替换为原始链接', () {
    expect(
      buildAccelUrl('https://gh-proxy.com/{url}', original),
      'https://gh-proxy.com/$original',
    );
  });

  test('没有占位符时追加原始链接（自动补斜杠）', () {
    expect(
      buildAccelUrl('https://gh-proxy.com', original),
      'https://gh-proxy.com/$original',
    );
    expect(
      buildAccelUrl('https://gh-proxy.com/', original),
      'https://gh-proxy.com/$original',
    );
    expect(
      buildAccelUrl('https://x.com/?url=', original),
      'https://x.com/?url=$original',
    );
  });

  test('加速源开关与当前选中源生效', () {
    final state = AppState();
    expect(state.accelEnabled, isTrue);
    expect(state.activeAccelSource, defaultAccelSources.first);
    expect(state.resolveDownloadUrl(original), 'https://gh-proxy.com/$original');
  });
}
