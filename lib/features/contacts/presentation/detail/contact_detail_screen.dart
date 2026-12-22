import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/routes.dart';
import '../../contacts_providers.dart';
import '../../domain/entities/contact.dart';
import '../widgets/confirm_delete_dialog.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/state_view.dart';
import 'contact_providers.dart';

class ContactDetailScreen extends ConsumerStatefulWidget {
  const ContactDetailScreen({required this.contactId, super.key});

  final String contactId;

  @override
  ConsumerState<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends ConsumerState<ContactDetailScreen> {
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    // Best-effort refresh; the screen renders from the cache regardless.
    unawaited(ref.read(refreshContactProvider)(widget.contactId));
  }

  Future<void> _delete(Contact contact) async {
    if (_deleting || !await confirmDelete(context, contact)) return;
    setState(() => _deleting = true);
    await ref.read(deleteContactProvider)(contact.id);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(contactByIdProvider(widget.contactId));
    final contact = async.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contact'),
        actions: [
          if (contact != null) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push(Routes.editContact(contact.id)),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleting ? null : () => _delete(contact),
            ),
          ],
        ],
      ),
      body: switch (async) {
        AsyncValue(isLoading: true, hasValue: false) => const Center(child: CircularProgressIndicator()),
        _ when contact == null => const StateView(
          icon: Icons.person_off_outlined,
          title: 'Contact not found',
          message: 'It may have been deleted.',
        ),
        _ => _DetailBody(contact: contact),
      },
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final location = [contact.address, contact.city, contact.country].where((s) => s.isNotEmpty).join(', ');
    final work = [contact.jobTitle, contact.company].where((s) => s.isNotEmpty).join(' · ');
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.symmetric(
          vertical: 24,
          horizontal: MediaQuery.sizeOf(context).width > 760 ? (MediaQuery.sizeOf(context).width - 712) / 2 : 24,
        ),
        children: [
          Center(
            child: Hero(
              tag: 'avatar-${contact.id}',
              child: ContactAvatar(contact: contact, radius: 48),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            contact.fullName.isEmpty ? 'Unnamed contact' : contact.fullName,
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          if (work.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(work, style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 16),
          _SyncCard(contact: contact),
          const SizedBox(height: 8),
          _InfoRow(icon: Icons.email_outlined, label: 'Email', value: contact.email),
          _InfoRow(icon: Icons.phone_outlined, label: 'Phone', value: contact.phone),
          _InfoRow(icon: Icons.place_outlined, label: 'Address', value: location),
          _InfoRow(icon: Icons.cake_outlined, label: 'Birthday', value: contact.birthDate),
        ],
      ),
    );
  }
}

class _SyncCard extends ConsumerWidget {
  const _SyncCard({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color, title) = switch (contact.syncStatus) {
      SyncStatus.synced => (Icons.cloud_done_outlined, scheme.primary, 'Synced'),
      SyncStatus.pending => (
        Icons.cloud_upload_outlined,
        scheme.tertiary,
        contact.syncError == null ? 'Waiting to sync' : 'Retrying sync',
      ),
      SyncStatus.failed => (Icons.error_outline, scheme.error, 'Sync failed'),
    };
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title),
        subtitle: contact.syncError == null ? null : Text(contact.syncError!),
        trailing: contact.syncStatus == SyncStatus.failed
            ? TextButton(onPressed: () => ref.read(retryFailedSyncProvider)(), child: const Text('Retry'))
            : null,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      subtitle: SelectableText(value.isEmpty ? '—' : value),
    );
  }
}
