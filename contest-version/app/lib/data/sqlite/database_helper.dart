import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// SQLiteデータベースヘルパー
/// アプリ全体で1つのDBインスタンスを管理するシングルトン
class DatabaseHelper {
  static Database? _database;
  static const String _dbName = 'ehime_family_navi.db';
  static const int _dbVersion = 2;

  /// データベースインスタンスを取得（初回のみ作成）
  static Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  /// データベースを初期化する
  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// テーブル作成
  static Future<void> _onCreate(Database db, int version) async {
    // イベントテーブル（description付き）
    await db.execute('''
      CREATE TABLE events (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        sponsor_id TEXT,
        requires_reservation INTEGER NOT NULL DEFAULT 0,
        date_time TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        address TEXT,
        description TEXT
      )
    ''');

    // 設定テーブル（キーバリュー形式）
    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    // 予約済みイベントテーブル
    await db.execute('''
      CREATE TABLE reservations (
        event_id TEXT PRIMARY KEY,
        reserved_at TEXT NOT NULL
      )
    ''');
  }

  /// バージョンアップ時のマイグレーション
  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // v2: descriptionカラム追加
      await db.execute('ALTER TABLE events ADD COLUMN description TEXT');
    }
  }

  /// データベースを削除してリセットする
  static Future<void> resetDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    await deleteDatabase(path);
    _database = null;
  }
}
