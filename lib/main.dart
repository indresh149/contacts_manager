import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/di/core_providers.dart';
import 'core/theme/theme_controller.dart';
import 'features/contacts/data/datasources/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (db, prefs) = await (openAppDatabase(), SharedPreferences.getInstance()).wait;
  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const ContactsApp(),
    ),
  );
}
