import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/contact_validator.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_draft.dart';
import '../detail/contact_providers.dart';
import '../widgets/state_view.dart';
import 'contact_form_controller.dart';

/// Create (when [contactId] is null) or edit a contact.
class ContactFormScreen extends ConsumerWidget {
  const ContactFormScreen({this.contactId, super.key});

  final String? contactId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = contactId;
    final title = Text(id == null ? 'New contact' : 'Edit contact');
    if (id == null) {
      return Scaffold(
        appBar: AppBar(title: title),
        body: const _ContactForm(initial: null, contactId: null),
      );
    }
    // Read once: later sync-status updates must not reset what the user typed.
    final async = ref.watch(contactByIdProvider(id).select((v) => v.whenData((c) => c != null)));
    return Scaffold(
      appBar: AppBar(title: title),
      body: switch (async) {
        AsyncValue(hasValue: false) => const Center(child: CircularProgressIndicator()),
        AsyncValue(value: false) => const StateView(
          icon: Icons.person_off_outlined,
          title: 'Contact not found',
          message: 'It may have been deleted.',
        ),
        _ => _ContactForm(initial: ref.read(contactByIdProvider(id)).value, contactId: id),
      },
    );
  }
}

class _ContactForm extends ConsumerStatefulWidget {
  const _ContactForm({required this.initial, required this.contactId});

  final Contact? initial;
  final String? contactId;

  @override
  ConsumerState<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<_ContactForm> {
  final _formKey = GlobalKey<FormState>();
  late final _firstName = TextEditingController(text: widget.initial?.firstName);
  late final _lastName = TextEditingController(text: widget.initial?.lastName);
  late final _email = TextEditingController(text: widget.initial?.email);
  late final _phone = TextEditingController(text: widget.initial?.phone);
  late final _company = TextEditingController(text: widget.initial?.company);
  late final _jobTitle = TextEditingController(text: widget.initial?.jobTitle);
  late final _city = TextEditingController(text: widget.initial?.city);

  @override
  void dispose() {
    for (final c in [_firstName, _lastName, _email, _phone, _company, _jobTitle, _city]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final saved = await ref
        .read(contactFormControllerProvider(widget.contactId).notifier)
        .submit(
          ContactDraft(
            firstName: _firstName.text,
            lastName: _lastName.text,
            email: _email.text,
            phone: _phone.text,
            company: _company.text,
            jobTitle: _jobTitle.text,
            city: _city.text,
          ),
        );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(widget.contactId == null ? 'Contact created' : 'Changes saved')));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(contactFormControllerProvider(widget.contactId));
    return SafeArea(
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        // A handful of fields: build them all so nothing is lazily dropped.
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            vertical: 16,
            horizontal: MediaQuery.sizeOf(context).width > 640 ? (MediaQuery.sizeOf(context).width - 608) / 2 : 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                _firstName,
                'First name *',
                ContactValidator.firstName,
                icon: Icons.person_outline,
                capitalization: TextCapitalization.words,
              ),
              _field(_lastName, 'Last name', ContactValidator.lastName, capitalization: TextCapitalization.words),
              _field(
                _email,
                'Email *',
                ContactValidator.email,
                icon: Icons.email_outlined,
                keyboard: TextInputType.emailAddress,
              ),
              _field(
                _phone,
                'Phone *',
                ContactValidator.phone,
                icon: Icons.phone_outlined,
                keyboard: TextInputType.phone,
              ),
              _field(_company, 'Company', null, icon: Icons.business_outlined),
              _field(_jobTitle, 'Job title', null),
              _field(_city, 'City', null, icon: Icons.place_outlined, last: true),
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(state.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton.icon(
                key: const Key('save-contact'),
                onPressed: state.isSubmitting ? null : _save,
                icon: state.isSubmitting
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String? Function(String)? validator, {
    IconData? icon,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    bool last = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon == null ? null : Icon(icon),
          border: const OutlineInputBorder(),
          errorMaxLines: 2,
        ),
        keyboardType: keyboard,
        textCapitalization: capitalization,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onFieldSubmitted: last ? (_) => _save() : null,
        validator: validator == null ? null : (v) => validator(v ?? ''),
      ),
    );
  }
}
