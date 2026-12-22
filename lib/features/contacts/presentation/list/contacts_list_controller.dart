import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/di/core_providers.dart';
import '../../../../core/error/failures.dart';
import '../../contacts_providers.dart';
import '../../domain/entities/contact.dart';

const kPageSize = 20;
const kSearchDebounce = Duration(milliseconds: 350);

/// `loading`: the first remote page for the current query is in flight.
/// `error`: that request failed (rows from the cache may still be shown).
enum ListPhase { loading, ready, error }

class ContactsListState extends Equatable {
  const ContactsListState({
    this.items = const [],
    this.query = '',
    this.phase = ListPhase.loading,
    this.failure,
    this.hasLocalData = false,
    this.isLoadingMore = false,
    this.loadMoreFailure,
    this.hasMore = false,
  });

  final List<Contact> items;
  final String query;
  final ListPhase phase;
  final AppFailure? failure;

  /// True once the local store has answered at least once for this query.
  final bool hasLocalData;
  final bool isLoadingMore;
  final AppFailure? loadMoreFailure;
  final bool hasMore;

  ContactsListState copyWith({
    List<Contact>? items,
    String? query,
    ListPhase? phase,
    AppFailure? failure,
    bool clearFailure = false,
    bool? hasLocalData,
    bool? isLoadingMore,
    AppFailure? loadMoreFailure,
    bool clearLoadMoreFailure = false,
    bool? hasMore,
  }) {
    return ContactsListState(
      items: items ?? this.items,
      query: query ?? this.query,
      phase: phase ?? this.phase,
      failure: clearFailure ? null : (failure ?? this.failure),
      hasLocalData: hasLocalData ?? this.hasLocalData,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreFailure: clearLoadMoreFailure ? null : (loadMoreFailure ?? this.loadMoreFailure),
      hasMore: hasMore ?? this.hasMore,
    );
  }

  @override
  List<Object?> get props =>
      [items, query, phase, failure, hasLocalData, isLoadingMore, loadMoreFailure, hasMore];
}

final contactsListControllerProvider =
    NotifierProvider.autoDispose<ContactsListController, ContactsListState>(
  ContactsListController.new,
);

/// Drives the list screen.
///
/// The visible rows always come from the local store (a live query capped at
/// [_visibleLimit]). Remote pages are fetched only to fill that store.
class ContactsListController extends Notifier<ContactsListState> {
  StreamSubscription<List<Contact>>? _localSub;
  Timer? _debounce;
  int _visibleLimit = kPageSize;
  int _remoteSkip = 0;
  int? _remoteTotal;
  bool _localHasMore = false;

  /// Bumped for every new first-page request; older responses are ignored.
  int _generation = 0;

  bool get _remoteHasMore => _remoteTotal == null || _remoteSkip < _remoteTotal!;

  @override
  ContactsListState build() {
    ref.onDispose(() {
      _localSub?.cancel();
      _debounce?.cancel();
    });
    // Coming back online after a failed first load retries automatically.
    ref.listen(isOnlineProvider, (prev, next) {
      final wasOffline = prev?.value == false;
      if (wasOffline && next.value == true && state.phase == ListPhase.error) {
        unawaited(_loadFirstPage());
      }
    });
    Future.microtask(() {
      if (!ref.mounted) return;
      _subscribeLocal();
      unawaited(_loadFirstPage());
    });
    return const ContactsListState();
  }

  void onQueryChanged(String raw) {
    _debounce?.cancel();
    _debounce = Timer(kSearchDebounce, () => _applyQuery(raw.trim()));
  }

  Future<void> refresh() async {
    _visibleLimit = kPageSize;
    _subscribeLocal();
    await _loadFirstPage();
  }

  Future<void> retry() => _loadFirstPage();

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.phase == ListPhase.loading) return;
    final generation = _generation;
    final query = state.query;
    state = state.copyWith(isLoadingMore: true, clearLoadMoreFailure: true);

    AppFailure? failure;
    if (_remoteHasMore) {
      try {
        final page = await ref.read(fetchContactsPageProvider)(
          query: query,
          skip: _remoteSkip,
          limit: kPageSize,
        );
        if (!_isCurrent(generation)) return;
        _remoteSkip += page.fetched;
        _remoteTotal = page.total;
      } on AppFailure catch (f) {
        if (!_isCurrent(generation)) return;
        failure = f;
      }
    }

    // Even when the network fails, reveal more cached rows if there are any.
    final canGrow = failure == null || _localHasMore;
    if (canGrow) {
      _visibleLimit += kPageSize;
      _subscribeLocal();
    }
    state = state.copyWith(
      isLoadingMore: false,
      loadMoreFailure: canGrow ? null : failure,
      clearLoadMoreFailure: canGrow,
      hasMore: _computeHasMore(),
    );
  }

  void _applyQuery(String query) {
    if (!ref.mounted || query == state.query) return;
    _visibleLimit = kPageSize;
    state = state.copyWith(query: query, hasLocalData: false, clearLoadMoreFailure: true);
    _subscribeLocal();
    unawaited(_loadFirstPage());
  }

  Future<void> _loadFirstPage() async {
    final generation = ++_generation;
    final query = state.query;
    _remoteSkip = 0;
    _remoteTotal = null;
    state = state.copyWith(phase: ListPhase.loading, clearFailure: true, clearLoadMoreFailure: true);
    try {
      final page = await ref.read(fetchContactsPageProvider)(query: query, skip: 0, limit: kPageSize);
      if (!_isCurrent(generation)) return;
      _remoteSkip = page.fetched;
      _remoteTotal = page.total;
      state = state.copyWith(phase: ListPhase.ready, hasMore: _computeHasMore());
    } on AppFailure catch (f) {
      if (!_isCurrent(generation)) return;
      state = state.copyWith(phase: ListPhase.error, failure: f, hasMore: _computeHasMore());
    }
  }

  void _subscribeLocal() {
    _localSub?.cancel();
    final limit = _visibleLimit;
    // Ask for one extra row to know whether the cache holds more.
    _localSub = ref.read(watchContactsProvider)(query: state.query, limit: limit + 1).listen((rows) {
      if (!ref.mounted) return;
      _localHasMore = rows.length > limit;
      state = state.copyWith(
        items: rows.length > limit ? rows.sublist(0, limit) : rows,
        hasLocalData: true,
        hasMore: _computeHasMore(),
      );
    });
  }

  bool _computeHasMore() => _localHasMore || (_remoteTotal != null && _remoteHasMore);

  bool _isCurrent(int generation) => ref.mounted && generation == _generation;
}
