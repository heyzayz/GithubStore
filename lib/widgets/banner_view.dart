import 'package:flutter/material.dart';

import '../services/banner_service.dart';
import '../theme.dart';

/// 右上角悬浮横幅：信息用主题色，错误用红色；自动关闭、可手动关闭。
class BannerView extends StatelessWidget {
  const BannerView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BannerService.instance,
      builder: (context, _) {
        final msg = BannerService.instance.current;
        if (msg == null) return const SizedBox.shrink();
        final isError = msg.type == BannerType.error;
        final bg = isError ? Colors.redAccent : AppTheme.primary;
        return Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          color: bg,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isError ? Icons.error_outline : Icons.info_outline,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Text(
                    msg.text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: () => BannerService.instance.hide(),
                  child: const Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
