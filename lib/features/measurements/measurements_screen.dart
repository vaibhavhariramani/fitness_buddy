import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design_system/app_spacing.dart';
import '../../core/design_system/app_text_styles.dart';
import '../../core/providers.dart';
import '../../models/body_measurement.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/section_header.dart';

final measurementsProvider = StreamProvider.autoDispose<List<BodyMeasurement>>((
  ref,
) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value(const []);
  return ref.watch(measurementRepoProvider).watchAll(uid);
});

class MeasurementsScreen extends ConsumerWidget {
  const MeasurementsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final entry = await showDialog<BodyMeasurement>(
      context: context,
      builder: (_) => const _AddMeasurementDialog(),
    );
    final uid = ref.read(authStateProvider).valueOrNull?.uid;
    if (entry == null || uid == null) return;
    await ref.read(measurementRepoProvider).add(uid, entry);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    BodyMeasurement entry,
  ) async {
    final uid = ref.read(authStateProvider).valueOrNull?.uid;
    if (uid == null) return;
    final repo = ref.read(measurementRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.delete(uid, entry.id);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Measurement deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.add(uid, entry),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final measurements = ref.watch(measurementsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Body measurements')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: measurements.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Failed to load: $e')),
        data: (entries) {
          if (entries.isEmpty) {
            return const EmptyState(
              icon: Icons.straighten,
              title: 'No measurements yet',
              message:
                  'The scale can stall while your body still changes. Add '
                  'your waist, chest or arms to see it. Only you can see '
                  'these.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              // Keeps the last row clear of the floating button.
              96,
            ),
            children: [
              const SectionHeader(title: 'Latest, and change since first'),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final site in MeasurementSite.values)
                    if (measurementTrend(entries, site) case final trend?)
                      _SiteCard(site: site, trend: trend),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'History'),
              for (final entry in entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(DateFormat.yMMMd().format(entry.date)),
                  subtitle: Text(
                    [
                      for (final value in entry.valuesCm.entries)
                        '${value.key.label} ${value.value.toStringAsFixed(1)}',
                    ].join(' · '),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete',
                    onPressed: () => _delete(context, ref, entry),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SiteCard extends StatelessWidget {
  final MeasurementSite site;
  final ({double latest, double? change}) trend;

  const _SiteCard({required this.site, required this.trend});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final small = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final change = trend.change;
    return SizedBox(
      width: 156,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(site.label, style: small),
            Text(
              '${trend.latest.toStringAsFixed(1)} cm',
              style: AppTextStyles.statSmall(scheme.onSurface),
            ),
            Text(
              change == null
                  ? 'First reading'
                  : '${change > 0 ? '+' : ''}${change.toStringAsFixed(1)} cm',
              style: small,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddMeasurementDialog extends StatefulWidget {
  const _AddMeasurementDialog();

  @override
  State<_AddMeasurementDialog> createState() => _AddMeasurementDialogState();
}

class _AddMeasurementDialogState extends State<_AddMeasurementDialog> {
  final _controllers = {
    for (final site in MeasurementSite.values) site: TextEditingController(),
  };
  var _date = DateTime.now();
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final values = <MeasurementSite, double>{};
    for (final MapEntry(key: site, value: controller) in _controllers.entries) {
      // Many locales' number pads type a comma as the decimal separator.
      final text = controller.text.trim().replaceAll(',', '.');
      if (text.isEmpty) continue;
      final value = double.tryParse(text);
      if (value == null || value <= 0 || value > 300) {
        setState(() => _error = 'Check the ${site.label.toLowerCase()} value.');
        return;
      }
      values[site] = value;
    }
    if (values.isEmpty) {
      setState(() => _error = 'Enter at least one measurement.');
      return;
    }
    Navigator.pop(
      context,
      BodyMeasurement(id: '', date: _date, valuesCm: values),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add measurements'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Fill in any you track, in centimetres.'),
            for (final MapEntry(key: site, value: controller)
                in _controllers.entries)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: TextField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: site.label,
                    suffixText: 'cm',
                  ),
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date'),
              subtitle: Text(DateFormat.yMMMd().format(_date)),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (picked != null) setState(() => _date = picked);
              },
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
