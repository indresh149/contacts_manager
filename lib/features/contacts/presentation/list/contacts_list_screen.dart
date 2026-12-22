import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/theme_controller.dart';
import '../../contacts_providers.dart';
import '../../domain/entities/contact.dart';
import '../widgets/confirm_delete_dialog.dart';
import '../widgets/contact_tile.dart';
import '../widgets/failure_text.dart';
import '../widgets/offline_banner.dart';
import '../widgets/state_view.dart';
import '../widgets/sync_status_chip.dart';
import 'contacts_list_controller.dart';

class ContactsListScreen extends ConsumerStatefulWidget {
  const ContactsListScreen({super.key});

  @override
  ConsumerState<ContactsListScreen> createState() => _ContactsListScreenState();
}

class _ContactsListScreenState extends ConsumerState<ContactsListScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ContactsListController get _controller => ref.read(contactsListControllerProvider.notifier);

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400) {
      _controller.loadMore();
    }
    return false;
  }

  Future<void> _delete(Contact contact) async {
    if (!await confirmDelete(context, contact)) return;
    await ref.read(deleteContactProvider)(contact.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Deleted ${contact.fullName}')));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(contactsListControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          const SyncStatusChip(),
          IconButton(
            tooltip: 'Toggle theme',
            icon: const Icon(Icons.brightness_6_outlined),
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(Theme.of(context).brightness),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: ValueListenableBuilder(
              valueListenable: _search,
              builder: (context, value, _) => SearchBar(
                controller: _search,
                hintText: 'Search by name or email',
                leading: const Icon(Icons.search),
                elevation: const WidgetStatePropertyAll(0),
                onChanged: _controller.onQueryChanged,
                trailing: [
                  if (value.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        _controller.onQueryChanged('');
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.newContact),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('New'),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          if (state.phase == ListPhase.loading && state.items.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _controller.refresh,
              // Comfortable reading width on tablets / landscape.
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: _body(state)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(ContactsListState state) {
    if (state.items.isEmpty) {
      if (!state.hasLocalData || state.phase == ListPhase.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      final failure = state.failure;
      if (state.phase == ListPhase.error && failure != null) {
        final offline = failure is NetworkFailure;
        return StateView(
          icon: offline ? Icons.cloud_off : Icons.error_outline,
          title: offline ? 'No saved contacts yet' : "Couldn't load contacts",
          message: offline
              ? 'Connect to the internet to load your contacts. They will be available offline afterwards.'
              : describeFailure(failure),
          onAction: _controller.retry,
        );
      }
      return state.query.isEmpty
          ? const StateView(
              icon: Icons.people_outline,
              title: 'No contacts yet',
              message: 'Tap “New” to add your first contact.',
            )
          : StateView(icon: Icons.search_off, title: 'No matches', message: 'Nothing matches “${state.query}”.');
    }

    // Offline is already explained by the OfflineBanner above the list.
    final showStaleNotice = state.phase == ListPhase.error && state.failure != null && state.failure is! NetworkFailure;
    final extra = (showStaleNotice ? 1 : 0) + 1; // optional notice + footer
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: state.items.length + extra,
        itemBuilder: (context, index) {
          if (showStaleNotice && index == 0) return _StaleNotice(failure: state.failure!, onRetry: _controller.retry);
          final i = index - (showStaleNotice ? 1 : 0);
          if (i == state.items.length) return _Footer(state: state, onRetry: _controller.loadMore);
          final contact = state.items[i];
          return Dismissible(
            key: ValueKey(contact.id),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Theme.of(context).colorScheme.errorContainer,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.onErrorContainer),
            ),
            // The row disappears via the local stream; never let Dismissible
            // remove it on its own.
            confirmDismiss: (_) async {
              await _delete(contact);
              return false;
            },
            child: ContactTile(contact: contact, onTap: () => context.push(Routes.contact(contact.id))),
          );
        },
      ),
    );
  }
}

class _StaleNotice extends StatelessWidget {
  const _StaleNotice({required this.failure, required this.onRetry});

  final AppFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialBanner(
      content: Text('Showing saved contacts. ${describeFailure(failure)}'),
      leading: const Icon(Icons.info_outline),
      actions: [TextButton(onPressed: onRetry, child: const Text('Retry'))],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.onRetry});

  final ContactsListState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (state.isLoadingMore) {
      child = const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2));
    } else if (state.loadMoreFailure != null) {
      child = Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(describeFailure(state.loadMoreFailure!), textAlign: TextAlign.center),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      );
    } else if (state.hasMore) {
      // The footer is only built when it is (nearly) on screen, so building
      // it is the signal to fetch the next page — also covers short lists
      // that never scroll.
      WidgetsBinding.instance.addPostFrameCallback((_) => onRetry());
      child = const SizedBox(height: 24);
    } else {
      child = Text(
        '${state.items.length} contact${state.items.length == 1 ? '' : 's'}',
        style: TextStyle(color: Theme.of(context).colorScheme.outline),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(child: child),
    );
  }
}
