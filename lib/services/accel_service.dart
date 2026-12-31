import 'dart:async';
import 'dart:io';

/// 内置的 GitHub 下载加速源，`{url}` 会被替换为原始下载链接。
const List<String> defaultAccelSources = [
  'https://gh-proxy.com/{url}',
  'https://cdn.gh-proxy.org/{url}',
  'https://ghproxy.053000.xyz/{url}',
];

/// 测速用的真实 GitHub Release 附件（本项目自己的发布包，约 15MB），
/// 只读取前 [maxBytes] 字节用于计算速度。
const String accelTestUrl =
    'https://github.com/heyzayz/GithubStore/releases/download/v1.0.0/GithubStore-v1.0.0-windows-x64.zip';

/// 把原始下载链接套进加速源模板：
/// - 模板含 `{url}` 占位符：直接替换；
/// - 模板以 `=` 或 `?` 结尾（如 `https://x.com/?url=`）：直接拼接；
/// - 其它情况：按 `模板 + 原始链接` 拼接（自动补一个 `/`）。
String buildAccelUrl(String template, String originalUrl) {
  final t = template.trim();
  if (t.isEmpty) return originalUrl;
  if (t.contains('{url}')) return t.replaceAll('{url}', originalUrl);
  if (t.endsWith('=') || t.endsWith('?')) return '$t$originalUrl';
  return t.endsWith('/') ? '$t$originalUrl' : '$t/$originalUrl';
}

/// 单个加速源的测速结果。
class AccelTestResult {
  final int elapsedMs;
  final int bytes;
  final String? error;

  const AccelTestResult({
    required this.elapsedMs,
    required this.bytes,
    this.error,
  });

  const AccelTestResult.failed(this.error)
      : elapsedMs = 0,
        bytes = 0;

  bool get ok => error == null && bytes > 0;

  /// 估算速度（KB/s）。
  double get kbps => ok ? bytes / 1024 / (elapsedMs / 1000) : 0;
}

/// 加速源测速：通过该加速源请求一段真实的 GitHub 下载内容，统计耗时与速度。
class AccelService {
  static const int defaultMaxBytes = 1024 * 1024; // 1 MB

  /// 单个加速源测速总超时时间。
  static const Duration testTimeout = Duration(seconds: 20);

  static Future<AccelTestResult> test(
    String template, {
    String testUrl = accelTestUrl,
    int maxBytes = defaultMaxBytes,
    Duration timeout = testTimeout,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..userAgent = 'GithubStore/1.0';
    try {
      return await _run(client, template, testUrl, maxBytes, timeout)
          .timeout(timeout, onTimeout: () => const AccelTestResult.failed('测速超时（20 秒）'));
    } catch (e) {
      return AccelTestResult.failed(_shortError(e));
    } finally {
      client.close(force: true);
    }
  }

  static Future<AccelTestResult> _run(
    HttpClient client,
    String template,
    String testUrl,
    int maxBytes,
    Duration timeout,
  ) async {
    final sw = Stopwatch()..start();
    final url = buildAccelUrl(template, testUrl);
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      return const AccelTestResult.failed('加速源格式无效');
    }
    final req = await client.getUrl(uri).timeout(timeout);
    req.followRedirects = true;
    req.maxRedirects = 5;
    final resp = await req.close().timeout(timeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      await resp.drain<void>().catchError((_) {});
      return AccelTestResult.failed('HTTP ${resp.statusCode}');
    }
    var bytes = 0;
    await for (final chunk in resp.timeout(timeout)) {
      bytes += chunk.length;
      if (bytes >= maxBytes) break;
    }
    sw.stop();
    if (bytes <= 0) {
      return AccelTestResult(
          elapsedMs: sw.elapsedMilliseconds, bytes: 0, error: '无数据返回');
    }
    return AccelTestResult(elapsedMs: sw.elapsedMilliseconds, bytes: bytes);
  }

  static String _shortError(Object e) {
    if (e is TimeoutException) return '连接超时';
    if (e is SocketException) {
      final msg = e.message.trim();
      return msg.isEmpty ? '网络错误' : msg;
    }
    if (e is HandshakeException) return 'TLS 握手失败';
    final s = e.toString();
    return s.length > 60 ? '${s.substring(0, 60)}…' : s;
  }
}
