import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contacts_providers.dart';
import '../../domain/entities/contact.dart';

/// Live contact from the local store; `null` once deleted.
final contactByIdProvider = StreamProvider.autoDispose.family<Contact?, String>(
  (ref, id) => ref.watch(watchContactProvider)(id),
);
