import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers.dart';

class ExportDataTile extends ConsumerStatefulWidget {
  const ExportDataTile({super.key});

  @override
  ConsumerState<ExportDataTile> createState() => _ExportDataTileState();
}

class _ExportDataTileState extends ConsumerState<ExportDataTile> {
  var _exporting = false;

  Future<void> _export() async {
    final asCsv = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder:
          (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Spreadsheets (CSV)'),
                  subtitle: const Text(
                    'Weight, meals, workouts, measurements and water',
                  ),
                  onTap: () => Navigator.pop(context, true),
                ),
                ListTile(
                  leading: const Icon(Icons.data_object),
                  title: const Text('Full backup (JSON)'),
                  subtitle: const Text('Everything you have logged, one file'),
                  onTap: () => Navigator.pop(context, false),
                ),
              ],
            ),
          ),
    );
    final uid = ref.read(authStateProvider).valueOrNull?.uid;
    if (asCsv == null || uid == null || !mounted) return;

    setState(() => _exporting = true);
    try {
      final service = ref.read(dataExportServiceProvider);
      final files =
          await (asCsv ? service.buildCsv(uid) : service.buildJson(uid));
      if (!mounted) return;
      // iOS needs an anchor for the share popover (see ShareCaptureMixin).
      final box = context.findRenderObject() as RenderBox?;
      await Share.shareXFiles(
        files,
        fileNameOverrides: [for (final file in files) file.name],
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Couldn't export: $e")));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.download_outlined),
    title: const Text('Export my data'),
    subtitle: const Text('Download a copy of everything you have logged'),
    trailing:
        _exporting
            ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
            : const Icon(Icons.chevron_right),
    onTap: _exporting ? null : _export,
  );
}
