import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact_draft.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/contact_usecases.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockRepo extends Mock implements ContactsRepository {}

void main() {
  late MockRepo repo;
  late SaveContact save;

  const valid = ContactDraft(firstName: '  Ada ', email: ' ada@x.io ', phone: '+44 1234 5678');

  setUpAll(() => registerFallbackValue(const ContactDraft(firstName: '')));

  setUp(() {
    repo = MockRepo();
    save = SaveContact(repo);
    when(() => repo.createContact(any(), any())).thenAnswer((_) async => const Contact(id: 'n', firstName: 'Ada'));
    when(() => repo.updateContact(any(), any())).thenAnswer((_) async => const Contact(id: 'e', firstName: 'Ada'));
  });

  test('trims input and creates when new', () async {
    await save(id: 'n', draft: valid, isNew: true);
    final draft = verify(() => repo.createContact('n', captureAny())).captured.single as ContactDraft;
    expect(draft.firstName, 'Ada');
    expect(draft.email, 'ada@x.io');
    verifyNever(() => repo.updateContact(any(), any()));
  });

  test('updates when editing', () async {
    await save(id: 'e', draft: valid, isNew: false);
    verify(() => repo.updateContact('e', any())).called(1);
  });

  test('rejects invalid drafts before touching the repository', () {
    expect(
      () => save(
        id: 'n',
        draft: const ContactDraft(firstName: '', email: 'bad'),
        isNew: true,
      ),
      throwsA(isA<InvalidContactException>()),
    );
    verifyZeroInteractions(repo);
  });

  test('query use cases trim the query', () {
    when(() => repo.watchContacts(query: 'ada', limit: 20)).thenAnswer((_) => const Stream.empty());
    WatchContacts(repo)(query: '  ada ', limit: 20);
    verify(() => repo.watchContacts(query: 'ada', limit: 20)).called(1);
  });
}
