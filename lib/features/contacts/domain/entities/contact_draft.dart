import 'package:equatable/equatable.dart';

/// User-editable fields from the create/edit form.
class ContactDraft extends Equatable {
  const ContactDraft({
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.company = '',
    this.jobTitle = '',
    this.city = '',
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String company;
  final String jobTitle;
  final String city;

  ContactDraft trimmed() => ContactDraft(
        firstName: firstName.trim(),
        lastName: lastName.trim(),
        email: email.trim(),
        phone: phone.trim(),
        company: company.trim(),
        jobTitle: jobTitle.trim(),
        city: city.trim(),
      );

  @override
  List<Object?> get props =>
      [firstName, lastName, email, phone, company, jobTitle, city];
}
