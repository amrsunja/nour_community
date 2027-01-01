import 'dart:convert';
import 'dart:math';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../errors/exceptions/database/database_exception.dart' as ex;
import '../../../utils/talker/talker.dart';
import '../secure_storage/secure_storage_config.dart';
import '../secure_storage/secure_storage_services.dart';
import 'sqlite_config.dart';

final sqliteServicesProvider = Provider<SQLiteServices>((ref) {
  return SQLiteServicesImpl(secureStorage: SecureStorageServicesImpl());
});

const int _dbVersion = 6;

abstract class SQLiteServices {
  String dayKey(DateTime date);
  Database get db;
  Future<void> initDatabase();
}

class SQLiteServicesImpl implements SQLiteServices {
  final SecureStorageServices secureStorage;

  SQLiteServicesImpl({required this.secureStorage});

  Database? _database;

  @override
  Database get db {
    if (_database == null) {
      throw ex.DatabaseException(
        type: ex.DatabaseExceptionType.read,
        message: 'The database is not initialized',
      );
    }
    return _database!;
  }

  @override
  Future<void> initDatabase() async {
    /// Will open db if it is not opened
    if (_database != null && _database!.isOpen) return;

    final psw = await _getOrCreateDbPassword();

    _database = await _openDB(psw);

    talker.debug('Opened database: ${_database?.database.toString()}');
  }

