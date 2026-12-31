/// 解析用户填写的 GitHub 仓库链接，提取 owner / repo / 固定 tag。
///
/// 支持的链接形态：
/// - https://github.com/owner/repo
/// - https://github.com/owner/repo/releases
/// - https://github.com/owner/repo/releases/tag/v1.2.3
/// - https://github.com/owner/repo/releases/latest
/// - owner/repo
class ParsedRepo {
  final String owner;
  final String repo;
  final String? tag;

  const ParsedRepo({required this.owner, required this.repo, this.tag});
}

ParsedRepo? parseGithubUrl(String input) {
  var raw = input.trim();
  if (raw.isEmpty) return null;

  var body = raw;
  final uri = Uri.tryParse(raw);
  if (uri != null && uri.host.toLowerCase().contains('github.com')) {
    body = uri.path;
  } else {
    body = body.replaceFirst(RegExp(r'^https?://[^/]+/'), '');
  }

  final segments =
      body.split('/').where((s) => s.isNotEmpty).toList(growable: false);
  if (segments.length >= 2 && segments[0].isNotEmpty && segments[1].isNotEmpty) {
    final owner = segments[0];
    final repo = segments[1];
    String? tag;
    if (segments.length >= 4 && segments[2] == 'releases') {
      if (segments[3] == 'tag' && segments.length >= 5) {
        tag = segments[4];
      } else if (segments[3] == 'latest') {
        tag = null;
      }
    }
    return ParsedRepo(owner: owner, repo: repo, tag: tag);
  }
  return null;
}

/// 需要在正则中转义的字符。
const _regexSpecials = {
  '\\', '.', '+', '*', '?', '(', ')', '[', ']', '{', '}', '|', '^', r'$',
};

String _escapeRegExp(String s) {
  final sb = StringBuffer();
  for (final ch in s.split('')) {
    if (_regexSpecials.contains(ch)) sb.write('\\');
    sb.write(ch);
  }
  return sb.toString();
}

/// 把模板里的 `{version}` 占位符替换为实际版本，生成精确匹配正则。
/// 版本号允许前导 `v`（tag 为 `v1.2.3`、附件名为 `1.2.3` 的情况）。
RegExp? _buildPatternRegex(String pattern, String version) {
  final p = pattern.trim();
  if (p.isEmpty) return null;
  final ver = version.trim().replaceFirst(RegExp(r'^v'), '');
  final verEsc = _escapeRegExp(ver);
  if (p.contains('{version}')) {
    final parts = p.split('{version}');
    final escaped = parts.map(_escapeRegExp).join('v?$verEsc');
    return RegExp('^$escaped\$', caseSensitive: false);
  }
  return RegExp('^${_escapeRegExp(p)}\$', caseSensitive: false);
}

/// 从模板里解析期望的架构：x64 / arm64 / null（未指定）。
String? _archHint(String pattern) {
  final p = pattern.toLowerCase();
  if (p.contains('arm64') || p.contains('aarch64')) return 'arm64';
  if (p.contains('x64') || p.contains('x86_64') || p.contains('amd64')) {
    return 'x64';
  }
  return null;
}

/// 在候选附件名中按模板 / 全名匹配最佳附件名。
///
/// 匹配优先级：
/// 1. 模板为空：回退到平台关键词过滤，并按架构提示优先选 x64 安装包；
/// 2. 模板含 `{version}`：精确匹配替换后的文件名（容忍版本前导 v）；
/// 3. 模板为完整文件名 / 片段：先精确匹配，其次包含匹配。
///
/// 模板已填写但匹配不上时返回 null（不再兜底挑别的架构 / 别的包），由用户手动选择。
String? matchAssetName({
  required List<String> assetNames,
  required String pattern,
  required String version,
}) {
  if (assetNames.isEmpty) return null;

  final trimmed = pattern.trim();
  if (trimmed.isEmpty) {
    // 空模板：过滤校验 / 文档类附件，按架构提示优先选择安装包。
    return _fallbackWindowsAsset(assetNames, pattern);
  }

  final regex = _buildPatternRegex(trimmed, version);

  if (regex != null) {
    for (final name in assetNames) {
      if (regex.hasMatch(name)) return name;
    }
  }

  // 模板写了片段时再做包含匹配（含 {version} 占位符的模板不做片段包含）。
  final fragment = trimmed.toLowerCase();
  if (!fragment.contains('{version}')) {
    for (final name in assetNames) {
      if (name.toLowerCase().contains(fragment)) return name;
    }
  }

  // 模板已填写但匹配不上：不自动选中任何附件。
  return null;
}

final _excludeSuffix = RegExp(
  r'\.(sha256|sha256sum|sig|asc|txt|json|yml|yaml|map|dmg|cer|md|apk|ipa|deb|AppImage|flatpak|msix)$',
  caseSensitive: false,
);
final _winKeywords = RegExp(
  r'(windows|win|x64|x86_64|amd64|arm64|aarch64|\.exe|\.msi|\.zip)',
  caseSensitive: false,
);

bool _isX64(String n) =>
    RegExp(r'(x64|x86_64|amd64)', caseSensitive: false).hasMatch(n);
bool _isArm64(String n) =>
    RegExp(r'(arm64|aarch64)', caseSensitive: false).hasMatch(n);

String? _fallbackWindowsAsset(List<String> names, String pattern) {
  final hint = _archHint(pattern);
  final filtered = names.where((n) => !_excludeSuffix.hasMatch(n)).toList();
  final windows = filtered.where((n) => _winKeywords.hasMatch(n)).toList();
  final pool = windows.isNotEmpty ? windows : filtered;
  if (pool.isEmpty) return null;

  int score(String n) {
    var s = 0;
    final lower = n.toLowerCase();
    if (hint != null) {
      if (hint == 'x64' && _isX64(n)) s += 3;
      if (hint == 'arm64' && _isArm64(n)) s += 3;
    } else {
      // 未指定架构时，x64 优先，避免在 x64 机器上误选 arm64。
      if (_isX64(n)) s += 2;
      if (_isArm64(n)) s -= 1;
    }
    // 安装包优先于压缩包。
    if (lower.endsWith('.exe') || lower.endsWith('.msi')) s += 1;
    return s;
  }

  pool.sort((a, b) => score(b).compareTo(score(a)));

  for (final ext in const ['.exe', '.msi', '.zip']) {
    final hit = pool.where((n) => n.toLowerCase().endsWith(ext)).toList();
    if (hit.isNotEmpty) return hit.first;
  }
  return pool.first;
}

/// 从附件名里提取版本号（用于兜底展示）。
final _versionReg = RegExp(
  r'(\d+\.\d+(?:\.\d+)*(?:[-_+][A-Za-z0-9.]+)?)',
);

String? extractVersionFromName(String name) {
  final m = _versionReg.firstMatch(name);
  return m?.group(1);
}
