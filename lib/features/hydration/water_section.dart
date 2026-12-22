import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_spacing.dart';
import '../../core/design_system/app_text_styles.dart';
import '../../core/providers.dart';
import '../../core/utils/hydration.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/progress_ring.dart';
import '../../shared/widgets/section_header.dart';

final todaysWaterProvider = StreamProvider.autoDispose<int>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value(0);
  return ref.watch(waterRepoProvider).watchDay(uid, DateTime.now());
});

class WaterSection extends ConsumerWidget {
  final double weightKg;

  const WaterSection({required this.weightKg, super.key});

  static const _glassMl = 250;
  static const _bottleMl = 500;

  Future<void> _add(BuildContext context, WidgetRef ref, int ml) async {
    final uid = ref.read(authStateProvider).valueOrNull?.uid;
    if (uid == null) return;
    // The provider's day is fixed when it is first watched, so an app left
    // open past midnight would otherwise keep showing yesterday's total.
    ref.invalidate(todaysWaterProvider);
    try {
      await ref.read(waterRepoProvider).add(uid, DateTime.now(), ml);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Couldn't save water")));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final water = ref.watch(todaysWaterProvider);
    final ml = water.valueOrNull ?? 0;
    final goal = dailyWaterGoalMl(weightKg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Water'),
        AppCard(
          accentColor: AppColors.recovery,
          child: Row(
            children: [
              ProgressRing(
                progress: (ml / goal).clamp(0.0, 1.0),
                size: 72,
                strokeWidth: 7,
                color: AppColors.recovery,
                trackColor: scheme.surfaceContainerHighest,
                child: const Icon(
                  Icons.water_drop_outlined,
                  color: AppColors.recovery,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${(ml / 1000).toStringAsFixed(2)} L',
                          style: AppTextStyles.statMedium(scheme.onSurface),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          tooltip: 'Remove a glass',
                          onPressed:
                              ml <= 0
                                  ? null
                                  : () => _add(
                                    context,
                                    ref,
                                    ml < _glassMl ? -ml : -_glassMl,
                                  ),
                        ),
                      ],
                    ),
                    Text(
                      ml >= goal
                          ? 'Daily goal reached'
                          : 'of ${(goal / 1000).toStringAsFixed(2)} L, based on your weight',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final amount in const [_glassMl, _bottleMl])
                          ActionChip(
                            avatar: const Icon(Icons.add, size: 16),
                            label: Text('$amount ml'),
                            onPressed: () => _add(context, ref, amount),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
