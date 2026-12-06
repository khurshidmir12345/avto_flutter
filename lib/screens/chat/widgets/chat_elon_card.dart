import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../models/chat_elon_model.dart';
import '../../../utils/constants.dart';

/// Xabar qaysi e'lon haqida ekanini ko'rsatuvchi kichik karta.
class ChatElonCard extends StatelessWidget {
  const ChatElonCard({
    super.key,
    required this.elon,
    this.onTap,
    this.onDark = false,
    this.compact = false,
    this.label,
  });

  final ChatElonModel elon;
  final VoidCallback? onTap;

  /// Yashil (o'zimning) pufakcha ichida — oq matn.
  final bool onDark;
  final bool compact;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = onDark ? Colors.white : theme.colorScheme.onSurface;
    final fgSec = onDark ? Colors.white70 : theme.colorScheme.onSurfaceVariant;
    final bg = onDark ? Colors.white.withValues(alpha: 0.14) : theme.colorScheme.surface.withValues(alpha: compact ? 0 : 0.7);
    final imgSize = compact ? 40.0 : 48.0;
    final status = elon.statusLabel;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(compact ? 0 : 6),
          child: Row(
            mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: imgSize,
                  height: imgSize,
                  child: elon.thumb == null
                      ? ColoredBox(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          child: PhosphorIcon(PhosphorIconsDuotone.car, color: onDark ? Colors.white : AppColors.primary),
                        )
                      : CachedNetworkImage(
                          imageUrl: elon.thumb!,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => PhosphorIcon(PhosphorIconsDuotone.car, color: AppColors.primary),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (label != null)
                      Text(
                        label!,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: onDark ? Colors.white : AppColors.primary),
                      ),
                    Text(
                      elon.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            elon.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: fgSec),
                          ),
                        ),
                        if (status != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: onDark ? 0.35 : 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              status,
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: onDark ? Colors.white : AppColors.error),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
