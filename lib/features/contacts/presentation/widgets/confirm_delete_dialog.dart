import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

Future<bool> confirmDelete(BuildContext context, Contact contact) async {
  final name = contact.fullName.isEmpty ? 'this contact' : contact.fullName;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete contact?'),
      content: Text('$name will be removed from this device and the server.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete')),
      ],
    ),
  );
  return result ?? false;
}
