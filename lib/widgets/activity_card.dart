import 'package:material_ui/material_ui.dart';

import '../models/activity_rating.dart';

class ActivityCard extends StatelessWidget {
  const ActivityCard({super.key, required this.rating, this.compact = false});

  final ActivityRating rating;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activity = rating.activity;
    final isLight = theme.brightness == Brightness.light;
    final statusColor = rating.level.color;

    final accent = isLight
        ? Color.lerp(statusColor, Colors.black, 0.12)!
        : Color.lerp(statusColor, Colors.white, 0.10)!;

    final cardColor = isLight
        ? Color.alphaBlend(
            accent.withValues(alpha: 0.06),
            scheme.surfaceContainerLowest,
          )
        : scheme.surfaceContainerLow;

    final borderColor = isLight
        ? accent.withValues(alpha: 0.22)
        : scheme.outlineVariant.withValues(alpha: 0.45);

    final pillForeground =
        ThemeData.estimateBrightnessForColor(statusColor) == Brightness.dark
        ? Colors.white
        : const Color(0xFF1A1A1A);

    final visibleReasons = rating.reasons
        .where((reason) => reason.trim().isNotEmpty)
        .take(compact ? 1 : 3)
        .toList(growable: false);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      margin: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isLight ? 0.12 : 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(activity.icon, size: 20, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activity.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _StatusPill(
                          label: rating.level.label,
                          color: statusColor,
                          foreground: pillForeground,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (!compact && visibleReasons.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                height: 1,
                color: borderColor.withValues(alpha: isLight ? 0.7 : 0.5),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < visibleReasons.length; i++) ...[
                _ReasonLine(
                  text: visibleReasons[i],
                  accent: accent,
                  textStyle: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                    fontSize: 12,
                  ),
                ),
                if (i != visibleReasons.length - 1) const SizedBox(height: 8),
              ],
            ] else if (compact && visibleReasons.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                visibleReasons.first,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.3,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
    required this.foreground,
  });

  final String label;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Rating: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: foreground,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }
}

class _ReasonLine extends StatelessWidget {
  const _ReasonLine({
    required this.text,
    required this.accent,
    required this.textStyle,
  });

  final String text;
  final Color accent;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 5,
          height: 5,
          margin: const EdgeInsets.only(top: 5),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.9),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: textStyle),
        ),
      ],
    );
  }
}
