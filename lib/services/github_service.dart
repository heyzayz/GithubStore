import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/github_asset.dart';
import '../models/subscription.dart';
import 'github_parser.dart';

class ReleaseResult {
  final String version;
  final String? publishedAt;
  final String? updatedAt;
  final List<GithubAsset> assets;
  final String? releaseUrl;

  const ReleaseResult({
    required this.version,
    this.publishedAt,
    this.updatedAt,
    required this.assets,
    this.releaseUrl,
  });
}

/// 计算卡片「最新」处应展示的更新时间：
/// - 普通 Release：取 GitHub 页面显示的发布时间 `published_at`（发布后编辑说明会改 `updated_at`，不能当更新时间）；
/// - 滚动 Tag（如 `pre-release`，`published_at` 远早于资源上传/更新时间）：取附件更新时间与 Release `updated_at` 中较晚者；
/// - 模板未匹配到附件时：普通发布仍取发布时间；若 `updated_at` 比 `published_at` 晚超过 1 天，
///   视为滚动 Tag，取 `updated_at`，保证没匹配到附件时也反映最新一次 Release 更新。
String? resolveReleaseDisplayTime(ReleaseResult release, GithubAsset? asset) {
  final pub = DateTime.tryParse(release.publishedAt ?? '');
  final assetT = DateTime.tryParse(asset?.updatedAt ?? '');
  final upd = DateTime.tryParse(release.updatedAt ?? '');
  final isNormalPublish = () {
    if (pub == null) return false;
    if (assetT != null) return !pub.isBefore(assetT);
    if (upd == null) return true;
    return upd.difference(pub) <= const Duration(days: 1);
  }();
  if (pub != null && isNormalPublish) {
    return release.publishedAt;
  }
  final candidates = <DateTime>[
    if (assetT != null) assetT,
    if (upd != null) upd,
  ];
  if (candidates.isEmpty) {
    return release.publishedAt ?? asset?.updatedAt ?? release.updatedAt;
  }
  candidates.sort();
  final latest = candidates.last;
  if (assetT != null && latest == assetT) return asset?.updatedAt;
  if (upd != null && latest == upd) return release.updatedAt;
  return release.publishedAt ?? asset?.updatedAt ?? release.updatedAt;
}

/// 为一条订阅挑选附件：严格按文件名模板 [pattern] 匹配（模板匹配不到就是 null，不自动兜底）。
GithubAsset? pickAssetForSubscription(
  ReleaseResult release,
  String pattern,
) {
  final names = release.assets.map((a) => a.name).toList();
  final matched = matchAssetName(
    assetNames: names,
    pattern: pattern,
    version: release.version,
  );
  if (matched == null) return null;
  for (final a in release.assets) {
    if (a.name == matched) return a;
  }
  return null;
}

/// 调用 GitHub REST API 查询 Release 与附件。
class GithubService {
  static const _apiHost = 'api.github.com';
  static const _timeout = Duration(seconds: 20);

