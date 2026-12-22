import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

/// Small per-row indicator; nothing for synced rows.
class SyncBadge extends StatelessWidget {
  const SyncBadge({required this.status, super.key});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      SyncStatus.synced => const SizedBox.shrink(),
      SyncStatus.pending => Tooltip(
          message: 'Waiting to sync',
          child: Icon(Icons.cloud_upload_outlined, size: 20, color: scheme.tertiary, semanticLabel: 'Pending sync'),
        ),
      SyncStatus.failed => Tooltip(
          message: 'Sync failed',
          child: Icon(Icons.error_outline, size: 20, color: scheme.error, semanticLabel: 'Sync failed'),
        ),
    };
  }
}