  Future<Database?> _openDB(String password) async {
    try {
      return await openDatabase(
        'nourcommunity.db',
        password: password,
        version: _dbVersion,
        onCreate: (db, version) async {
          // Settings table
          await db.execute('''
            CREATE TABLE ${SQLiteConfig.settingsTableName} (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              ${SQLiteConfig.languageCodeKey} TEXT,
              ${SQLiteConfig.countryCodeKey} TEXT,
              ${SQLiteConfig.themeModeKey} TEXT NOT NULL,
              ${SQLiteConfig.notifPrayerFajrKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifPrayerDhuhrKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifPrayerAsrKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifPrayerMaghribKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifPrayerIshaKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifMorningAdhkarKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifEveningAdhkarKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.notifDailyAyahKey} INTEGER NOT NULL DEFAULT 0,
              ${SQLiteConfig.favoriteReciterKey} TEXT,
              ${SQLiteConfig.prayerSettingsKey} TEXT,
              ${SQLiteConfig.premiumCacheKey} TEXT,
              ${SQLiteConfig.premiumBannerDismissedAtKey} TEXT,
              ${SQLiteConfig.premiumNoticesKey} TEXT
            );
          ''');

          talker.debug('Created All tables for new app database');
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await _addColumnIfMissing(
              db,
              SQLiteConfig.settingsTableName,
              SQLiteConfig.notifPrayersKey,
              'INTEGER NOT NULL DEFAULT 0',
            );
            await _addColumnIfMissing(
              db,
              SQLiteConfig.settingsTableName,
              SQLiteConfig.notifMorningAdhkarKey,
              'INTEGER NOT NULL DEFAULT 0',
            );
            await _addColumnIfMissing(
              db,
              SQLiteConfig.settingsTableName,
              SQLiteConfig.notifEveningAdhkarKey,
              'INTEGER NOT NULL DEFAULT 0',
            );
            await _addColumnIfMissing(
              db,
              SQLiteConfig.settingsTableName,
              SQLiteConfig.notifDailyAyahKey,
              'INTEGER NOT NULL DEFAULT 0',
            );
          }
          if (oldVersion < 3) {
            await _addColumnIfMissing(
              db,
              SQLiteConfig.settingsTableName,
              SQLiteConfig.favoriteReciterKey,
              'TEXT',
            );
          }
          if (oldVersion < 4) {
            await _addColumnIfMissing(
              db,
              SQLiteConfig.settingsTableName,
              SQLiteConfig.prayerSettingsKey,
              'TEXT',
            );
          }
          if (oldVersion < 5) {
            // Per-prayer notification columns replace the single notif_prayers
            // flag. Seed each from the legacy flag so existing users keep their
            // "prayers on/off" choice (all five inherit the old value).
            for (final column in [
              SQLiteConfig.notifPrayerFajrKey,
              SQLiteConfig.notifPrayerDhuhrKey,
              SQLiteConfig.notifPrayerAsrKey,
              SQLiteConfig.notifPrayerMaghribKey,
              SQLiteConfig.notifPrayerIshaKey,
            ]) {
              await _addColumnIfMissing(
                db,
                SQLiteConfig.settingsTableName,
                column,
                'INTEGER NOT NULL DEFAULT 0',
              );
            }
            final settingsColumns = await db.rawQuery(
              'PRAGMA table_info(${SQLiteConfig.settingsTableName});',
            );
            final hasLegacyFlag = settingsColumns.any(
              (c) => c['name'] == SQLiteConfig.notifPrayersKey,
            );
            if (hasLegacyFlag) {
              await db.execute(
                'UPDATE ${SQLiteConfig.settingsTableName} SET '
                '${SQLiteConfig.notifPrayerFajrKey} = ${SQLiteConfig.notifPrayersKey}, '
                '${SQLiteConfig.notifPrayerDhuhrKey} = ${SQLiteConfig.notifPrayersKey}, '
                '${SQLiteConfig.notifPrayerAsrKey} = ${SQLiteConfig.notifPrayersKey}, '
                '${SQLiteConfig.notifPrayerMaghribKey} = ${SQLiteConfig.notifPrayersKey}, '
                '${SQLiteConfig.notifPrayerIshaKey} = ${SQLiteConfig.notifPrayersKey};',
              );
            }
          }
          if (oldVersion < 6) {
            // Premium: display cache, home banner dismissal, one-time notices.
            for (final column in [
              SQLiteConfig.premiumCacheKey,
              SQLiteConfig.premiumBannerDismissedAtKey,
              SQLiteConfig.premiumNoticesKey,
            ]) {
              await _addColumnIfMissing(
                db,
                SQLiteConfig.settingsTableName,
                column,
                'TEXT',
              );
            }
          }
        },
        onOpen: (db) async {
          await db.rawQuery('PRAGMA cipher_version;');
          // Guarantee the singleton settings row exists. Without it every
          // `UPDATE ... WHERE id = 1` (language, reciter, etc.) silently
          // affects 0 rows and reads fall back to defaults. Runs after
          // onCreate/onUpgrade and is idempotent (INSERT OR IGNORE).
          await db.insert(SQLiteConfig.settingsTableName, {
            'id': 1,
            SQLiteConfig.themeModeKey: 'system',
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        },
      );
    } catch (e) {
      throw ex.DatabaseException(
        message: 'Error when we try to open database',
        type: ex.DatabaseExceptionType.read,
      );
    }
  }

  /// `ALTER TABLE ... ADD COLUMN` that is a no-op when the column already
  /// exists. Keeps upgrades safe when a device's schema is ahead of its
  /// `user_version` (otherwise SQLite throws "duplicate column name" and the
  /// database can never be opened again).
  Future<void> _addColumnIfMissing(
    DatabaseExecutor db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table);');
    final exists = columns.any((c) => c['name'] == column);
    if (exists) {
      talker.debug('Column $table.$column already exists, skipping migration');
      return;
    }
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition;');
  }

  Future<String> _getOrCreateDbPassword() async {
    final keyName = SecureStorageConfig.sqfliteDbPasswordKey;
    final existingKey = await secureStorage.readData(keyName);
    talker.debug('Find existing DB key');

    if (existingKey != null) {
      return existingKey;
    }

    final password = _generateDbKey();
    talker.debug('Generated new DB key');

    await secureStorage.writeData(keyName, password);
    talker.debug('Saved new DB key into secure storage');

    return password;
  }

  String _generateDbKey() {
    /// 32 bytes → AES-256
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final key = base64UrlEncode(bytes);
    return key;
  }

  @override
  String dayKey(DateTime date) {
    /// -- YYYY-MM-DD
    final d = DateTime(date.year, date.month, date.day);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
}
