import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

/// Network avatar with an initials fallback for missing or broken images.
class ContactAvatar extends StatefulWidget {
  const ContactAvatar({required this.contact, this.radius = 22, super.key});

  final Contact contact;
  final double radius;

  @override
  State<ContactAvatar> createState() => _ContactAvatarState();
}

class _ContactAvatarState extends State<ContactAvatar> {
  bool _imageFailed = false;

  @override
  void didUpdateWidget(ContactAvatar old) {
    super.didUpdateWidget(old);
    if (old.contact.imageUrl != widget.contact.imageUrl) _imageFailed = false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = widget.contact.imageUrl;
    final showImage = url != null && !_imageFailed;
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: showImage ? scheme.surfaceContainerHigh : scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      foregroundImage: showImage ? NetworkImage(url) : null,
      onForegroundImageError: showImage
          ? (_, _) {
              if (mounted) setState(() => _imageFailed = true);
            }
          : null,
      // Images may be transparent, so only paint initials when there is none.
      child: showImage
          ? null
          : Text(
              widget.contact.initials,
              style: TextStyle(fontSize: widget.radius * 0.7, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.clip,
            ),
    );
  }
}
