abstract final class Routes {
  static const contacts = '/';
  static const newContact = '/contacts/new';
  static String contact(String id) => '/contacts/${Uri.encodeComponent(id)}';
  static String editContact(String id) => '${contact(id)}/edit';
}