  final String? token;
  GithubService({this.token});

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'github-store-app',
    };
    final t = token?.trim();
    if (t != null && t.isNotEmpty) {
      headers['Authorization'] = 'Bearer $t';
    }
    return headers;
  }

  /// 校验 Token 是否有效；返回 null 表示有效，否则返回错误描述。
  Future<String?> validateToken(String token) async {
    final t = token.trim();
    if (t.isEmpty) return 'Token 为空';
    try {
      final res = await http
          .get(Uri.https(_apiHost, '/user'),
              headers: {..._headers, 'Authorization': 'Bearer $t'})
          .timeout(_timeout);
      if (res.statusCode == 200) return null;
      if (res.statusCode == 401) return 'Token 无效或已过期（401）';
      if (res.statusCode == 403) return 'Token 被限流或权限不足（403）';
      return '校验失败：HTTP ${res.statusCode}';
    } catch (e) {
      return '网络请求失败：$e';
    }
  }

  /// 查询指定订阅的 Release；固定 tag 走 tags 接口，否则按通道取最新稳定版或最新预览版。
  Future<ReleaseResult> fetchRelease(Subscription sub) async {
    final isTag = sub.mode == ReleaseMode.tag && sub.tag != null;
    final String path;
    if (isTag) {
      path = '/repos/${sub.owner}/${sub.repo}/releases/tags/${Uri.encodeComponent(sub.tag!)}';
    } else if (sub.prerelease) {
      return await _fetchLatestPrerelease(sub);
    } else {
      path = '/repos/${sub.owner}/${sub.repo}/releases/latest';
    }

    final res = await http
        .get(Uri.https(_apiHost, path), headers: _headers)
        .timeout(_timeout);

    if (res.statusCode == 404) {
      // latest 不存在（仓库可能只有 tag 页面无 release），回退到 releases 列表第一条。
      if (!isTag) {
        return _fetchFirstRelease(sub);
      }
      throw const GithubApiException('Release 不存在（404）');
    }
    if (res.statusCode == 401) {
      throw const GithubApiException('Token 无效或已过期（401）');
    }
    if (res.statusCode == 403) {
      throw const GithubApiException('触发 GitHub 限流，请稍后重试或配置 Token（403）');
    }
    if (res.statusCode >= 400) {
      throw GithubApiException('HTTP ${res.statusCode}：${_errorMessage(res.body)}');
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return _fromReleaseJson(json);
  }

  Future<ReleaseResult> _fetchFirstRelease(Subscription sub) async {
    final res = await http
        .get(Uri.https(_apiHost, '/repos/${sub.owner}/${sub.repo}/releases'),
            headers: _headers)
        .timeout(_timeout);
    if (res.statusCode >= 400) {
      throw GithubApiException('HTTP ${res.statusCode}：${_errorMessage(res.body)}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    final valid = list.where((e) => !(e['draft'] == true)).toList();
    if (valid.isEmpty) throw const GithubApiException('仓库暂无 Release');
    return _fromReleaseJson(valid.first as Map<String, dynamic>);
  }

  /// 取最新的预发布版（Pre-release）；若没有则回退到列表第一条非草稿。
  Future<ReleaseResult> _fetchLatestPrerelease(Subscription sub) async {
    final res = await http
        .get(
            Uri.parse(
                'https://$_apiHost/repos/${sub.owner}/${sub.repo}/releases?per_page=20'),
            headers: _headers)
        .timeout(_timeout);
    if (res.statusCode >= 400) {
      throw GithubApiException('HTTP ${res.statusCode}：${_errorMessage(res.body)}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    final valid = list.where((e) => !(e['draft'] == true)).toList();
    if (valid.isEmpty) throw const GithubApiException('仓库暂无 Release');
    Map<String, dynamic>? chosen;
    for (final e in valid) {
      if (e['prerelease'] == true) {
        chosen = Map<String, dynamic>.from(e as Map);
        break;
      }
    }
    chosen ??= Map<String, dynamic>.from(valid.first as Map);
    return _fromReleaseJson(chosen);
  }

  ReleaseResult _fromReleaseJson(Map<String, dynamic> json) {
    final assets = ((json['assets'] as List<dynamic>? ?? [])
        .map((e) => GithubAsset.fromJson(e as Map<String, dynamic>))).toList();
    return ReleaseResult(
      version: json['tag_name'] ?? json['name'] ?? '未知版本',
      publishedAt: json['published_at'],
      updatedAt: json['updated_at'],
      assets: assets,
      releaseUrl: json['html_url'],
    );
  }

  String _errorMessage(String body) {
    try {
      final json = jsonDecode(body) as Map<String, dynamic>;
      return (json['message'] ?? '').toString();
    } catch (_) {
      return body.length > 120 ? body.substring(0, 120) : body;
    }
  }

  /// 按订阅模板在附件中匹配最佳附件（严格整名匹配）。
  GithubAsset? pickAsset(ReleaseResult release, String pattern) =>
      pickAssetForSubscription(release, pattern);
}

class GithubApiException implements Exception {
  final String message;
  const GithubApiException(this.message);
  @override
  String toString() => message;
}
