# Contacts Manager: offline-first Flutter app

An offline-first contacts app built on [dummyjson.com/users](https://dummyjson.com/docs/users). You can browse a paginated list, search it, view details, and create, edit or delete contacts. Everything works offline. The local database is the only thing the UI reads from. Changes made offline go into a sync queue that is sent automatically when the connection comes back.

| | |
|---|---|
| Flutter | **3.50.1** (stable), Dart 3.14.0 |
| State management | Riverpod 3 |
| Local DB | sqflite (SQLite) |
| Networking | dio + connectivity_plus |
| Routing | go_router |
| Tests | flutter_test + mocktail + sqflite_common_ffi (in-memory SQLite) |

## Run it

```bash
flutter pub get
flutter run                 # any Android/iOS device or emulator
flutter test                # all unit + widget tests (single command)
flutter test --coverage     # writes coverage/lcov.info
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
```

No API key is needed. Tests run on the host and need no device or network (on Linux, install `libsqlite3-dev`; CI does this).

## Architecture

```
lib/
├── core/                      cross-cutting, feature-agnostic
│   ├── error/failures.dart        sealed AppFailure hierarchy (typed errors)
│   ├── network/dio_client.dart    Dio config (timeouts) + DioException → AppFailure
│   ├── connectivity/              ConnectivityService interface + connectivity_plus impl
│   ├── di/core_providers.dart     DB, Dio, connectivity, clock providers
│   ├── router/                    go_router config + typed route helpers
│   └── theme/                     persisted light/dark theme
└── features/contacts/
    ├── domain/                    pure Dart, no Flutter/IO
    │   ├── entities/              Contact, ContactDraft, PageResult, SyncSummary
    │   ├── repositories/          ContactsRepository (interface)
    │   ├── usecases/              WatchContacts, FetchContactsPage, SaveContact, DeleteContact, …
    │   └── contact_validator.dart
    ├── data/
    │   ├── models/                ContactDto (JSON), OutboxEntry
    │   ├── datasources/           Remote (Dio) and Local (sqflite) behind interfaces
    │   ├── repositories/          ContactsRepositoryImpl
    │   └── sync/                  SyncEngine + BackoffPolicy
    ├── presentation/              screens, Riverpod controllers, widgets
    └── contacts_providers.dart    DI wiring for the feature
```

```mermaid
flowchart LR
  subgraph Presentation
    UI[Screens / widgets] --> C[Riverpod controllers]
  end
  subgraph Domain
    UC[Use cases] --> RI[[ContactsRepository]]
  end
  subgraph Data
    R[ContactsRepositoryImpl] --> L[(SQLite: contacts + outbox)]
    R --> RM[Remote: Dio → dummyjson]
    S[SyncEngine] --> L
    S --> RM
    N[ConnectivityService] --> S
  end
  C --> UC
  RI -.implements.- R
  L -- change stream --> R
```

- **Layers depend inwards only.** Widgets call use cases through providers, never Dio or SQL. The domain layer has no Flutter, Dio or sqflite imports.
- **The repository sits behind an interface.** Widget tests swap in an in-memory fake, and unit tests mock the remote data source.
- **DI is done with Riverpod providers.** The database and `SharedPreferences` are opened in `main` and injected with `overrideWithValue`. There are no global singletons.
- **Models are immutable** (`Equatable`, `copyWith`). JSON is hand-written in `ContactDto`, so it tolerates missing or wrongly typed fields and needs no code generation step.

### Why Riverpod and sqflite

- **Riverpod:** a single tool covers DI and state, with compile-safe overrides for tests and no `BuildContext` needed to reach dependencies. `Notifier` and `StreamProvider` fit a UI that reads streams from the database.
- **sqflite:** offline search needs real queries (`LIKE` on name and email, ordering, `LIMIT`), and the outbox needs atomic transactions ("write the row and enqueue the operation" either both succeed or both fail). SQLite gives both. It also runs in-memory on the host through `sqflite_common_ffi`, so the DB logic is tested for real rather than mocked.

## Offline-first data flow

1. **Reads.** Every screen subscribes to a live query on SQLite. `ContactsRepositoryImpl._watch` re-runs the query whenever the local store reports a change, and emits only the latest result.
2. **Pagination.** The list shows up to `visibleLimit` rows from the DB. Scrolling to the footer (a) fetches the next remote page (`limit`/`skip`) and merges it into the DB, then (b) raises `visibleLimit`. If the network fails, rows that are already cached are still revealed, and the footer shows the error with a **Retry** button.
3. **Search** is debounced (350 ms). It queries SQLite immediately, so it works offline. When online, it also calls `/users/search` to fill the cache.
4. **Writes** (create, edit, delete) go only to SQLite plus the outbox, in one transaction. The UI updates immediately because the stream emits. The network is never on the path of a user action.

## Sync queue (outbox)

Table `outbox(id, contact_id, operation, state, attempts, next_attempt_at, last_error)`, plus a per-row `contacts.sync_status` of `synced`, `pending` or `failed`, shown as a badge on each row and on the detail screen. The app bar chip shows *N pending* or *N failed · tap to retry*.

**Operations store no payload.** The contact row is read at send time, so the latest local edit always wins and repeated edits never pile up.

**When it runs** (`SyncEngine`):
- at app start (operations left "in flight" by a killed app are reset);
- whenever the user queues work;
- when connectivity comes back;
- when the next backoff timer fires.

Only one drain runs at a time; a trigger that arrives during a drain causes one more pass.

**Ordering.** Operations for the same contact are strictly ordered: only the *head* operation for each contact can be sent.

**Failures:**

| Error | Handling |
|---|---|
| Timeout, 5xx, 429, network error while online | Retry with exponential backoff (2 s, 4 s, 8 s, … capped at 60 s). After 5 attempts the operation is marked **failed** and the row shows the error. The user can retry from the app bar chip or the detail screen. A new edit to that contact also re-queues it. |
| Connection dropped mid-request (device now offline) | The operation is put back to `pending` **without** counting an attempt. The engine waits for the connectivity event instead of polling. |
| 4xx (validation and similar) | Fails immediately; retrying won't help. |

### Conflict and ordering cases (all covered by tests)

Rules are applied when the operation is queued, inside the same transaction:

| Sequence while offline | Result |
|---|---|
| **create → edit** | One `create`, sent with the edited data. |
| **create → delete** | Row and operations removed entirely. Nothing is sent, since the server never knew about it. |
| **edit → delete** (server contact) | The `update` is dropped and only `delete` is sent. The row becomes a hidden *tombstone*. |
| **create (in flight) → delete** | `delete` is queued *behind* the create. Once the create returns a server id, the delete is sent using that id. |
| **double-tap Save** | The form creates its UUID once, and `create` with an existing id does nothing. The button is also disabled while saving. |
| **refresh after local edit or delete** | A server snapshot never overwrites a row the user changed (`locally_modified`), and never brings back a tombstoned one. Local changes win. |
| **update returns 404** | The record is missing on the server, so it is re-created with `POST`, since the local copy is the source of truth. **delete returns 404** counts as success (deleting is idempotent). |

## Edge cases from §4

| Case | Handling |
|---|---|
| First launch offline, empty cache | Shows *"No saved contacts yet"* with Retry. It retries automatically when connectivity returns. No endless spinner: requests time out after 10–15 s. |
| Connection drops mid-pagination | Cached rows are still shown; the footer shows the error with Retry. |
| Connection drops mid-sync | The operation is released without penalty and resumes on reconnect. |
| Rapid typing during an in-flight search | Debounced, and each first-page request has a generation number; responses for an older query are ignored. The local query stream is re-subscribed per query, so older results never show. |
| Create offline, then edit or delete it | See the conflict table above. |
| Duplicate submit | Idempotent id plus the disabled button (widget test included). |
| Long names, unusual characters | `maxLines` with ellipsis in rows and wrapping on the detail screen. Unicode initials (`runes`). Widget test with 200+ character names and emoji. |
| Rotation, small screens, text scaling | Scrollable layouts everywhere, max reading width on tablets. Widget test at 320×568 with 2× text scale. |

## Tests

```bash
flutter test            # 49 tests, ~3 s
flutter test --coverage
```

| Suite | What it covers |
|---|---|
| `data/contacts_local_data_source_test` | Real in-memory SQLite: search and escaping, ordering, merge rules, every queue-merging case, head-of-line ordering, failed → re-queued. |
| `data/sync_engine_test` | Mocked remote: success, **offline path**, backoff timing and give-up → retry, non-retryable failure, connection drop mid-sync, 404 → re-create, edit+delete, create-then-delete ordering. |
| `data/contacts_repository_impl_test` | Mocked remote: page merge feeding the stream, **offline throws NetworkFailure and the cache stays readable**, **typed failure path**, local-first writes. |
| `data/contact_dto_test`, `core/dio_error_mapping_test` | Parsing tolerance, request body, error → failure mapping. |
| `domain/*` | Validator rules and the `SaveContact` use case (trims input, rejects invalid drafts). |
| `presentation/*` (widget) | Form validation, **double-tap Save → 1 contact**, offline first launch, debounced search, swipe-delete with confirmation, layout with long names and large text (no overflow). |

**Approximate line coverage:** data **88%**, domain **72%** (most of the gap is `copyWith` and `props` boilerplate), presentation 67%.

## Bonus items done

- Light/dark theme that persists (`shared_preferences`; used only for this setting).
- GitHub Actions CI (`.github/workflows/ci.yml`): format check, `flutter analyze`, tests.
- Extra widget tests, plus friendly empty, error and offline states.

## Assumptions

- **dummyjson does not persist writes.** `POST /users/add` always returns id 209, and later `PUT`/`DELETE` on that id return 404. To keep the user's work visible:
  - Rows changed on this device stay authoritative locally (they are never overwritten by a later fetch).
  - Deletes keep a tombstone.
  - Update-404 falls back to re-create.

  With a real backend I would compare a server `updatedAt`/version instead of using `locally_modified` (see "Known issues").
- Server contacts get a deterministic local id (`r_<id>`), so fetching a page again updates rows instead of duplicating them. Contacts created locally use a UUID and are listed first, newest on top.
- The form edits first and last name, email, phone, company, job title and city. Other fields are shown read-only on the detail screen.
- Rules: first name is required. Email must look like an address. Phone may contain `+ ( ) - . space`, with 7–15 digits.

## Not done / known issues

- **Conflict resolution is "local wins".** There is no server version or `updatedAt` to merge against. On a real API I'd add optimistic concurrency (ETag/version) and a conflict UI.
- **Search uses `LIKE`, not FTS.** SQLite `LIKE` is case-insensitive only for ASCII. FTS5 would be the next step for large datasets.
- The sync engine runs only while the app is in the foreground. A real app would add `workmanager` for background sync.
- **Local and remote order can briefly disagree.** Search results from the server are merged into the cache and shown in local order (server id), so a remote relevance ranking is not kept.
- There are no golden tests or integration tests on a device. The offline → online flow was checked by hand on an Android emulator using airplane mode.
