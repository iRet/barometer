import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DBHelper {
  static final DBHelper instance = DBHelper._init();
  static Database? _database;

  DBHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('barometer.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const doubleType = 'REAL NOT NULL';
    const integerType = 'INTEGER NOT NULL';

    await db.execute('''
CREATE TABLE readings ( 
  id $idType, 
  pressure $doubleType,
  timestamp $integerType
  )
''');
  }

  Future<int> insertReading(double pressure, DateTime timestamp) async {
    final db = await database;
    final data = {
      'pressure': pressure,
      'timestamp': timestamp.millisecondsSinceEpoch,
    };
    return await db.insert('readings', data);
  }

  Future<List<Map<String, dynamic>>> getRecentReadings({int limit = 50}) async {
    final db = await database;
    return await db.query(
      'readings',
      orderBy: 'timestamp DESC',
      limit: limit,
    );
  }

  Future<void> cleanupOldReadings() async {
    final db = await database;
    // Keep only last 24 hours of data
    final cutoff = DateTime.now().subtract(const Duration(hours: 24)).millisecondsSinceEpoch;
    await db.delete('readings', where: 'timestamp < ?', whereArgs: [cutoff]);
  }
}
