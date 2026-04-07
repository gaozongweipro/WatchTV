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
      version: 2,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future _onCreate(Database db, int version) async {
    // 频道表
    await db.execute('''
      CREATE TABLE channels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tvg_id TEXT,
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

    // 收藏频道表
    await db.execute('''
      CREATE TABLE favorite_channels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tvg_id TEXT,
        name TEXT NOT NULL,
        logo TEXT,
        group_name TEXT,
        added_at TEXT NOT NULL
      )
    ''');

    // 初始化默认源
    await db.insert('m3u_sources', {
      'name': '默认源',
      'url':
          'https://raw.githubusercontent.com/imDazui/Tvlist-awesome-m3u-m3u8/master/m3u/%E9%BB%91%E9%BE%99%E6%B1%9F%E8%81%94%E9%80%9A%E7%BB%84%E6%92%AD.m3u',
      'last_update': null,
    });
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // 添加tvg_id字段到channels表
      await db.execute('ALTER TABLE channels ADD COLUMN tvg_id TEXT');

      // 创建收藏频道表
      await db.execute('''
        CREATE TABLE favorite_channels (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tvg_id TEXT,
          name TEXT NOT NULL,
          logo TEXT,
          group_name TEXT,
          added_at TEXT NOT NULL
        )
      ''');
    }
  }

  // --- 频道 CRUD ---

  Future<int> insertChannel(Channel channel) async {
    Database db = await database;
    // 检查是否已存在 (以 url 作为唯一标识)
    List<Map> maps = await db.query(
      'channels',
      where: 'url = ?',
      whereArgs: [channel.url],
    );
    if (maps.isNotEmpty) {
      return maps.first['id'];
    }
    return await db.insert('channels', channel.toMap());
  }

  /// 插入频道，返回是否为新增（true=新增，false=已存在跳过）
  Future<bool> insertChannelIfNew(Channel channel) async {
    Database db = await database;
    List<Map> maps = await db.query(
      'channels',
      where: 'url = ?',
      whereArgs: [channel.url],
    );
    if (maps.isNotEmpty) return false;
    await db.insert('channels', channel.toMap());
    return true;
  }

  Future<List<Channel>> getChannels() async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'channels',
      orderBy: 'id DESC',
    );
    return List.generate(maps.length, (i) {
      return Channel.fromMap(maps[i]);
    });
  }

  // 根据名称获取所有同名频道（用于换源）
  Future<List<Channel>> getChannelsByName(String name) async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'channels',
      where: 'name = ?',
      whereArgs: [name],
      orderBy: 'id DESC',
    );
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
    return await db.delete('channels', where: 'id = ?', whereArgs: [id]);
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
    return await db.delete('m3u_sources', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateSource(M3uSource source) async {
    Database db = await database;
    return await db.update(
      'm3u_sources',
      source.toMap(),
      where: 'id = ?',
      whereArgs: [source.id],
    );
  }

  // 清理频道 (从特定源同步时可能需要)
  Future clearChannels() async {
    Database db = await database;
    await db.delete('channels');
  }

  // --- 收藏频道 CRUD ---

  Future<int> addFavorite(FavoriteChannel favorite) async {
    Database db = await database;
    return await db.insert('favorite_channels', favorite.toMap());
  }

  Future<List<FavoriteChannel>> getFavorites() async {
    Database db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'favorite_channels',
      orderBy: 'added_at DESC',
    );
    return List.generate(maps.length, (i) {
      return FavoriteChannel.fromMap(maps[i]);
    });
  }

  Future<int> deleteFavorite(int id) async {
    Database db = await database;
    return await db.delete(
      'favorite_channels',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<bool> isFavorite(String name) async {
    Database db = await database;
    List<Map> maps = await db.query(
      'favorite_channels',
      where: 'name = ?',
      whereArgs: [name],
    );
    return maps.isNotEmpty;
  }

  // 根据名称和tvg_id查找收藏
  Future<FavoriteChannel?> getFavoriteByName(
    String name, {
    String tvgId = '',
  }) async {
    Database db = await database;
    List<Map<String, dynamic>> maps;
    if (tvgId.isNotEmpty) {
      maps = await db.query(
        'favorite_channels',
        where: 'tvg_id = ?',
        whereArgs: [tvgId],
      );
    } else {
      maps = await db.query(
        'favorite_channels',
        where: 'name = ?',
        whereArgs: [name],
      );
    }
    if (maps.isEmpty) return null;
    return FavoriteChannel.fromMap(maps.first);
  }

  // 获取收藏频道的当前可用URL（从channels表动态关联）
  Future<Channel?> getFavoriteChannelUrl(FavoriteChannel favorite) async {
    Database db = await database;
    List<Map<String, dynamic>> maps;

    // 优先通过tvg_id匹配
    if (favorite.tvgId.isNotEmpty) {
      maps = await db.query(
        'channels',
        where: 'tvg_id = ? AND is_available = 1',
        whereArgs: [favorite.tvgId],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (maps.isNotEmpty) return Channel.fromMap(maps.first);
    }

    // 其次通过名称匹配
    maps = await db.query(
      'channels',
      where: 'name = ? AND is_available = 1',
      whereArgs: [favorite.name],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (maps.isNotEmpty) return Channel.fromMap(maps.first);

    // 如果没有可用的，返回任意一个匹配的
    if (favorite.tvgId.isNotEmpty) {
      maps = await db.query(
        'channels',
        where: 'tvg_id = ?',
        whereArgs: [favorite.tvgId],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (maps.isNotEmpty) return Channel.fromMap(maps.first);
    }

    maps = await db.query(
      'channels',
      where: 'name = ?',
      whereArgs: [favorite.name],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (maps.isNotEmpty) return Channel.fromMap(maps.first);

    return null;
  }

  // 同步时激活收藏频道
  Future<void> activateFavorites() async {
    Database db = await database;
    // 这个方法在同步后调用，更新收藏频道的logo等信息
    final favorites = await getFavorites();
    for (var favorite in favorites) {
      final channel = await getFavoriteChannelUrl(favorite);
      if (channel != null && channel.logo.isNotEmpty && favorite.logo.isEmpty) {
        // 更新收藏频道的logo
        await db.update(
          'favorite_channels',
          {'logo': channel.logo},
          where: 'id = ?',
          whereArgs: [favorite.id],
        );
      }
    }
  }
}
