import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

abstract final class Tables {
  static const contacts = 'contacts';
  static const outbox = 'outbox';
}

const _schemaVersion = 1;

/// Opens (and creates on first run) the app database.
///
/// [factory], [path] and [singleInstance] are injectable so tests can use
/// isolated in-memory FFI databases.
Future<Database> openAppDatabase({
  DatabaseFactory? factory,
  String? path,
  bool singleInstance = true,
}) async {
  final dbFactory = factory ?? databaseFactory;
  final dbPath = path ?? p.join(await dbFactory.getDatabasesPath(), 'contacts.db');
  return dbFactory.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      version: _schemaVersion,
      singleInstance: singleInstance,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        final batch = db.batch()
          ..execute('''
            CREATE TABLE ${Tables.contacts} (
              id TEXT PRIMARY KEY,
              remote_id INTEGER,
              first_name TEXT NOT NULL,
              last_name TEXT NOT NULL DEFAULT '',
              email TEXT NOT NULL DEFAULT '',
              phone TEXT NOT NULL DEFAULT '',
              image_url TEXT,
              company TEXT NOT NULL DEFAULT '',
              job_title TEXT NOT NULL DEFAULT '',
              city TEXT NOT NULL DEFAULT '',
              address TEXT NOT NULL DEFAULT '',
              country TEXT NOT NULL DEFAULT '',
              birth_date TEXT NOT NULL DEFAULT '',
              sort_key INTEGER NOT NULL,
              sync_status TEXT NOT NULL,
              sync_error TEXT,
              is_deleted INTEGER NOT NULL DEFAULT 0,
              locally_modified INTEGER NOT NULL DEFAULT 0,
              updated_at INTEGER NOT NULL
            )''')
          ..execute('CREATE INDEX idx_contacts_list ON ${Tables.contacts} (is_deleted, sort_key)')
          ..execute('''
            CREATE TABLE ${Tables.outbox} (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              contact_id TEXT NOT NULL,
              operation TEXT NOT NULL,
              state TEXT NOT NULL,
              attempts INTEGER NOT NULL DEFAULT 0,
              next_attempt_at INTEGER NOT NULL,
              last_error TEXT,
              created_at INTEGER NOT NULL
            )''')
          ..execute('CREATE INDEX idx_outbox_contact ON ${Tables.outbox} (contact_id)');
        await batch.commit(noResult: true);
      },
    ),
  );
}
