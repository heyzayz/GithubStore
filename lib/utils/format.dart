import 'package:intl/intl.dart';

final _fmt = DateFormat('yyyy-MM-dd HH:mm:ss');

/// 把 UTC ISO 时间转为北京时间展示。
String formatBeijingTime(String? iso) {
  if (iso == null || iso.isEmpty) return '未知';
  DateTime? dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  dt = dt.toUtc().add(const Duration(hours: 8));
  return _fmt.format(dt);
}

/// 友好的相对时间（刚刚 / N 分钟前 / N 小时前 / N 天前）。
String friendlyTime(String? iso) {
  if (iso == null || iso.isEmpty) return '未知';
  final dt = DateTime.tryParse(iso)?.toUtc();
  if (dt == null) return iso;
  final diff = DateTime.now().toUtc().difference(dt);
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 30) return '${diff.inDays} 天前';
  return formatBeijingTime(iso);
}
