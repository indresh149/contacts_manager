import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../contacts_providers.dart';
import '../../domain/entities/sync_summary.dart';

final syncSummaryProvider = StreamProvider.autoDispose<SyncSummary>(
  (ref) => ref.watch(watchSyncSummaryProvider)(),
);

/// App-bar indicator: pending count, or failed count with a retry action.
class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(syncSummaryProvider).value ?? const SyncSummary();
    final scheme = Theme.of(context).colorScheme;
    if (summary.failed > 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ActionChip(
          avatar: Icon(Icons.sync_problem, color: scheme.error, size: 18),
          label: Text('${summary.failed} failed'),
          tooltip: 'Retry failed changes',
          onPressed: () async {
            await ref.read(retryFailedSyncProvider)();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Retrying failed changes…')),
              );
            }
          },
        ),
      );
    }
    if (summary.pending > 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Tooltip(
          message: '${summary.pending} change(s) waiting to sync',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_upload_outlined, size: 18, color: scheme.tertiary),
              const SizedBox(width: 4),
              Text('${summary.pending}'),
            ],
          ),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 8),
      child: Tooltip(message: 'All changes synced', child: Icon(Icons.cloud_done_outlined, size: 18)),
    );
  }
}
