import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/contacts/presentation/detail/contact_detail_screen.dart';
import '../../features/contacts/presentation/form/contact_form_screen.dart';
import '../../features/contacts/presentation/list/contacts_list_screen.dart';

/// Created once per app (not inside `build`).
final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const ContactsListScreen(),
        routes: [
          // Declared before `:id` so "new" is never parsed as an id.
          GoRoute(path: 'contacts/new', builder: (_, _) => const ContactFormScreen()),
          GoRoute(
            path: 'contacts/:id',
            builder: (_, state) => ContactDetailScreen(contactId: state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, state) => ContactFormScreen(contactId: state.pathParameters['id']),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
