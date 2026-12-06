import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../config/env.dart';
import '../../screens/map/location_picker_screen.dart';
import '../../utils/constants.dart';

/// E'lon formasidagi "Mashinani ko'rish joyi" maydoni.
class LocationField extends StatelessWidget {
  const LocationField({super.key, required this.value, required this.onChanged});

  final PickedLocation? value;
  final ValueChanged<PickedLocation?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final picked = await LocationPickerScreen.open(context, initial: value);
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    if (!AppEnv.hasMapKey) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final v = value;
    final selected = v != null;

    return Material(
      color: selected ? AppColors.primary.withValues(alpha: 0.06) : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _pick(context),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primary.withValues(alpha: 0.5) : theme.colorScheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: selected ? 1 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: PhosphorIcon(
                    selected ? PhosphorIconsFill.mapPin : PhosphorIconsRegular.mapPinLine,
                    color: selected ? Colors.white : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected ? 'Joy belgilandi' : 'Mashinani ko\'rish joyi',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      selected
                          ? (v.address ?? 'Xaritada belgilangan joy')
                          : 'Xaritada belgilang — e\'loningiz xaritada ko\'rinadi',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (selected)
                IconButton(
                  tooltip: 'Olib tashlash',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => onChanged(null),
                )
              else
                PhosphorIcon(PhosphorIconsRegular.caretRight, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
