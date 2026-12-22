import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_contacts_repository.dart';
import '../../../helpers/pump_app.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  Future<void> openForm(WidgetTester tester, FakeContactsRepository repo) async {
    await pumpApp(tester, repo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows inline validation errors and does not save invalid input', (tester) async {
    final repo = FakeContactsRepository();
    await openForm(tester, repo);

    await tester.enterText(field('Email *'), 'not-an-email');
    await tester.enterText(field('Phone *'), '12');
    await tester.ensureVisible(find.byKey(const Key('save-contact')));
    await tester.tap(find.byKey(const Key('save-contact')));
    await tester.pumpAndSettle();

    expect(find.text('First name is required'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Phone must have 7–15 digits'), findsOneWidget);
    expect(repo.createCalls, 0);
  });

  testWidgets('double-tapping Save creates exactly one contact', (tester) async {
    final repo = FakeContactsRepository();
    await openForm(tester, repo);

    await tester.enterText(field('First name *'), 'Ada');
    await tester.enterText(field('Email *'), 'ada@example.com');
    await tester.enterText(field('Phone *'), '+44 20 7946 0958');
    final save = find.byKey(const Key('save-contact'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    await tester.tap(save, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(repo.createCalls, 1);
    expect(repo.contacts, hasLength(1));
    // Back on the list, the new contact is visible straight from the store.
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Contact created'), findsOneWidget);
  });

  testWidgets('form does not overflow with large text on a small screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openForm(tester, FakeContactsRepository());
    final save = find.byKey(const Key('save-contact'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
