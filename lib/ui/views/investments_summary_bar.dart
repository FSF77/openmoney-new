part of 'investments_view.dart';

class _CompactActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? tooltip;
  final bool filled;
  final bool loading;
  final bool iconOnly;
  final OpenMoneyColors colors;
  final VoidCallback? onPressed;

  const _CompactActionBtn({
    required this.icon,
    required this.label,
    this.tooltip,
    this.filled = false,
    this.loading = false,
    this.iconOnly = false,
    required this.colors,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tip = tooltip ?? label;
    final iconWidget = loading
        ? SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: filled ? Colors.white : colors.accent,
            ),
          )
        : Icon(
            icon,
            size: 15,
            color: filled ? Colors.white : colors.textPrimary,
          );

    if (iconOnly) {
      return Tooltip(
        message: tip,
        child: Material(
          color: filled ? colors.accent : colors.surfaceCard,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: filled ? null : Border.all(color: colors.borderGlass),
              ),
              alignment: Alignment.center,
              child: iconWidget,
            ),
          ),
        ),
      );
    }

    final style = filled
        ? ElevatedButton.styleFrom(
            backgroundColor: colors.accent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 32),
            textStyle:
                const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          )
        : OutlinedButton.styleFrom(
            foregroundColor: colors.textPrimary,
            side: BorderSide(color: colors.borderGlass),
            backgroundColor: colors.surfaceCard,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 32),
            textStyle:
                const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          );

    final btn = filled
        ? ElevatedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: iconWidget,
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: iconWidget,
            label: Text(label),
          );

    return Tooltip(message: tip, child: btn);
  }
}

class _CompactFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final OpenMoneyColors colors;
  final ValueChanged<bool> onSelected;

  const _CompactFilterChip({
    required this.label,
    required this.selected,
    required this.colors,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? colors.accent : colors.textPrimary,
        ),
      ),
      selected: selected,
      onSelected: onSelected,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
      backgroundColor: colors.surfaceCard,
      selectedColor: colors.accent.withValues(alpha: 0.14),
      checkmarkColor: colors.accent,
      side: BorderSide(
        color: selected ? colors.accent : colors.borderGlass,
      ),
    );
  }
}

class _KpiChip extends StatelessWidget {
  final OpenMoneyColors colors;
  final bool compact;
  final String label;
  final String value;
  final String sub;
  final Color accent;

  const _KpiChip({
    required this.colors,
    this.compact = false,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.borderGlass),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 9.5 : 10.5,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 12.5 : 14,
              fontWeight: FontWeight.w800,
              color: accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 1),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 9 : 10,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
