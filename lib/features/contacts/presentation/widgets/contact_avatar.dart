import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

class ContactAvatar extends StatelessWidget {
  const ContactAvatar({required this.contact, this.radius = 22, super.key});

  final Contact contact;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = contact.imageUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      foregroundImage: url == null ? null : NetworkImage(url),
      // Broken/missing image: fall back to initials silently.
      onForegroundImageError: url == null ? null : (_, _) {},
      child: Text(
        contact.initials,
        style: TextStyle(fontSize: radius * 0.7, fontWeight: FontWeight.w600),
        maxLines: 1,
        overflow: TextOverflow.clip,
      ),
    );
  }
}
