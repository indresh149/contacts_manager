import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';
import 'contact_avatar.dart';
import 'sync_badge.dart';

class ContactTile extends StatelessWidget {
  const ContactTile({required this.contact, required this.onTap, super.key});

  final Contact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final name = contact.fullName.isEmpty ? 'Unnamed contact' : contact.fullName;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Hero(
              tag: 'avatar-${contact.id}',
              child: ContactAvatar(contact: contact),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    contact.email.isEmpty ? 'No email' : contact.email,
                    style: muted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    contact.phone.isEmpty ? 'No phone' : contact.phone,
                    style: muted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SyncBadge(status: contact.syncStatus),
          ],
        ),
      ),
    );
  }
}
