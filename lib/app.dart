import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/theme/theme_controller.dart';
import 'features/contacts/contacts_providers.dart';

class ContactsApp extends ConsumerWidget {
  const ContactsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps the sync engine alive for the whole app session.
    ref.watch(syncEngineProvider);
    return MaterialApp.router(
      title: 'Contacts',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}
