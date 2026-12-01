import 'package:flutter/material.dart';

import '../../ui/theme/app_colors.dart';
import '../../ui/theme/app_spacing.dart';
import '../../ui/theme/app_typography.dart';

/// Issue #163: one row in the "which category / unit?" list.
class CompareOption {
  final String id;
  final String emoji;
  final String name;
  const CompareOption({
    required this.id,
    required this.emoji,
    required this.name,
  });
}

/// Opens a list to pick one category or unit for a side of Compare.
/// Resolves to the chosen id, or null if the sheet is dismissed.
Future<String?> showCompareEntitySheet(
  BuildContext context, {
  required String title,
  required List<CompareOption> options,
  String? selectedId,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CompareEntitySheet(
      title: title,
      options: options,
      selectedId: selectedId,
    ),
  );
}

class _CompareEntitySheet extends StatelessWidget {
  const _CompareEntitySheet({
    required this.title,
    required this.options,
    required this.selectedId,
  });

  final String title;
  final List<CompareOption> options;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final maxHeight = MediaQuery.of(context).size.height * 0.7;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.cardRadiusHero),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: c.outlineVariant,
                  borderRadius: BorderRadius.circular(AppSpacing.pill),
                ),
              ),
            ),
            Text(
              title,
              style: AppTypography.headlineSm.copyWith(color: c.onSurface),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: options.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                      child: Text(
                        'Nothing to pick yet.',
                        style: AppTypography.bodyMd.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final o in options)
                          ListTile(
                            minTileHeight: AppSpacing.minTouch,
                            contentPadding: EdgeInsets.zero,
                            leading: Text(
                              o.emoji,
                              style: const TextStyle(fontSize: 22),
                            ),
                            title: Text(
                              o.name,
                              style: AppTypography.bodyLg.copyWith(
                                color: c.onSurface,
                              ),
                            ),
                            trailing: o.id == selectedId
                                ? Icon(Icons.check_rounded, color: c.primary)
                                : null,
                            selected: o.id == selectedId,
                            onTap: () => Navigator.of(context).pop(o.id),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
