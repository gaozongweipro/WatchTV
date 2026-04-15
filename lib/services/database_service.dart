import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/channel.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  static Database? _database;
  static Completer<Database>? _completer;

  factory DatabaseService() => _instance;

  DatabaseService._internal();

  /// 获取数据库实例，使用 Completer 确保并发安全
  Future<Database> get database async {
    if (_database != null) return _database!;

    // 如果正在初始化，等待初始化完成
    if (_completer != null) {
      return _completer!.future;
    }

    // 开始初始化
    _completer = Completer<Database>();
    try {
      debugPrint('[DatabaseService] 开始初始化数据库');
      _database = await _initDatabase().timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          debugPrint('[DatabaseService] 数据库初始化超时');
          throw Exception('数据库初始化超时');
        },
      );
      _completer!.complete(_database);
      debugPrint('[DatabaseService] 数据库初始化成功');
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] 数据库初始化失败: $e');
      debugPrint('[DatabaseService] 堆栈跟踪: $stackTrace');
      _completer!.completeError(e, stackTrace);
      _completer = null;
      rethrow;
    }

    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'watch_tv.db');
    debugPrint('[DatabaseService] 数据库路径: $path');
    return await openDatabase(
      path,
      version: 5,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    debugPrint('[DatabaseService] 创建数据库表，版本: $version');
    try {
      // 频道表
      await db.execute('''
        CREATE TABLE channels (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tvg_id TEXT,
          name TEXT NOT NULL,
          logo TEXT,
          url TEXT NOT NULL,
          group_name TEXT,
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

      // 设置表
      await db.execute('''
        CREATE TABLE settings (
          key TEXT PRIMARY KEY,
          value TEXT
        )
      ''');

      // 创建索引
      await _createIndexes(db);

      // 初始化默认源
      await db.insert('m3u_sources', {
        'name': '默认源',
        'url':
            'https://raw.githubusercontent.com/imDazui/Tvlist-awesome-m3u-m3u8/master/m3u/%E5%9B%BD%E5%86%85%E7%94%B5%E8%A7%86%E5%8F%B0202509.m3u',
        'last_update': null,
      });

      debugPrint('[DatabaseService] 数据库表创建完成');
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] 创建数据库表失败: $e\n$stackTrace');
      rethrow;
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    debugPrint('[DatabaseService] 升级数据库: v$oldVersion -> v$newVersion');
    try {
      if (oldVersion < 2) {
        // 添加tvg_id字段到channels表
        await db.execute('ALTER TABLE channels ADD COLUMN tvg_id TEXT');

        // 创建收藏频道表（如果不存在）
        await db.execute('''
          CREATE TABLE IF NOT EXISTS favorite_channels (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tvg_id TEXT,
            name TEXT NOT NULL,
            logo TEXT,
            group_name TEXT,
            added_at TEXT NOT NULL
          )
        ''');
      }
      if (oldVersion < 3) {
        // 为 channels 表的 url 字段创建唯一索引
        await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_channels_url ON channels(url)',
        );
      }
      if (oldVersion < 4) {
        // 添加新索引
        await _createIndexes(db);
      }
      if (oldVersion < 5) {
        // 重建 channels 表以移除 is_favorite 字段
        await db.execute('''
          CREATE TABLE channels_new (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tvg_id TEXT,
            name TEXT NOT NULL,
            logo TEXT,
            url TEXT NOT NULL,
            group_name TEXT,
            is_available INTEGER DEFAULT 1
          )
        ''');
        await db.execute('''
          INSERT INTO channels_new (id, tvg_id, name, logo, url, group_name, is_available)
          SELECT id, tvg_id, name, logo, url, group_name, is_available FROM channels
        ''');
        await db.execute('DROP TABLE channels');
        await db.execute('ALTER TABLE channels_new RENAME TO channels');
        await _createIndexes(db);
        debugPrint('[DatabaseService] 已移除 channels 表的 is_favorite 字段');
      }

      debugPrint('[DatabaseService] 数据库升级完成');
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] 数据库升级失败: $e\n$stackTrace');
      rethrow;
    }
  }

  /// 创建必要的索引
  Future<void> _createIndexes(Database db) async {
    try {
      // URL 唯一索引（用于去重）
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_channels_url ON channels(url)',
      );

      // 名称索引（用于查询）
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_channels_name ON channels(name)',
      );

      // tvg_id 索引（用于查询）
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_channels_tvg_id ON channels(tvg_id)',
      );

      // 分组索引（用于按分组查询）
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_channels_group ON channels(group_name)',
      );

      // 收藏频道名称索引
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_favorites_name ON favorite_channels(name)',
      );

      // 收藏频道 tvg_id 索引
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_favorites_tvg_id ON favorite_channels(tvg_id)',
      );

      debugPrint('[DatabaseService] 索引创建完成');
    } catch (e) {
      debugPrint('[DatabaseService] 创建索引时出错（可能已存在）: $e');
    }
  }

  // --- 频道 CRUD ---

  /// 插入单个频道，返回插入的 ID（已存在则返回现有 ID）
  Future<int> insertChannel(Channel channel) async {
    try {
      Database db = await database;
      // 使用 INSERT OR IGNORE + SELECT 组合，避免竞态条件
      await db.insert(
        'channels',
        channel.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

      // 查询实际的 ID
      final result = await db.query(
        'channels',
        columns: ['id'],
        where: 'url = ?',
        whereArgs: [channel.url],
        limit: 1,
      );

      return result.isNotEmpty ? result.first['id'] as int : 0;
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] insertChannel 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 插入频道，返回是否为新增（true=新增，false=已存在跳过）
  Future<bool> insertChannelIfNew(Channel channel) async {
    try {
      Database db = await database;
      final result = await db.insert(
        'channels',
        channel.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      // result 为 0 表示冲突（已存在），> 0 表示新插入的 ID
      return result > 0;
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] insertChannelIfNew 失败: $e\n$stackTrace');
      return false;
    }
  }

  /// 批量插入频道列表，使用事务和批处理提高性能
  /// 返回成功插入的新频道数量
  Future<int> insertChannelsBatch(List<Channel> channels) async {
    if (channels.isEmpty) return 0;

    try {
      Database db = await database;
      int addedCount = 0;

      await db.transaction((txn) async {
        final batch = txn.batch();
        for (var channel in channels) {
          batch.insert(
            'channels',
            channel.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        final results = await batch.commit();

        // 统计成功插入的数量
        // INSERT OR IGNORE 成功时返回 row ID (>0)，冲突时返回被忽略行的 ID（负数）或 0
        for (var result in results) {
          if (result is int && result > 0) {
            addedCount++;
          }
        }
      });

      debugPrint(
        '[DatabaseService] 批量插入完成: ${channels.length} 条，新增 $addedCount 条',
      );
      return addedCount;
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] insertChannelsBatch 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 获取所有频道
  Future<List<Channel>> getChannels() async {
    try {
      Database db = await database;
      final List<Map<String, dynamic>> maps = await db.query(
        'channels',
        orderBy: 'id DESC',
      );
      return List.generate(maps.length, (i) {
        return Channel.fromMap(maps[i]);
      });
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getChannels 失败: $e\n$stackTrace');
      return [];
    }
  }

  /// 根据名称获取所有同名频道（用于换源）
  Future<List<Channel>> getChannelsByName(String name) async {
    try {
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
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getChannelsByName 失败: $e\n$stackTrace');
      return [];
    }
  }

  /// 更新频道
  Future<int> updateChannel(Channel channel) async {
    try {
      Database db = await database;
      return await db.update(
        'channels',
        channel.toMap(),
        where: 'id = ?',
        whereArgs: [channel.id],
      );
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] updateChannel 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 删除频道
  Future<int> deleteChannel(int id) async {
    try {
      Database db = await database;
      return await db.delete('channels', where: 'id = ?', whereArgs: [id]);
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] deleteChannel 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 更新频道可用性状态
  Future<void> updateChannelAvailability(int id, bool isAvailable) async {
    try {
      Database db = await database;
      await db.update(
        'channels',
        {'is_available': isAvailable ? 1 : 0},
        where: 'id = ?',
        whereArgs: [id],
      );
    } catch (e, stackTrace) {
      debugPrint(
        '[DatabaseService] updateChannelAvailability 失败: $e\n$stackTrace',
      );
    }
  }

  /// 根据ID获取频道
  Future<Channel?> getChannelById(int id) async {
    try {
      Database db = await database;
      List<Map<String, dynamic>> maps = await db.query(
        'channels',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (maps.isEmpty) return null;
      return Channel.fromMap(maps.first);
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getChannelById 失败: $e\n$stackTrace');
      return null;
    }
  }

  /// 清理所有频道
  Future<void> clearChannels() async {
    try {
      Database db = await database;
      await db.delete('channels');
      debugPrint('[DatabaseService] 已清理所有频道');
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] clearChannels 失败: $e\n$stackTrace');
    }
  }

  // --- M3U 源 CRUD ---

  /// 插入 M3U 源
  Future<int> insertSource(M3uSource source) async {
    try {
      Database db = await database;
      return await db.insert('m3u_sources', source.toMap());
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] insertSource 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 获取所有 M3U 源
  Future<List<M3uSource>> getSources() async {
    try {
      Database db = await database;
      final List<Map<String, dynamic>> maps = await db.query('m3u_sources');
      return List.generate(maps.length, (i) {
        return M3uSource.fromMap(maps[i]);
      });
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getSources 失败: $e\n$stackTrace');
      return [];
    }
  }

  /// 删除 M3U 源
  Future<int> deleteSource(int id) async {
    try {
      Database db = await database;
      return await db.delete('m3u_sources', where: 'id = ?', whereArgs: [id]);
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] deleteSource 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 更新 M3U 源
  Future<int> updateSource(M3uSource source) async {
    try {
      Database db = await database;
      return await db.update(
        'm3u_sources',
        source.toMap(),
        where: 'id = ?',
        whereArgs: [source.id],
      );
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] updateSource 失败: $e\n$stackTrace');
      return 0;
    }
  }

  // --- 收藏频道 CRUD ---

  /// 添加收藏
  Future<int> addFavorite(FavoriteChannel favorite) async {
    try {
      Database db = await database;
      return await db.insert('favorite_channels', favorite.toMap());
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] addFavorite 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 获取所有收藏
  Future<List<FavoriteChannel>> getFavorites() async {
    try {
      Database db = await database;
      final List<Map<String, dynamic>> maps = await db.query(
        'favorite_channels',
        orderBy: 'added_at DESC',
      );
      return List.generate(maps.length, (i) {
        return FavoriteChannel.fromMap(maps[i]);
      });
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getFavorites 失败: $e\n$stackTrace');
      return [];
    }
  }

  /// 删除收藏
  Future<int> deleteFavorite(int id) async {
    try {
      Database db = await database;
      return await db.delete(
        'favorite_channels',
        where: 'id = ?',
        whereArgs: [id],
      );
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] deleteFavorite 失败: $e\n$stackTrace');
      return 0;
    }
  }

  /// 检查是否已收藏
  Future<bool> isFavorite(String name) async {
    try {
      Database db = await database;
      List<Map> maps = await db.query(
        'favorite_channels',
        where: 'name = ?',
        whereArgs: [name],
      );
      return maps.isNotEmpty;
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] isFavorite 失败: $e\n$stackTrace');
      return false;
    }
  }

  /// 根据名称和 tvg_id 查找收藏
  Future<FavoriteChannel?> getFavoriteByName(
    String name, {
    String tvgId = '',
  }) async {
    try {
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
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getFavoriteByName 失败: $e\n$stackTrace');
      return null;
    }
  }

  /// 获取收藏频道对应的可用频道（从 channels 表动态关联）
  Future<Channel?> getFavoriteChannel(FavoriteChannel favorite) async {
    try {
      Database db = await database;
      List<Map<String, dynamic>> maps;

      // 优先通过 tvg_id 匹配可用频道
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

      // 其次通过名称匹配可用频道
      maps = await db.query(
        'channels',
        where: 'name = ? AND is_available = 1',
        whereArgs: [favorite.name],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (maps.isNotEmpty) return Channel.fromMap(maps.first);

      // 如果没有可用的，返回任意一个匹配的（通过 tvg_id）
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

      // 最后通过名称匹配
      maps = await db.query(
        'channels',
        where: 'name = ?',
        whereArgs: [favorite.name],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (maps.isNotEmpty) return Channel.fromMap(maps.first);

      return null;
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getFavoriteChannel 失败: $e\n$stackTrace');
      return null;
    }
  }

  /// 同步时激活收藏频道（更新 logo 等信息）
  /// 优化：使用批量查询减少 N+1 问题
  Future<void> activateFavorites() async {
    try {
      Database db = await database;
      final favorites = await getFavorites();
      if (favorites.isEmpty) return;

      // 批量查询所有收藏频道对应的可用频道
      final favoriteNames = favorites.map((f) => f.name).toSet().toList();
      final favoriteTvgIds = favorites
          .where((f) => f.tvgId.isNotEmpty)
          .map((f) => f.tvgId)
          .toSet()
          .toList();

      // 构建批量查询条件
      String whereClause = '';
      List<dynamic> whereArgs = [];

      if (favoriteTvgIds.isNotEmpty) {
        final placeholders = favoriteTvgIds.map((_) => '?').join(',');
        whereClause = 'tvg_id IN ($placeholders) OR ';
        whereArgs.addAll(favoriteTvgIds);
      }

      if (favoriteNames.isNotEmpty) {
        final placeholders = favoriteNames.map((_) => '?').join(',');
        whereClause += 'name IN ($placeholders)';
        whereArgs.addAll(favoriteNames);
      }

      if (whereClause.isEmpty) return;

      // 一次查询获取所有相关频道
      final channels = await db.query(
        'channels',
        where: '($whereClause) AND is_available = 1',
        whereArgs: whereArgs,
        orderBy: 'id DESC',
      );

      // 构建查找映射
      final Map<String, Channel> tvgIdMap = {};
      final Map<String, Channel> nameMap = {};
      for (var channelData in channels) {
        final channel = Channel.fromMap(channelData);
        if (channel.tvgId.isNotEmpty) {
          tvgIdMap[channel.tvgId] ??= channel;
        }
        nameMap[channel.name] ??= channel;
      }

      // 批量更新收藏频道的 logo
      final batch = db.batch();
      int updateCount = 0;

      for (var favorite in favorites) {
        if (favorite.logo.isNotEmpty) continue; // 已有 logo，跳过

        Channel? matchedChannel;
        if (favorite.tvgId.isNotEmpty) {
          matchedChannel = tvgIdMap[favorite.tvgId];
        }
        matchedChannel ??= nameMap[favorite.name];

        if (matchedChannel != null && matchedChannel.logo.isNotEmpty) {
          batch.update(
            'favorite_channels',
            {'logo': matchedChannel.logo},
            where: 'id = ?',
            whereArgs: [favorite.id],
          );
          updateCount++;
        }
      }

      if (updateCount > 0) {
        await batch.commit();
        debugPrint('[DatabaseService] 已更新 $updateCount 个收藏频道的 logo');
      }
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] activateFavorites 失败: $e\n$stackTrace');
    }
  }

  // --- 设置 CRUD ---

  /// 保存设置
  Future<void> saveSetting(String key, String value) async {
    try {
      Database db = await database;
      await db.insert('settings', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] saveSetting 失败: $e\n$stackTrace');
    }
  }

  /// 获取设置
  Future<String?> getSetting(String key) async {
    try {
      Database db = await database;
      List<Map<String, dynamic>> maps = await db.query(
        'settings',
        where: 'key = ?',
        whereArgs: [key],
      );
      if (maps.isEmpty) return null;
      return maps.first['value'] as String?;
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] getSetting 失败: $e\n$stackTrace');
      return null;
    }
  }

  /// 保存上次观看的频道 ID
  Future<void> saveLastChannelId(int channelId) async {
    await saveSetting('last_channel_id', channelId.toString());
  }

  /// 获取上次观看的频道 ID
  Future<int?> getLastChannelId() async {
    final value = await getSetting('last_channel_id');
    if (value == null) return null;
    return int.tryParse(value);
  }

  // --- 数据库管理 ---

  /// 关闭数据库
  Future<void> close() async {
    try {
      if (_database != null) {
        await _database!.close();
        _database = null;
        _completer = null;
        debugPrint('[DatabaseService] 数据库已关闭');
      }
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] close 失败: $e\n$stackTrace');
    }
  }

  /// 删除数据库文件（用于调试或重置）
  Future<void> deleteDatabase() async {
    try {
      String path = join(await getDatabasesPath(), 'watch_tv.db');
      await databaseFactory.deleteDatabase(path);
      _database = null;
      _completer = null;
      debugPrint('[DatabaseService] 数据库已删除: $path');
    } catch (e, stackTrace) {
      debugPrint('[DatabaseService] deleteDatabase 失败: $e\n$stackTrace');
    }
  }
}
