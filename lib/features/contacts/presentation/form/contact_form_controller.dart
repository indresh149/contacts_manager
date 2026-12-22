import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failures.dart';
import '../../contacts_providers.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_draft.dart';
import '../../domain/usecases/contact_usecases.dart';
import '../widgets/failure_text.dart';

class ContactFormState extends Equatable {
  const ContactFormState({this.isSubmitting = false, this.error});

  final bool isSubmitting;
  final String? error;

  @override
  List<Object?> get props => [isSubmitting, error];
}

/// Keyed by the contact id being edited, or `null` for a new contact.
final contactFormControllerProvider =
    NotifierProvider.autoDispose.family<ContactFormController, ContactFormState, String?>(
  ContactFormController.new,
);

class ContactFormController extends Notifier<ContactFormState> {
  ContactFormController(this.editingId);

  final String? editingId;

  /// Generated once per form: re-submitting reuses it, so a double tap can
  /// never create two contacts.
  late final String _id = editingId ?? const Uuid().v4();

  @override
  ContactFormState build() => const ContactFormState();

  /// Returns the saved contact, or null if a save is already running or failed.
  Future<Contact?> submit(ContactDraft draft) async {
    if (state.isSubmitting) return null;
    state = const ContactFormState(isSubmitting: true);
    try {
      // Stays "submitting" on success: the form is done and about to close.
      return await ref.read(saveContactProvider)(id: _id, draft: draft, isNew: editingId == null);
    } on InvalidContactException {
      if (ref.mounted) state = const ContactFormState(error: 'Please fix the highlighted fields');
    } on AppFailure catch (f) {
      if (ref.mounted) state = ContactFormState(error: describeFailure(f));
    }
    return null;
  }
}
