import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_contacts_repository.dart';
import '../../../helpers/pump_app.dart';

List<Contact> people(int n) => [
  for (var i = 1; i <= n; i++)
    Contact(
      id: 'r_$i',
      remoteId: i,
      firstName: 'Person$i',
      lastName: 'Test',
      email: 'p$i@x.io',
      phone: '+1 555 000 $i',
    ),
];

void main() {
  testWidgets('first launch offline with an empty cache shows an offline state with retry', (tester) async {
    final repo = FakeContactsRepository(fetchFailure: const NetworkFailure());
    await pumpApp(tester, repo, online: false);
    await tester.pumpAndSettle();

    expect(find.text('No saved contacts yet'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    repo
      ..fetchFailure = null
      ..remote.isEmpty; // remote is empty: retry resolves to the empty state
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No contacts yet'), findsOneWidget);
  });

  testWidgets('loads the first page and debounced search filters locally', (tester) async {
    final repo = FakeContactsRepository(remote: people(5));
    await pumpApp(tester, repo);
    await tester.pumpAndSettle();

    expect(find.text('Person1 Test'), findsOneWidget);
    expect(find.text('Person5 Test'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'person3');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Person1 Test'), findsOneWidget, reason: 'debounced: not filtered yet');

    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Person1 Test'), findsNothing);
    expect(find.text('Person3 Test'), findsOneWidget);
  });

  testWidgets('a network error with cached rows keeps the rows and offers retry', (tester) async {
    final repo = FakeContactsRepository(seed: people(2), fetchFailure: const TimeoutFailure());
    await pumpApp(tester, repo);
    await tester.pumpAndSettle();

    expect(find.text('Person1 Test'), findsOneWidget);
    expect(find.textContaining('Showing saved contacts'), findsOneWidget);
  });

  testWidgets('swipe to delete asks for confirmation, then removes the row', (tester) async {
    final repo = FakeContactsRepository(remote: people(2));
    await pumpApp(tester, repo);
    await tester.pumpAndSettle();

    await tester.drag(find.text('Person1 Test'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delete contact?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Person1 Test'), findsNothing);
    expect(repo.contacts.map((c) => c.id), ['r_2']);
  });

  testWidgets('very long names do not overflow the row', (tester) async {
    final repo = FakeContactsRepository(
      seed: [
        Contact(
          id: 'x',
          firstName: 'Ŵïłłïåm-Ålèxåndér ${'Long' * 30}',
          lastName: '🙂 ${'Name' * 20}',
          email: '${'a' * 80}@x.io',
        ),
      ],
    );
    await pumpApp(tester, repo);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
