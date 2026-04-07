import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/channel.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  static Database? _database;

  factory DatabaseService() => _instance;

  DatabaseService._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'watch_tv.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future _onCreate(Database db, int version) async {
    // 频道表
    await db.execute('''
      CREATE TABLE channels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        logo TEXT,
        url TEXT NOT NULL,
        group_name TEXT,
        is_favorite INTEGER DEFAULT 0,
        is_available INTEGER DEFAULT 1
      )
    ''');

    // M3U 源表
    await db.execute('''
      CREATE TABLE m3u_sources (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        url TEXT NOT NULL,
        last_update TEXT
      )
    ''');
    
    // 初始化默认源 (可以添加一些基础源，但根据要求一期功能需要自动检索更新)
    // 这里预置一个测试用的大陆源
    await db.insert('m3u_sources', {
      'name': '默认源',
      'url': 'https://raw.githubusercontent.com/fanmingming/live/main/tv/m3u/ipv6.m3u',
      'last_update': null,
    });
  }

  // --- 频道 CRUD ---

  Future<int> insertChannel(Channel channel) async {
    Database db = await database;
    // 检查是否已存在 (以 url 作为唯一标识)
    List<Map> maps = await db.query('channels', where: 'url = ?', whereArgs: [channel.url]);
    if (maps.isNotEmpty) {
      return maps.first['id'];
    }
    return await db.insert('channels', channel.toMap());
  }

  /// 插入频道，返回是否为新增（true=新增，false=已存在跳过）
  Future<bool> insertChannelIfNew(Channel channel) async {
    Database db = await database;
    List<Map> maps = await db.query('channels', where: 'url = ?', whereArgs: [channel.url]);
    if (maps.isNotEmpty) return false;
    await db.insert('channels', channel.toMap());
    return true;
  }

  Future<List<Channel>> getChannels() async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query('channels', orderBy: 'id DESC');
    return List.generate(maps.length, (i) {
      return Channel.fromMap(maps[i]);
    });
  }

  Future<int> updateChannel(Channel channel) async {
    Database db = await database;
    return await db.update(
      'channels',
      channel.toMap(),
      where: 'id = ?',
      whereArgs: [channel.id],
    );
  }

  Future<int> deleteChannel(int id) async {
    Database db = await database;
    return await db.delete(
      'channels',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // --- M3U 源 CRUD ---

  Future<int> insertSource(M3uSource source) async {
    Database db = await database;
    return await db.insert('m3u_sources', source.toMap());
  }

  Future<List<M3uSource>> getSources() async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query('m3u_sources');
    return List.generate(maps.length, (i) {
      return M3uSource.fromMap(maps[i]);
    });
  }

  Future<int> deleteSource(int id) async {
    Database db = await database;
    return await db.delete(
      'm3u_sources',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
  
  // 清理频道 (从特定源同步时可能需要)
  Future clearChannels() async {
    Database db = await database;
    await db.delete('channels');
  }
}
