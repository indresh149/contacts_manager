/// Pure validation rules shared by the form and the save use case.
abstract final class ContactValidator {
  static const maxNameLength = 80;

  static final _email = RegExp(
    r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*\.[A-Za-z]{2,}$",
  );
  static final _phoneChars = RegExp(r'^\+?[0-9 ()\-.]+$');

  static String? firstName(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'First name is required';
    if (v.length > maxNameLength) return 'Keep it under $maxNameLength characters';
    return null;
  }

  static String? lastName(String value) {
    if (value.trim().length > maxNameLength) {
      return 'Keep it under $maxNameLength characters';
    }
    return null;
  }

  static String? email(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Email is required';
    if (!_email.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  static String? phone(String value) {
    final v = value.trim();
    if (v.isEmpty) return 'Phone is required';
    if (!_phoneChars.hasMatch(v) || v.indexOf('+') > 0) {
      return 'Use digits, spaces, + ( ) - only';
    }
    final digits = v.replaceAll(RegExp(r'\D'), '').length;
    if (digits < 7 || digits > 15) return 'Phone must have 7–15 digits';
    return null;
  }

  static bool isValid(String firstName, String lastName, String email, String phone) =>
      ContactValidator.firstName(firstName) == null &&
      ContactValidator.lastName(lastName) == null &&
      ContactValidator.email(email) == null &&
      ContactValidator.phone(phone) == null;
}
