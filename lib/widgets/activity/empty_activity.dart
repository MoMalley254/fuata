import 'package:flutter/material.dart';
import 'package:fuata/ui/theme/app_colors.dart';

import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';

class EmptyActivity extends StatelessWidget {
  const EmptyActivity({
    super.key,
    this.emoji = '🗂️',
    this.message = 'Nothing here yet.',
    this.actionLabel,
    this.onAction,
  });

  final String emoji;
  final String message;

  /// Optional button under the message, e.g. "Clear search and filters".
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 36)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              style: AppTypography.bodyMd.copyWith(color: c.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.md),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}