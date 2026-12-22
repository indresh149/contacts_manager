import 'package:contacts_manager/app.dart';
import 'package:contacts_manager/core/di/core_providers.dart';
import 'package:contacts_manager/core/theme/theme_controller.dart';
import 'package:contacts_manager/features/contacts/contacts_providers.dart';
import 'package:contacts_manager/features/contacts/data/sync/sync_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_contacts_repository.dart';

class _MockSyncEngine extends Mock implements SyncEngine {}

/// Pumps the full app (real router + screens) on top of [repo].
Future<void> pumpApp(WidgetTester tester, FakeContactsRepository repo, {bool online = true}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(repo),
        syncEngineProvider.overrideWithValue(_MockSyncEngine()),
        isOnlineProvider.overrideWith((ref) => Stream.value(online)),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const ContactsApp(),
    ),
  );
}
