/// 订阅的 GitHub 仓库附件条目。
class GithubAsset {
  final String id;
  final String name;
  final String? downloadUrl;
  final int size;
  final String? updatedAt;
  final String? label;

  const GithubAsset({
    required this.id,
    required this.name,
    this.downloadUrl,
    this.size = 0,
    this.updatedAt,
    this.label,
  });

  factory GithubAsset.fromJson(Map<String, dynamic> json) => GithubAsset(
        id: json['id']?.toString() ?? '',
        name: json['name'] ?? '',
        downloadUrl: json['browser_download_url'] ?? json['download_url'],
        size: (json['size'] as num?)?.toInt() ?? 0,
        updatedAt: json['updated_at'],
        label: json['label'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'browser_download_url': downloadUrl,
        'size': size,
        'updated_at': updatedAt,
        'label': label,
      };

  /// 人类可读的大小。
  String get sizeText {
    if (size <= 0) return '未知大小';
    final mb = size / 1024 / 1024;
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(2)} GB';
    return '${mb.toStringAsFixed(2)} MB';
  }
}
